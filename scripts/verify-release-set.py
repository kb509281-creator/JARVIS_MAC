#!/usr/bin/env python3
"""Check all three platform payloads before creating a private release."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import plistlib
import sys
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"portable"))
from portable_update import VERSION, BUILD, PINNED_KEY, verify_manifest, verify_archive

def read_regular(path: Path, limit: int) -> bytes:
    if path.is_symlink() or not path.is_file() or not 0<path.stat().st_size<=limit:
        raise ValueError(f"Missing, unsafe or oversized artifact: {path.name}")
    return path.read_bytes()

def verify(root: Path, trusted_key: str=PINNED_KEY):
    for platform in ("windows","linux"):
        ctx=verify_manifest(read_regular(root/f"Jarvis-{platform}.manifest.json",16_384),
                            read_regular(root/f"Jarvis-{platform}.manifest.sig",64),platform,key_b64=trusted_key)
        if ctx["build"]!=BUILD:raise ValueError(f"{platform} build does not match the checkout")
        verify_archive(root/ctx["artifact"],ctx)
    data=read_regular(root/"Jarvis-Binary.manifest.json",16_384)
    sig=read_regular(root/"Jarvis-Binary.manifest.sig",64)
    Ed25519PublicKey.from_public_bytes(base64.b64decode(trusted_key,validate=True)).verify(sig,data)
    mac=json.loads(data)
    expected={"Info.plist","Jarvis","Jarvis.icns"}
    if set(mac)!={"format","version","build","package","bytes","sha256","files"} or mac["format"]!=2 or mac["version"]!=VERSION or mac["build"]!=BUILD or set(mac["files"])!=expected or mac["package"]!="Jarvis-Binary.jarvisupdate":
        raise ValueError("macOS manifest does not match the release")
    payload=read_regular(root/mac["package"],24_000_000)
    if len(payload)!=mac["bytes"] or hashlib.sha256(payload).hexdigest()!=mac["sha256"]:raise ValueError("macOS binary package digest mismatch")
    bundle=json.loads(payload)
    if set(bundle)!={"version","build","files"} or bundle["version"]!=VERSION or bundle["build"]!=BUILD or set(bundle["files"])!=expected:raise ValueError("macOS package version mismatch")
    info=plistlib.loads(base64.b64decode(bundle["files"]["Info.plist"],validate=True))
    if info.get("CFBundleIdentifier")!="local.silverford.jarvis" or info.get("CFBundleShortVersionString")!=VERSION or int(info.get("CFBundleVersion",0))!=BUILD or info.get("JarvisUpdatePublicKey")!=trusted_key:raise ValueError("Wrong macOS app identity")
    for name in ("Jarvis","Jarvis.icns"):
        if not base64.b64decode(bundle["files"][name],validate=True):raise ValueError(f"Empty {name}")
    print(f"PASS: all three signed update packages match Jarvis {VERSION}, build {BUILD}")

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("release_dir",type=Path)
    verify(parser.parse_args().release_dir.resolve())
