"""Portable Jarvis desktop and CLI."""
from __future__ import annotations

import argparse
import json
import queue
import subprocess
import sys
import threading
import time
from pathlib import Path

from jarvis_core import Jarvis, State, home_data, parse

def listen_once(model_path: Path, cancel: threading.Event) -> str:
    """Explicit, visible push-to-talk only; local offline Vosk model."""
    import sounddevice as sd
    from vosk import Model, KaldiRecognizer
    if not model_path.is_dir():
        raise ValueError("Укажи папку локальной модели Vosk.")
    model = Model(str(model_path))
    if cancel.is_set():
        return ""
    rec = KaldiRecognizer(model, 16000)
    audio = queue.Queue(maxsize=32)
    phrases = []
    def on_audio(data, frames, timing, status):
        try:
            audio.put_nowait(bytes(data))
        except queue.Full:
            pass
    with sd.RawInputStream(samplerate=16000, blocksize=4000, dtype="int16", channels=1, callback=on_audio):
        deadline = time.monotonic() + 6
        while not cancel.is_set() and time.monotonic() < deadline:
            try:
                chunk = audio.get(timeout=0.15)
            except queue.Empty:
                continue
            if rec.AcceptWaveform(chunk):
                words = json.loads(rec.Result()).get("text", "")
                if words:
                    phrases.append(words)
        if not cancel.is_set():
            last = json.loads(rec.FinalResult()).get("text", "")
            if last:
                phrases.append(last)
    return "" if cancel.is_set() else " ".join(phrases)

