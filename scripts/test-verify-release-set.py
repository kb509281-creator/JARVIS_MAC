import base64, hashlib, importlib.util, json, plistlib, tempfile
from pathlib import Path
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

script=Path(__file__).with_name("verify-release-set.py")
spec=importlib.util.spec_from_file_location("verify_release_set",script)
mod=importlib.util.module_from_spec(spec);spec.loader.exec_module(mod)
def encoded(obj):return json.dumps(obj,separators=(",",":")).encode()
key=Ed25519PrivateKey.generate()
pub=base64.b64encode(key.public_key().public_bytes_raw()).decode()
with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    for platform in ("windows","linux"):
        artifact=f"Jarvis-{platform}-source.zip"
        raw=b"Test fixture only"
        (root/artifact).write_bytes(raw)
        manifest=encoded({"format":1,"version":mod.VERSION,"build":mod.BUILD,"platform":platform,"artifact":artifact,"sha256":hashlib.sha256(raw).hexdigest(),"bytes":len(raw)})
        (root/f"Jarvis-{platform}.manifest.json").write_bytes(manifest)
        (root/f"Jarvis-{platform}.manifest.sig").write_bytes(key.sign(manifest))
    info=plistlib.dumps({"CFBundleIdentifier":"local.silverford.jarvis","CFBundleShortVersionString":mod.VERSION,"CFBundleVersion":str(mod.BUILD),"JarvisUpdatePublicKey":pub})
    files={k:base64.b64encode(v).decode() for k,v in {"Info.plist":info,"Jarvis":b"fixture","Jarvis.icns":b"fixture"}.items()}
    package=encoded({"version":mod.VERSION,"build":mod.BUILD,"files":files})
    name="Jarvis-Binary.jarvisupdate"
    (root/name).write_bytes(package)
    manifest=encoded({"format":2,"version":mod.VERSION,"build":mod.BUILD,"package":name,"bytes":len(package),"sha256":hashlib.sha256(package).hexdigest(),"files":sorted(files)})
    (root/"Jarvis-Binary.manifest.json").write_bytes(manifest)
    (root/"Jarvis-Binary.manifest.sig").write_bytes(key.sign(manifest))
    mod.verify(root,pub)
    (root/"Jarvis-linux-source.zip").write_bytes(b"tampered")
    try:mod.verify(root,pub)
    except ValueError:pass
    else:raise AssertionError("Tampered package accepted")
print("PASS: synthetic signed release set accepted and altered payload rejected")
