# Jarvis b13 candidate — natural language and local vision

Not published. Build candidate from v1.4-b12 with no changes to default main or the v1.4-b12 tag.

- macOS: explicit named track in Favorites has a separate scoped action, with exact title/artist filtering and no silent catalog fallback. More flexible local dialogue vocabulary.
- macOS vision: the existing AppKit / ScreenCaptureKit window selection gets a single optional JPEG only after a separate prompt; private applications and obvious sensitive title/OCR cues are excluded. Image is limited to 1280px and 2MB, sent only to the local Ollama instance. No capture at wake; no saved screenshots; no image retained in conversation context. The app can explicitly install the free Qwen 2.5 VL 3B model from Ollama (~3.2 GB); the user starts installation. No cloud API. Vision results are advisory, not executable instructions.
- Windows/Linux: local screenshot-file chooser, explicit consent and local Ollama-only analysis; no background capture. No automatic screenshot or native active-window vision yet. Model can be installed from the GUI when local Ollama is running. Additional exact app launch via actual system app names, time/date, Russian/Ukrainian/English basic launch formulations; favorite song requests open the saved authorized playlist with manual playback; never claim automatic playback.
- Safety: no arbitrary shell, multi-action sequences or unknown process termination; no account or credential collection, no privileged background capture. The parser and bounded model action catalog must remain separate from visual observations.

Tests: portable unit/model/mock tests and browser selector tests. macOS compiler and parser tests must pass before packaging. Real screenshot inference, Apple Music and OS actions still require live opt-in checks on each device. Vision is not guaranteed to understand all graphical screens; old OCR remains the fallback when the new model is not installed. No claim of full parity.

Official model and API references: https://ollama.com/library/qwen2.5vl:3b and https://docs.ollama.com/capabilities/vision