def desktop(jarvis: Jarvis, voice_model: Path | None, allow_tts: bool):
    import tkinter as tk
    from tkinter import scrolledtext, filedialog, messagebox
    root = tk.Tk()
    root.title("JARVIS • 1.4")
    root.geometry("760x570")
    root.minsize(480, 420)
    root.configure(bg="#111111")
    accent = "#F5F5F5"
    tk.Label(root, text="J A R V I S", fg=accent, bg="#111111", font=("Arial", 24, "bold")).pack(pady=(15, 5))
    status = tk.StringVar(value="Готов • текстовый режим")
    tk.Label(root, textvariable=status, fg=accent, bg="#111111").pack()
    transcript = scrolledtext.ScrolledText(root, bg="#1F1F1F", fg="white", wrap=tk.WORD, font=("Arial", 12), relief=tk.FLAT)
    transcript.pack(fill=tk.BOTH, expand=True, padx=18, pady=12)
    transcript.configure(state=tk.DISABLED)
    entry = tk.Entry(root, font=("Arial", 13))
    entry.pack(fill=tk.X, padx=18)
    bottom = tk.Frame(root, bg="#111111")
    bottom.pack(fill=tk.X, padx=18, pady=12)
    tts_enabled = tk.BooleanVar(value=False)
    if allow_tts:
        tk.Checkbutton(bottom, text="Голосовые ответы", variable=tts_enabled, bg="#111111", fg=accent, selectcolor="#222222").pack(side=tk.RIGHT)
    results = queue.Queue()
    active: threading.Thread | None = None
    event = threading.Event()
    generation = 0
    speech: subprocess.Popen | None = None
    closing = False

    def append(label, contents):
        transcript.configure(state=tk.NORMAL)
        transcript.insert(tk.END, f"{label}: {contents}\n\n")
        transcript.see(tk.END)
        transcript.configure(state=tk.DISABLED)

    append("Jarvis", "На связи. Введи обычный вопрос или команду. «Команды» покажет возможности.")

    def silence():
        nonlocal speech
        if speech is not None and speech.poll() is None:
            speech.terminate()
        speech = None

    def stop():
        nonlocal generation
        event.set()
        generation += 1
        silence()
        jarvis.stop()
        status.set("Остановлено • готов")
        append("Jarvis", "Остановлено.")

    def job(prompt, use_mic, job_id, token):
        try:
            if use_mic:
                prompt = listen_once(voice_model, token)
                if not prompt or token.is_set():
                    results.put((job_id, "", "Речь не распознана." if not token.is_set() else ""))
                    return
            # Explicit push-to-talk itself is a user action; no wake word needed.
            response = jarvis.handle(prompt, token)
            if not token.is_set() or parse(prompt).kind == "stop":
                results.put((job_id, prompt if use_mic else "", response))
        except Exception as exc:
            if not token.is_set():
                results.put((job_id, "", f"Не удалось выполнить: {exc}"))

    def start(prompt="", use_mic=False):
        nonlocal active, event, generation
        if not use_mic and parse(prompt).kind == "stop":
            stop()
            return
        if active is not None and active.is_alive():
            append("Jarvis", "Ожидаю завершения предыдущего запроса. Для отмены нажми «Стоп».")
            return
        silence()
        event = threading.Event()
        generation += 1
        status.set("Микрофон включён на 6 секунд • локально" if use_mic else "Выполняю…")
        if not use_mic:
            append("Ты", prompt)
        active = threading.Thread(target=job, args=(prompt, use_mic, generation, event), daemon=True)
        active.start()

    def send(event_=None):
        prompt = entry.get().strip()
        if prompt:
            entry.delete(0, tk.END)
            start(prompt)

    def poll():
        nonlocal speech
        if closing:
            return
        try:
            while True:
                job_id, heard, response = results.get_nowait()
                if job_id != generation:
                    continue
                if heard:
                    append("Ты", heard)
                if response:
                    append("Jarvis", response)
                    if allow_tts and tts_enabled.get() and jarvis.state.mode != "quiet":
                        silence()
                        try:
                            speech = subprocess.Popen([sys.executable, "-c", "import pyttsx3,sys; e=pyttsx3.init(); e.say(sys.stdin.read()); e.runAndWait()"], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                            if speech.stdin:
                                speech.stdin.write(response[:2000].encode("utf-8"))
                                speech.stdin.close()
                        except (OSError, ImportError):
                            status.set("Голос недоступен • текстовый ответ")
                status.set("Готов • " + jarvis.state.mode)
        except queue.Empty:
            pass
        if active is None or not active.is_alive():
            try:
                for reminder in jarvis.tick():
                    append("Напоминание", reminder)
            except OSError as exc:
                status.set(f"Ошибка записи: {exc}")
        root.after(250, poll)

    def quit_():
        nonlocal closing
        closing = True
        event.set()
        silence()
        if jarvis.browser_bridge is not None:
            jarvis.browser_bridge.close()
        root.destroy()

    def pair_browser():
        if jarvis.browser_bridge is None:
            from browser_bridge import BrowserBridge
            jarvis.browser_bridge = BrowserBridge()
        code = jarvis.browser_bridge.pairing_code
        root.clipboard_clear()
        root.clipboard_append(code)
        messagebox.showinfo("Локальное подключение браузера", "Код скопирован. Установи расширение browser-extension из папки Jarvis в Chrome/Edge и вставь код в его настройки. Данные вкладок не передаются. Код действует до закрытия Jarvis.")
    tk.Button(bottom, text="Браузер", command=pair_browser).pack(side=tk.RIGHT,padx=6)
    tk.Button(bottom, text="Отправить", command=send, bg="#F5F5F5", fg="#111111").pack(side=tk.LEFT, padx=(0, 7))
    tk.Button(bottom, text="Стоп", command=stop).pack(side=tk.LEFT)
    tk.Button(bottom, text="Проверить обновления", command=lambda:start("проверь обновления")).pack(side=tk.RIGHT,padx=6)
    tk.Button(bottom, text="Папка поиска", command=lambda: (lambda p:start("папка поиска "+p) if p else None)(filedialog.askdirectory())).pack(side=tk.RIGHT,padx=6)
    if voice_model:
        tk.Button(bottom, text="Микрофон • 6 с", command=lambda: start(use_mic=True)).pack(side=tk.LEFT, padx=7)
    entry.bind("<Return>", send)
    root.protocol("WM_DELETE_WINDOW", quit_)
    root.after(250, poll)
    entry.focus_set()
    root.mainloop()

def main():
    parser = argparse.ArgumentParser(description="Jarvis Portable • Python 3.11+")
    parser.add_argument("--intent-check",help="Print recognized command type without acting")
    parser.add_argument("--self-test", action="store_true", help="Run offline smoke check")
    parser.add_argument("--cli", action="store_true", help="Text-only terminal mode")
    parser.add_argument("--data", type=Path, default=home_data(), help="Local state file")
    parser.add_argument("--voice-model", type=Path, help="Local Vosk model directory; opt in to push-to-talk")
    parser.add_argument("--allow-tts", action="store_true", help="Show optional TTS switch (off initially)")
    args = parser.parse_args()
    if args.intent_check is not None:
        print(json.dumps({"kind":parse(args.intent_check).kind},ensure_ascii=False));return
    if args.self_test:
        checks = [("Джарвис, новости Украины", "news"), ("Джарвис, почему небо голубое?", "chat"), ("открой браузер", "open"), ("режим работы", "mode"), ("стоп", "stop")]
        if not all(parse(s).kind == expected for s, expected in checks):
            raise SystemExit("FAIL: router")
        print("PASS: portable Jarvis router smoke test; no network or device access")
        return
    jarvis = Jarvis(State(args.data))
    if args.cli:
        print("Jarvis • текстовый режим. «выход» завершает программу.")
        while True:
            try:
                for reminder in jarvis.tick():
                    print("Напоминание:", reminder)
                text = input("> ")
                if text.strip().lower() in ("выход", "exit"):
                    break
                print(jarvis.handle(text))
            except EOFError:
                break
            except KeyboardInterrupt:
                jarvis.stop()
                print("\nОстановлено.")
            except OSError as exc:
                print(f"Ошибка: {exc}")
        return
    try:
        desktop(jarvis, args.voice_model, args.allow_tts)
    except (ImportError, RuntimeError) as exc:
        print(f"Desktop недоступен ({exc}). Запусти с --cli.")
    except Exception as exc:
        # Handles Tk TclError in headless Linux without claiming desktop works.
        if exc.__class__.__name__ == "TclError":
            print(f"Desktop недоступен ({exc}). Запусти с --cli.")
        else:
            raise

if __name__ == "__main__":
    main()
