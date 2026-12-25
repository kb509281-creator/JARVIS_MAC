#!/usr/bin/env python3
"""Build a pair of reproducible source ZIPs and matching signed update manifests.

Run on the release computer with the existing Jarvis signing key, never in CI.
The --key option is optional for local, unsigned test packages only.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PORTABLE = ROOT / "portable"
sys.path.insert(0, str(PORTABLE))
from portable_update import VERSION, BUILD, PINNED_KEY, asset_name, verify_archive, verify_manifest

def package(out: Path, os_name: str, key: Path | None = None):
    archive = out / asset_name(os_name)
    manifest = out / f"Jarvis-{os_name}.manifest.json"
    signature = out / f"Jarvis-{os_name}.manifest.sig"
    if any(p.exists() or p.is_symlink() for p in (archive, manifest, signature)):
        raise FileExistsError("Refusing to overwrite an existing release artifact")
    included = {".py", ".md", ".txt", ".sh", ".bat", ".js", ".json", ".html"}
    files = [p for p in sorted(PORTABLE.rglob("*")) if p.is_file()
             and not p.is_symlink() and p.suffix.lower() in included
             and not any(part.startswith(".") or part == "__pycache__"
                         for part in p.relative_to(PORTABLE).parts)]
    required = {"main.py","jarvis_core.py","portable_update.py","platform_adapter.py","requirements.txt"}
    if not required <= {str(p.relative_to(PORTABLE)) for p in files}:
        raise RuntimeError("Portable checkout is incomplete")
    with zipfile.ZipFile(archive, "x", compression=zipfile.ZIP_DEFLATED) as z:
        for p in files:
            name = p.relative_to(PORTABLE).as_posix()
            item = zipfile.ZipInfo(name, (2020,1,1,0,0,0))
            item.compress_type = zipfile.ZIP_DEFLATED
            item.external_attr = (0o100755 if p.suffix == ".sh" else 0o100644) << 16
            z.writestr(item, p.read_bytes())
    with zipfile.ZipFile(archive) as check:
        if check.testzip() is not None: raise ValueError("Invalid archive")
    meta = {"format":1,"version":VERSION,"build":BUILD,"platform":os_name,
            "artifact":archive.name,"sha256":hashlib.sha256(archive.read_bytes()).hexdigest(),
            "bytes":archive.stat().st_size}
    with manifest.open("xb") as f:
        f.write(json.dumps(meta,sort_keys=True,separators=(",",":")).encode()+b"\n")
    verify_archive(archive,meta)
    if key:
        signer = ROOT / "scripts" / "sign-release.swift"
        subprocess.run(["swift",str(signer),"sign",str(key),str(manifest),str(signature)],check=True)
        verify_archive(archive,verify_manifest(manifest.read_bytes(),signature.read_bytes(),os_name))
    print(f"{os_name}: build {BUILD}, {meta['bytes']} bytes; {'signed' if key else 'UNSIGNED TEST ONLY'}")

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--key",type=Path,help="Existing owner-controlled Mac signing key (never exported)")
    args=parser.parse_args()
    out=args.out.resolve()
    out.mkdir(parents=True,exist_ok=True)
    key=None
    if args.key:
        key=args.key.resolve(strict=True)
        if key.is_relative_to(ROOT) or key.is_relative_to(out):raise ValueError("Key must remain outside checkout and output")
        signer=ROOT/"scripts"/"sign-release.swift"
        public=subprocess.check_output(["swift",str(signer),"public",str(key)],text=True).strip()
        if public!=PINNED_KEY:raise ValueError("Signing key does not match the pinned Jarvis public key")
    for platform in ("windows","linux"):package(out,platform,key)

if __name__=="__main__":
    main()
