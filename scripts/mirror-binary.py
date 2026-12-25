#!/usr/bin/env python3
"""Mirror only the three published signed artifacts for the owner's private Mac."""
import argparse,hashlib,json,pathlib,shutil,tempfile,os
p=argparse.ArgumentParser()
p.add_argument("--release",type=pathlib.Path,required=True)
a=p.parse_args()
root=pathlib.Path.home()/"Library/Application Support/JarvisReleaseChannel"
root.mkdir(mode=0o700,parents=True,exist_ok=True)
assert not root.is_symlink()
names=["Jarvis-Binary.jarvisupdate","Jarvis-Binary.manifest.json","Jarvis-Binary.manifest.sig"]
manifest=json.loads((a.release/names[1]).read_bytes())
tag=f"v{manifest['version']}-b{manifest['build']}"
assert manifest["format"]==2 and manifest["package"]==names[0]
assert hashlib.sha256((a.release/names[0]).read_bytes()).hexdigest()==manifest["sha256"]
dest=root/tag
assert not dest.exists()
staging=pathlib.Path(tempfile.mkdtemp(prefix=".incoming-",dir=root))
for n in names:shutil.copyfile(a.release/n,staging/n)
os.rename(staging,dest)
pointer=root/"latest"
fd,p=tempfile.mkstemp(prefix=".latest-",dir=root)
with os.fdopen(fd,"w") as f:f.write(tag+"\n")
os.replace(p,pointer)
print("Mirrored published",tag)
