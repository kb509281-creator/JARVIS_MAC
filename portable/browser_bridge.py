"""Optional authenticated loopback browser bridge. No history or tab-list export."""
from __future__ import annotations

import hmac
import json
import re
import secrets
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

class BrowserBridge:
    """One user-paired Chromium profile per running instance.

    Show pairing_code locally in the application's settings. Never log/share it.
    execute('activate'|'close', 'current'|'second'|name), or execute('open', URL).
    """
    def __init__(self) -> None:
        self._token = secrets.token_urlsafe(32)
        self._lock = threading.Condition()
        self._client = None
        self._heartbeat = 0.0
        self._pending = None
        self._closing = False
        bridge = self

        class Handler(BaseHTTPRequestHandler):
            def setup(self):
                super().setup()
                self.connection.settimeout(4)
            def log_message(self, fmt, *args):
                pass  # Never log tokens, commands or URLs.
            def _origin(self):
                o = self.headers.get("Origin", "")
                return o if re.fullmatch(r"chrome-extension://[a-p]{32}", o) else ""
            def _send(self, status, value):
                b = json.dumps(value, ensure_ascii=False).encode("utf-8")
                self.send_response(status)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Cache-Control", "no-store")
                self.send_header("Content-Length", str(len(b)))
                if self._origin():
                    self.send_header("Access-Control-Allow-Origin", self._origin())
                    self.send_header("Vary", "Origin")
                self.end_headers()
                try:
                    self.wfile.write(b)
                except (BrokenPipeError, ConnectionResetError):
                    pass
            def _host_ok(self):
                return self.headers.get("Host") == f"127.0.0.1:{bridge.port}" and (not self.headers.get("Origin") or bool(self._origin()))
            def _auth(self):
                if not self._host_ok() or not hmac.compare_digest(self.headers.get("Authorization", "").encode(), ("Bearer " + bridge._token).encode()):
                    self._send(401, {"error": "unauthorized"})
                    return False
                client = self.headers.get("X-Jarvis-Client", "")
                if not re.fullmatch(r"[a-f0-9]{32}", client):
                    self._send(400, {"error": "invalid client"})
                    return False
                with bridge._lock:
                    if bridge._client is None and self.command == "GET" and self.path == "/poll":
                        bridge._client = client
                    if bridge._client != client:
                        self._send(409, {"error": "already paired"})
                        return False
                    bridge._heartbeat = time.monotonic()
                return True
            def do_OPTIONS(self):
                if not self._host_ok() or not self._origin():
                    self._send(403, {"error": "forbidden"})
                    return
                self.send_response(204)
                self.send_header("Access-Control-Allow-Origin", self._origin())
                self.send_header("Access-Control-Allow-Headers", "Authorization, X-Jarvis-Client, Content-Type")
                self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
            def do_GET(self):
                if self.path != "/poll" or not self._auth():
                    if self.path != "/poll":
                        self._send(404, {"error": "not found"})
                    return
                with bridge._lock:
                    p = bridge._pending
                    if p and not p["claimed"] and time.monotonic() < p["expires"]:
                        p["claimed"] = True
                        command = {"id": p["id"], "action": p["action"], "target": p["target"], "expires": time.time() + max(0, p["expires"] - time.monotonic())}
                    else:
                        command = None
                self._send(200, {"command": command})
            def do_POST(self):
                if self.path != "/result":
                    self._send(404, {"error": "not found"})
                    return
                if not self._auth():
                    return
                try:
                    length = int(self.headers.get("Content-Length", "0"))
                    if not 1 <= length <= 2048:
                        raise ValueError()
                    self.connection.settimeout(3)
                    result = json.loads(self.rfile.read(length))
                    if not isinstance(result, dict) or set(result) != {"id", "status"} or result.get("status") not in {"ok", "not_found", "ambiguous", "unsupported", "expired", "error"}:
                        raise ValueError()
                except (OSError, ValueError, UnicodeError):
                    self._send(400, {"error": "invalid result"})
                    return
                with bridge._lock:
                    p = bridge._pending
                    if not p or not p["claimed"] or p["id"] != result["id"] or time.monotonic() >= p["expires"]:
                        status = 409
                    else:
                        p["result"] = result["status"]
                        bridge._lock.notify_all()
                        status = 200
                self._send(status, {"accepted": status == 200})

        self._server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self._server.daemon_threads = True
        self.port = self._server.server_address[1]
        self._thread = threading.Thread(target=self._server.serve_forever, daemon=True)
        self._thread.start()

    @property
    def pairing_code(self) -> str:
        return f"{self.port}:{self._token}"

    @property
    def connected(self) -> bool:
        with self._lock:
            return self._client is not None and time.monotonic() - self._heartbeat < 5

    def execute(self, action: str, target: str = "", timeout: float = 8.0, cancel: threading.Event | None = None) -> str:
        if action not in {"activate", "close", "open"} or not isinstance(target, str) or len(target) > 2048:
            return "Неподдерживаемая команда браузера."
        target = target.strip()
        if action == "open":
            try:
                url = urlsplit(target)
                if url.scheme not in {"http", "https"} or not url.hostname or url.username or url.password or any(ord(c) < 33 for c in target):
                    raise ValueError()
            except ValueError:
                return "Укажи обычный адрес http(s)."
        elif not target:
            return "Уточни название, номер или текущую вкладку."
        timeout = min(15.0, max(0.1, timeout))
        with self._lock:
            if self._closing or not self.connected:
                return "Расширение браузера не подключено. Открой настройки Jarvis Browser Bridge и введи код подключения."
            if self._pending:
                return "Браузер ещё выполняет предыдущую команду."
            p = {"id": secrets.token_hex(16), "action": action, "target": target, "expires": time.monotonic() + timeout, "claimed": False, "result": None}
            self._pending = p
            try:
                while p["result"] is None and not self._closing and not (cancel and cancel.is_set()):
                    remaining = p["expires"] - time.monotonic()
                    if remaining <= 0:
                        break
                    self._lock.wait(min(remaining, 0.1))
                if cancel and cancel.is_set():
                    return "Остановлено. Если браузер уже выполнил команду, она не отменяется автоматически."
                return {
                    "ok": "Готово: браузер подтвердил выполнение.",
                    "not_found": "Вкладка не найдена в активном окне.",
                    "ambiguous": "Подходят несколько вкладок. Уточни название или номер.",
                    "unsupported": "Эта вкладка защищена или команда недоступна.",
                    "expired": "Срок команды истёк; она не выполнена.",
                    "error": "Браузер отклонил команду."
                }.get(p["result"], "Браузер не подтвердил выполнение. Проверь его; автоматически не повторяю.")
            finally:
                self._pending = None

    def close(self):
        with self._lock:
            if self._closing:
                return
            self._closing = True
            self._lock.notify_all()
        self._server.shutdown()
        self._server.server_close()
        self._thread.join(timeout=2)
