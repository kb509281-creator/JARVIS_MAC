#!/usr/bin/env python3
"""Package precisely the compiled executable, icon and plist; sign the manifest."""
import argparse,base64,hashlib,json,pathlib,plistlib,subprocess
def encode(value):
    return json.dumps(value,sort_keys=True,separators=(",",":"),ensure_ascii=True).encode()+b"\n"
p=argparse.ArgumentParser()
p.add_argument("--app",type=pathlib.Path,required=True)
p.add_argument("--key",type=pathlib.Path,required=True)
p.add_argument("--out",type=pathlib.Path,required=True)
a=p.parse_args()
app,key,out=a.app.resolve(),a.key.resolve(),a.out.resolve()
assert not key.is_relative_to(app) and not key.is_relative_to(out)
assert not out.exists() or (out.is_dir() and not any(out.iterdir()))
subprocess.run(["codesign","--verify","--strict",str(app)],check=True)
paths={"Info.plist":app/"Contents/Info.plist","Jarvis":app/"Contents/MacOS/Jarvis","Jarvis.icns":app/"Contents/Resources/Jarvis.icns"}
assert set((app/"Contents/Resources").iterdir())=={paths["Jarvis.icns"]},"Source or other resources are not allowed in binary distribution"
files={}
for name,path in paths.items():
    assert path.is_file() and not path.is_symlink() and 0<path.stat().st_size<24_000_000
    files[name]=base64.b64encode(path.read_bytes()).decode()
info=plistlib.loads(paths["Info.plist"].read_bytes())
signer=pathlib.Path(__file__).with_name("sign-release.swift")
public=subprocess.check_output(["swift",str(signer),"public",str(key)],text=True).strip()
assert info["JarvisUpdatePublicKey"]==public and info["CFBundleIdentifier"]=="local.silverford.jarvis"
version,build=info["CFBundleShortVersionString"],int(info["CFBundleVersion"])
bundle=encode({"version":version,"build":build,"files":files})
assert len(bundle)<=24_000_000
manifest=encode({"format":2,"version":version,"build":build,"package":"Jarvis-Binary.jarvisupdate","bytes":len(bundle),"sha256":hashlib.sha256(bundle).hexdigest(),"files":sorted(files)})
out.mkdir(parents=True,exist_ok=True)
for name,data in [("Jarvis-Binary.jarvisupdate",bundle),("Jarvis-Binary.manifest.json",manifest)]:
    with (out/name).open("xb") as f:f.write(data)
subprocess.run(["swift",str(signer),"sign",str(key),str(out/"Jarvis-Binary.manifest.json"),str(out/"Jarvis-Binary.manifest.sig")],check=True)
assert (out/"Jarvis-Binary.manifest.sig").stat().st_size==64
print(f"Verified binary-only build {build}: {len(bundle)} bytes, SHA-256 {hashlib.sha256(bundle).hexdigest()}")
