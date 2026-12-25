#!/usr/bin/env python3
"""Build a deterministic Jarvis patch and detached Ed25519-signed manifest on macOS."""
import argparse
import base64
import hashlib
import json
import pathlib
import plistlib
import re
import subprocess
import sys
import tempfile

NAMES = ("Jarvis-Update.jarvisupdate", "Jarvis-Update.manifest.json", "Jarvis-Update.manifest.sig")
REQUIRED = {"Info.plist", "Install.command", "Jarvis.swift", "Components.swift", "Extras.swift",
            "Updates.swift", "ReleasePolicy.swift", "GitHubUpdater.swift", "Icon.swift", "Learning.swift"}


def encoded_json(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode("ascii") + b"\n"


def collect(root):
    paths = [root / "Info.plist", root / "Install.command"]
    source = root / "Source"
    if source.is_symlink() or not source.is_dir():
        raise ValueError("Source must be a real directory")
    for path in sorted(source.iterdir()):
        if path.name.startswith("."):
            continue
        if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]{0,40}\.swift", path.name):
            raise ValueError(f"Unexpected Source entry: {path.name}")
        paths.append(path)
    files = {}
    for path in paths:
        if path.is_symlink() or not path.is_file() or not 0 < path.stat().st_size <= 1_000_000:
            raise ValueError(f"Invalid source: {path.name}")
        files[path.name] = base64.b64encode(path.read_bytes()).decode("ascii")
    if len(files) > 32 or not REQUIRED <= set(files):
        raise ValueError("Missing or excessive required source files")
    return files


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=pathlib.Path, default=pathlib.Path(__file__).resolve().parents[1])
    parser.add_argument("--key", type=pathlib.Path, required=True, help="Signing key, outside repository")
    parser.add_argument("--out", type=pathlib.Path, required=True, help="Empty or new output directory")
    args = parser.parse_args()
    root, key, out = args.root.resolve(), args.key.resolve(), args.out.resolve()
    if key.is_relative_to(root) or key.is_relative_to(out):
        raise ValueError("Signing key must not be stored in repository or release artifact directory")
    if out.exists() and (not out.is_dir() or any(out.iterdir())):
        raise ValueError("Release output directory already exists and is not empty")
    signer = pathlib.Path(__file__).resolve().with_name("sign-release.swift")
    public_key = subprocess.check_output(["swift", str(signer), "public", str(key)], text=True).strip()
    if len(base64.b64decode(public_key, validate=True)) != 32:
        raise ValueError("Invalid signing public key")
    files = collect(root)
    info = plistlib.loads(base64.b64decode(files["Info.plist"]))
    version, build = info["CFBundleShortVersionString"], info["CFBundleVersion"]
    if (not re.fullmatch(r"(?:0|[1-9][0-9]{0,5})(?:\.(?:0|[1-9][0-9]{0,5})){1,2}", version)
            or not re.fullmatch(r"[1-9][0-9]{0,8}", build)
            or info.get("JarvisUpdatePublicKey") != public_key
            or info.get("CFBundleIdentifier") != "local.silverford.jarvis"
            or info.get("CFBundleExecutable") != "Jarvis"):
        raise ValueError("Invalid version/build/identity or trusted public key in Info.plist")
    package = encoded_json(dict(version=version, build=int(build), files=files))
    if len(package) > 4_000_000:
        raise ValueError("Patch too large")
    manifest = encoded_json(dict(format=1, version=version, build=int(build),
                                 package=NAMES[0], bytes=len(package),
                                 sha256=hashlib.sha256(package).hexdigest(),
                                 files=sorted(files)))
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        tmp = pathlib.Path(tmp)
        (tmp / NAMES[1]).write_bytes(manifest)
        subprocess.run(["swift", str(signer), "sign", str(key), str(tmp / NAMES[1]), str(tmp / NAMES[2])],
                       check=True)
        signature = (tmp / NAMES[2]).read_bytes()
    if len(signature) != 64:
        raise ValueError("Unexpected signature")
    for name, blob in zip(NAMES, (package, manifest, signature)):
        with (out / name).open("xb") as file:
            file.write(blob)
    print(f"Release v{version} (build {build}): {len(package)} bytes; publish all three files together.")
    print("SHA-256:", hashlib.sha256(package).hexdigest())


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError, subprocess.SubprocessError) as error:
        print(f"Packaging failed: {error}", file=sys.stderr)
        sys.exit(1)
