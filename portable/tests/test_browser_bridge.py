import json
import sys
import threading
import time
import unittest
import urllib.error
import urllib.request
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from browser_bridge import BrowserBridge

class BridgeTests(unittest.TestCase):
    def setUp(self):
        self.b = BrowserBridge()
        self.token = self.b.pairing_code.split(":")[1]
        self.client = "a" * 32

    def tearDown(self):
        self.b.close()

    def request(self, path, body=None, token=None, client=None):
        headers = {"Authorization": "Bearer " + (token if token is not None else self.token), "X-Jarvis-Client": client or self.client}
        if body is not None:
            headers["Content-Type"] = "application/json"
        request = urllib.request.Request(f"http://127.0.0.1:{self.b.port}{path}", data=json.dumps(body).encode() if body is not None else None, headers=headers)
        return json.load(urllib.request.urlopen(request, timeout=2))
    def test_auth_and_pairing(self):
        self.assertIn("не подключено", self.b.execute("close", "current"))
        with self.assertRaises(urllib.error.HTTPError) as error:
            self.request("/poll", token="invalid")
        self.assertEqual(error.exception.code, 401)
        self.assertEqual(self.request("/poll"), {"command": None})
        self.assertTrue(self.b.connected)
        with self.assertRaises(urllib.error.HTTPError) as error:
            self.request("/poll", client="b" * 32)
        self.assertEqual(error.exception.code, 409)
    def test_exact_command_ack(self):
        self.request("/poll")
        result = []
        t = threading.Thread(target=lambda: result.append(self.b.execute("close", "вторую вкладку", timeout=2)))
        t.start()
        p = None
        for _ in range(50):
            p = self.request("/poll")["command"]
            if p: break
            time.sleep(.02)
        self.assertIsNotNone(p)
        self.assertEqual(p["target"], "вторую вкладку")
        self.assertEqual(self.request("/poll"), {"command": None})
        self.assertEqual(self.request("/result", {"id": p["id"], "status": "ok"}), {"accepted": True})
        t.join(2)
        self.assertIn("подтвердил", result[0])
    def test_timeout_and_no_repeat(self):
        self.request("/poll")
        self.assertIn("не подтвердил", self.b.execute("close", "current", timeout=0.1))
        self.assertEqual(self.request("/poll"), {"command": None})
    def test_invalid_url_and_sensitive_response(self):
        self.request("/poll")
        self.assertIn("http(s)", self.b.execute("open", "javascript:alert(1)"))
        with self.assertRaises(urllib.error.HTTPError) as error:
            self.request("/result", {"id": "a", "status": "ok", "tabs": ["secret"]})
        self.assertEqual(error.exception.code, 400)
    def test_cancel_before_claim(self):
        self.request("/poll")
        cancel = threading.Event()
        cancel.set()
        self.assertIn("Остановлено", self.b.execute("close", "current", cancel=cancel))
        self.assertEqual(self.request("/poll"), {"command": None})
if __name__ == "__main__":
    unittest.main()
