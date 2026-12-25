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

def desktop(jarvis: Jarvis, voice_model: Path | None, allow_tts: bool, ui_test: bool = False):
    import tkinter as tk
    from tkinter import scrolledtext, filedialog, messagebox
    root = tk.Tk()
    from portable_update import VERSION, BUILD
    root.title(f"Jarvis • {VERSION}")
    root.geometry("800x640")
    root.minsize(630, 510)
    bg, panel, line, text, muted = "#101010", "#191919", "#363636", "#F5F5F5", "#B6B6B6"
    root.configure(bg=bg)
    root.option_add("*Font", "TkDefaultFont")
    heading = tk.Frame(root,bg=bg)
    heading.pack(fill=tk.X,padx=24,pady=(20,15))
    identity = tk.Frame(heading,bg=bg)
    identity.pack(side=tk.LEFT)
    tk.Label(identity,text="J A R V I S",fg=text,bg=bg,font=("Arial",24,"bold")).pack(anchor="w")
    tk.Label(identity,text="ПЕРСОНАЛЬНЫЙ АССИСТЕНТ",fg=muted,bg=bg,font=("Arial",9)).pack(anchor="w")
    status = tk.StringVar(value="Готов • текстовый режим")
    status_panel=tk.Frame(heading,bg=panel,highlightthickness=1,highlightbackground=line)
    status_panel.pack(side=tk.RIGHT,ipadx=12,ipady=8)
    tk.Label(status_panel,textvariable=status,fg=text,bg=panel,font=("Arial",10,"bold")).pack()
    tk.Label(status_panel,text=f"Версия {VERSION}  /  сборка {BUILD}",fg=muted,bg=panel,font=("Arial",9)).pack()
    divider=tk.Frame(root,bg=line,height=1); divider.pack(fill=tk.X,padx=24)
    tk.Label(root,text="ДИАЛОГ",fg=muted,bg=bg,font=("Arial",10,"bold")).pack(anchor="w",padx=24,pady=(14,5))
    transcript = scrolledtext.ScrolledText(root,bg=panel,fg=text,wrap=tk.WORD,font=("Arial",12),
        relief=tk.FLAT,highlightthickness=1,highlightbackground=line,padx=16,pady=14,spacing1=2,spacing3=5,height=8,width=56,
        selectbackground="#EEEEEE",selectforeground="#151515")
    transcript.pack(fill=tk.BOTH,expand=True,padx=24,pady=(0,12))
    transcript.tag_configure("role",foreground=muted,font=("Arial",10,"bold"))
    transcript.tag_configure("body",foreground=text)
    transcript.configure(state=tk.DISABLED)
    composer=tk.Frame(root,bg=panel,highlightbackground=line,highlightthickness=1)
    composer.pack(fill=tk.X,padx=24)
    entry=tk.Entry(composer,font=("Arial",13),bg=panel,fg=text,insertbackground=text,
        selectbackground="#EEEEEE",selectforeground="#151515",relief=tk.FLAT,borderwidth=0)
    entry.pack(side=tk.LEFT,fill=tk.X,expand=True,padx=12,pady=13)
    bottom=tk.Frame(root,bg=bg)
    bottom.pack(fill=tk.X,padx=24,pady=(12,5))
    footer=tk.Frame(root,bg=bg)
    footer.pack(fill=tk.X,padx=24,pady=(0,14))
    def button(parent,label,command,primary=False):
        return tk.Button(parent,text=label,command=command,
            bg=text if primary else panel,fg=bg if primary else text,
            activebackground="#D5D5D5" if primary else "#303030",
            activeforeground=bg if primary else text,relief=tk.FLAT,bd=0,padx=12,pady=8,
            highlightthickness=1,highlightbackground=line,highlightcolor="#EEEEEE",cursor="hand2",
            font=("Arial",10,"bold" if primary else "normal"))
    tts_enabled=tk.BooleanVar(value=False)
    if allow_tts:
        tk.Checkbutton(footer,text="Голосовые ответы",variable=tts_enabled,bg=bg,fg=muted,
            activebackground=bg,activeforeground=text,selectcolor=panel,highlightthickness=0).pack(side=tk.RIGHT)
    results = queue.Queue()
    active: threading.Thread | None = None
    event = threading.Event()
    generation = 0
    speech: subprocess.Popen | None = None
    closing = False

    def append(label, contents):
        transcript.configure(state=tk.NORMAL)
        transcript.insert(tk.END, f"{label.upper()}\n", "role")
        transcript.insert(tk.END, f"{contents}\n\n", "body")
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

    def vision_job(prompt, file, install, job_id, token):
        from vision_local import analyze,install as download
        try:
            result=download(token) if install else analyze(Path(file),prompt,token)
            if not token.is_set():results.put((job_id,"",result))
        except Exception:
            if not token.is_set():results.put((job_id,"","Не удалось завершить локальный визуальный анализ."))

    def start_vision(prompt='', install=False):
        nonlocal active,event,generation
        if active is not None and active.is_alive():
            append('Jarvis','Дождись завершения запроса или нажми «Стоп».');return
        if install:
            if not messagebox.askyesno('Визуальный ИИ','Загрузить бесплатную локальную модель Qwen 2.5 VL (около 3,2 ГБ) через установленный Ollama?'):return
            filename=''
        else:
            filename=filedialog.askopenfilename(title='Выбери один снимок нужного окна',filetypes=[('Изображения','*.png *.jpg *.jpeg *.webp')])
            if not filename:return
            if not messagebox.askyesno('Анализ снимка','Передать только выбранное изображение локальному ИИ? Проверь, что на нём нет паролей или личных данных.'):return
        silence();event=threading.Event();generation+=1;status.set('Локальный визуальный ИИ…' if not install else 'Загрузка модели…')
        if not install:append('Ты',prompt or 'Проанализируй выбранное окно')
        active=threading.Thread(target=vision_job,args=(prompt,filename,install,generation,event),daemon=True);active.start()

    def send(event_=None):
        prompt = entry.get().strip()
        if prompt:
            entry.delete(0, tk.END)
            if parse(prompt).kind=="screen_help":start_vision(prompt)
            else:start(prompt)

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
                                speech_text=response
                                if "\n\nСправка из Википедии" in response:speech_text=response.split("\n\nСправка из Википедии",1)[0]+" Источники показал в окне."
                                elif response.startswith("Справка из Википедии"):speech_text="Нашёл справку. Источники и выдержки показал в окне."
                                speech.stdin.write(speech_text[:2000].encode("utf-8"))
                                speech.stdin.close()
                        except (OSError, ImportError):
                            status.set("Голос недоступен • текстовый ответ")
                status.set("Готов • " + jarvis.state.mode)
        except queue.Empty:
            pass
        if jarvis.pop_timer():
            append("Таймер", "Время вышло!")
            if jarvis.state.mode != "quiet":root.bell()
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
    button(composer,"Отправить",send,True).pack(side=tk.RIGHT,padx=5,pady=5)
    button(bottom,"Стоп",stop).pack(side=tk.LEFT,padx=(0,8))
    if voice_model:
        button(bottom,"Микрофон · 6 с",lambda:start(use_mic=True),True).pack(side=tk.LEFT,padx=(0,8))
    button(bottom,"Проверить обновления",lambda:start("проверь обновления")).pack(side=tk.RIGHT)
    button(footer,"Браузер",pair_browser).pack(side=tk.LEFT,padx=(0,8))
    button(footer,"Папка поиска",lambda:(lambda p:start("папка поиска "+p) if p else None)(filedialog.askdirectory())).pack(side=tk.LEFT,padx=(0,8))
    button(footer,"Команды",lambda:start("команды")).pack(side=tk.LEFT)
    button(bottom,"Анализ снимка",start_vision).pack(side=tk.LEFT,padx=(0,8))
    button(footer,"Визуальный ИИ",lambda:start_vision(install=True)).pack(side=tk.LEFT,padx=(8,0))
    entry.bind("<Return>", send)
    root.protocol("WM_DELETE_WINDOW", quit_)
    root.after(250, poll)
    entry.focus_set()
    if ui_test:
        # On an Xvfb/CI display the first Map/Configure events can arrive after
        # idle layout. Observe a real mapped window before validating geometry.
        for _ in range(10):
            root.update()
            if root.winfo_width() >= 630 and entry.winfo_ismapped():break
            time.sleep(0.05)
        if root.winfo_width() < 630 or not entry.winfo_ismapped():
            raise RuntimeError(f"UI layout failed: width={root.winfo_width()}, height={root.winfo_height()}, entry={entry.winfo_ismapped()}")
        root.after(100,quit_)
    root.mainloop()

