import base64,hashlib,json,tempfile,unittest
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from portable_update import verify_manifest,verify_archive
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import Encoding,PublicFormat
class UpdateTest(unittest.TestCase):
    def test_exact_package_signature_and_tamper(self):
        k=Ed25519PrivateKey.generate()
        pub=base64.b64encode(k.public_key().public_bytes(Encoding.Raw,PublicFormat.Raw)).decode()
        artifact=b"synthetic release"
        meta={"format":1,"version":"1.4","build":13,"platform":"linux","artifact":"Jarvis-linux-source.zip","sha256":hashlib.sha256(artifact).hexdigest(),"bytes":len(artifact)}
        raw=json.dumps(meta).encode();signed=k.sign(raw)
        self.assertEqual(verify_manifest(raw,signed,"linux",pub),meta)
        with self.assertRaises(Exception):verify_manifest(raw+b" ",signed,"linux",pub)
        with self.assertRaises(Exception):verify_manifest(raw,signed,"windows",pub)
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/meta["artifact"];p.write_bytes(artifact);verify_archive(p,meta)
            p.write_bytes(b"x"*len(artifact))
            with self.assertRaises(ValueError):verify_archive(p,meta)
