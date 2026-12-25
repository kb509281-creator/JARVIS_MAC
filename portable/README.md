# JARVIS • Portable foundation

Shared Windows/Linux companion with Russian text commands, monochrome desktop UI and optional speech. It reuses the native Jarvis command concepts, not macOS AppKit code. Python 3.11+.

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
- `открой браузер`, `открой Ютуб`, `найди в интернете Python` open the default browser. Supported apps open through system adapters, with an explicit web fallback. The adapter closes a uniquely identified application window on Windows or Linux X11, never force-kills a process. For exact browser tabs, opt in to the local Chrome/Edge extension in browser-extension/. Wayland and unsupported desktop applications require manual closing.
- `запомни …`, `покажи заметки`; `напомни через 5 минут …`, `покажи напоминания`. GUI reminders appear while Jarvis runs, overdue reminders appear next launch. CLI checks reminders at the next prompt. No OS background scheduler.
- `запомни контакт Мама @exact_name`; `напиши в Телеграме` and give exact saved alias or @username, then text. Jarvis previews the exact recipient and message. Only a separate `открой черновик` opens the Telegram link; platform support for prefilled text may vary. Check the recipient and text and send manually. No credentials, account lookup, contact guessing or automatic sending.
- `новости Украины` directly retrieves today's dated items from the official Українська правда RSS feed, filters sensitive violent-incident headlines, and displays up to five source headlines with links; no browser is opened, no fabricated news. On Windows, tzdata provides the Kyiv timezone. This is a limited feed digest, not a comprehensive national news report.
- `найди музыку для отдыха`, `найди музыку jazz` display an Apple Music catalog search link. You can tell Jarvis «запомни любимые песни ССЫЛКА» with an exact Apple Music playlist link to open that playlist on subsequent commands. Catalog playback remains manual in the authorized Music account. No downloading or account connection.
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
# Optional with a graphical session (or xvfb-run on Linux):
python3 main.py --ui-test
python3 -m unittest discover -s tests -v
```

Automated checks cover 28 Python tests, packaged CLI smoke tests, browser target selection and GUI startup on supported CI images. Native Windows installation, real browser/Telegram/Ollama integration and local speech engines still require testing with the user’s actual device and accounts.


## Vision in build 13
The **Визуальный ИИ** button downloads the optional Qwen 2.5 VL 3B model (about 3.2 GB) through an already installed local Ollama. **Анализ снимка** opens a file chooser; choose a specific screenshot of your own window and confirm. One local image is analyzed, no continuous capture and no remote API. This is not automatic live capture. Installed app launch additionally resolves exact Start menu or Linux desktop-entry names; closing remains limited to supported window adapters. Favorite-track queries open the exact saved playlist with manual playback.
