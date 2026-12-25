# Optional JARVIS Browser Bridge

Supports modern Chromium browsers including Chrome and Edge (Manifest V3; Chrome/Edge 120+ recommended). Manual installation only:

1. In Jarvis, enable the optional bridge and copy its local pairing code. The Python bridge starts on a random loopback port and issues a new random session token; the token is not a GitHub/API key.
2. In Chrome open chrome://extensions (Edge: edge://extensions), enable Developer mode, select Load unpacked and select this **browser-extension** directory.
3. Click the extension icon, enter the pairing code, and click Подключить. The icon ON indicates live pairing. The code only lives in extension session storage and in Jarvis process memory. To disconnect use Отключить; restart Jarvis to pair a different browser/session.

The browser determines names, ordinal positions and active tab within the last-focused normal window. Before acting, it rechecks the chosen tab's identity. Duplicates produce clarification rather than arbitrary selection. The extension supports activate, close and explicit http(s) URL opening. It will not close pinned, internal, or incognito tabs. It does not inspect page contents or detect unsaved browser forms; save work before requesting tab closure. Request timeout is not automatically repeated. No browsing history, tab URLs/titles, cookies or credentials are transferred to Jarvis. Browser returns only the outcome code. Host permission is loopback-only.

Pairing is deliberately opt-in and local; the token binds exactly one browser profile during the bridge runtime. The extension never connects to remote services. The Python server's Host, origin, bearer token and paired client checks reject unauthorized callers.

Tested on Linux with mocked browser polling and pure JS target selection; actual extension loading/runtime on Windows, Linux GUI and Edge was not verified. Do not claim browser integration works until the user completes manual pairing and tests a non-essential tab.

## Developer integration

```python
from browser_bridge import BrowserBridge
bridge = BrowserBridge()
# Display bridge.pairing_code in the local UI; never log/upload it.
# Optional state indicator: bridge.connected
# Functions are blocking and should run in the existing worker thread.
bridge.execute("activate", "вторую вкладку")
bridge.execute("close", "название вкладки", cancel=cancel_event)
bridge.execute("open", "https://example.com/")
bridge.close()  # at shutdown
```
