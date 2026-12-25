# JARVIS — three platforms

One product version (1.4), one internal build number and one release tag. macOS ships a native Swift application. Windows and Linux share the portable Python command core; improvements must be implemented and regression-tested against both the Swift and portable cores before each release.

| Feature | macOS | Windows / Linux |
|---|---|---|
| Interface | Native, monochrome | Tk monochrome, Python 3.11+ |
| Voice | macOS speech framework | Optional local Vosk push-to-talk |
| Browser | Safari via Apple Events | Chrome/Edge via opt-in bundled extension |
| Local reasoning | Ollama | Ollama (optional local installation) |
| Music | Existing authorized Music library; catalog search | Opens authorized Apple Music web catalog / exact saved playlist |
| Messaging | Exact-recipient drafts | Exact-recipient drafts; no blind send |
| Screen / edit | Explicit wake/permissions, local OCR and selected editable text | Not yet available |
| Updates | Signed native bundle and private local feed | Signed matching platform source ZIP; private release access required |
| Validation | ARM native tests; Intel runtime unverified | CI Windows/Linux builds and offline tests; actual end-user desktop runtime unverified |

No version exposes source, private data, or signing secrets publicly. Anonymous updates on other computers require an separately approved binary distribution channel. Voice, desktop permissions, catalog playback and live browser integration depend on platform and user settings.