def main():
    parser = argparse.ArgumentParser(description="Jarvis Portable • Python 3.11+")
    parser.add_argument("--intent-check",help="Print recognized command type without acting")
    parser.add_argument("--ui-test", action="store_true", help="Open and close desktop using temporary state, without network or microphone")
    parser.add_argument("--self-test", action="store_true", help="Run offline smoke check")
    parser.add_argument("--cli", action="store_true", help="Text-only terminal mode")
    parser.add_argument("--data", type=Path, default=home_data(), help="Local state file")
    parser.add_argument("--voice-model", type=Path, help="Local Vosk model directory; opt in to push-to-talk")
    parser.add_argument("--allow-tts", action="store_true", help="Show optional TTS switch (off initially)")
    args = parser.parse_args()
    if args.intent_check is not None:
        print(json.dumps({"kind":parse(args.intent_check).kind},ensure_ascii=False));return
    if args.self_test:
        checks = [("Джарвис, новости Украины", "news"), ("Джарвис, почему небо голубое?", "chat"), ("открой браузер", "open"), ("режим работы", "mode"), ("стоп", "stop"), ("таймер на 5 минут", "timer"), ("отмени таймер", "timer_cancel")]
        if not all(parse(s).kind == expected for s, expected in checks):
            raise SystemExit("FAIL: router")
        print("PASS: portable Jarvis router smoke test; no network or device access")
        return
    if args.ui_test:
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            desktop(Jarvis(State(Path(tmp)/"state.json")),None,False,ui_test=True)
        print("PASS: monochrome desktop UI")
        return
    jarvis = Jarvis(State(args.data))
    if args.cli:
        print("Jarvis • текстовый режим. «выход» завершает программу.")
        done=threading.Event()
        def timer_watch():
            while not done.wait(.2):
                if jarvis.pop_timer():print("\nТаймер: Время вышло!",flush=True)
        timer_worker=threading.Thread(target=timer_watch,daemon=True)
        timer_worker.start()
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
        done.set()
        timer_worker.join(timeout=.5)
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
