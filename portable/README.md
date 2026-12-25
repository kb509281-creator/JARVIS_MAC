# JARVIS • Portable foundation

A small cross-platform companion with Russian text commands. It reuses the native Jarvis command concepts, not macOS AppKit code. Python 3.11+.

## Start

Windows (PowerShell):
```powershell
py -3 -m pip install -r requirements.txt
py -3 main.py
```

Linux:
```bash
python3 -m pip install -r requirements.txt
python3 main.py
```

Tkinter is bundled with standard Windows Python distributions; some Linux distributions require the system python3-tk package. If GUI is unavailable, use `python3 main.py --cli` (Windows: `py -3 main.py --cli`).

## Local features

- Ordinary questions go to optional **local** Ollama (not the cloud); install Ollama separately and run `ollama pull qwen2.5:3b`. Jarvis connects only to its fixed localhost API. The assistant's answer is displayed as text, never executed.
- Commands understand a Russian wake word, common polite variants, plain typed requests and short follow-up drafts. In push-to-talk mode the mic button is the explicit activation, so the wake word is optional.
- Modes: work/rest are persistent labels; quiet disables TTS. They do not silently change operating-system preferences or close apps.
- `открой браузер`, `открой Ютуб`, `найди в интернете Python` open the default browser. Native application launching/termination and browser-specific tab introspection are intentionally not implemented in the portable foundation. Jarvis gives safe guidance rather than sends blind keyboard shortcuts.
- `запомни …`, `покажи заметки`; `напомни через 5 минут …`, `покажи напоминания`. GUI reminders appear while Jarvis runs, overdue reminders appear next launch. CLI checks reminders at the next prompt. No OS background scheduler.
- `запомни контакт Мама @exact_name`; `напиши в Телеграме` and give exact saved alias or @username, then text. Jarvis previews the exact recipient and message. Only a separate `открой черновик` opens the Telegram link; platform support for prefilled text may vary. Check the recipient and text and send manually. No credentials, account lookup, contact guessing or automatic sending.
- `новости Украины` directly retrieves today's dated items from the official Українська правда RSS feed, filters sensitive violent-incident headlines, and displays up to five source headlines with links; no browser is opened, no fabricated news. On Windows, tzdata provides the Kyiv timezone. This is a limited feed digest, not a comprehensive national news report.
- `найди музыку для отдыха`, `найди музыку jazz` display an Apple Music catalog search link. No playback, downloading or account connection.
- `диагностика` provides OS, architecture, Python version, free disk space and mode.
- `стоп` clears an unfinished Telegram draft and cancels in-progress responses/recording/TTS. Network operations have a bounded timeout; OS/browser actions already completed cannot be undone. GUI discards responses from a stopped job and waits for active I/O to finish; it never silently restarts.
- All notes, reminders, modes and contact aliases remain in `~/.jarvis-portable/state.json` (override using `--data path`). There is no credential storage. Treat this local plaintext file as private.

## Optional speech

No mic or TTS is accessed automatically. Optional: install dependencies from `requirements-voice.txt`, download an appropriate official Vosk Russian model separately, and start:

```bash
python3 main.py --voice-model /path/to/unpacked/vosk-model --allow-tts
```

Windows: provide an actual local path, e.g. `py -3 main.py --voice-model C:\\Users\\you\\models\\vosk-ru --allow-tts`.

Microphone capture is explicitly started by clicking **Микрофон • 6 с** and is stopped after six seconds or on Stop. Audio stays local and is not stored. TTS is off by default and requires turning on the checkbox in the GUI; it uses the local OS speech engine. Linux may require local PortAudio/eSpeak packages. No forced microphone/permission changes.

## Checks

```bash
python3 main.py --self-test
python3 -m unittest discover -s tests -v
```

Tested with Python 3.12 on Linux: 18 offline behavioral tests and smoke test. These use simulated web opening, temporary state and fixture RSS. Native Windows install, desktop appearance, local speech engines and live Telegram/Ollama endpoints are not verified; test these on the target device before calling this a production release.

