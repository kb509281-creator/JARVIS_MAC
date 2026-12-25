"""Small, explicit OS adapters. No arbitrary shell or forced termination."""
from __future__ import annotations
import os, platform, shutil, subprocess
from pathlib import Path
import webbrowser

ALIASES = {
    "safari":"browser","сафари":"browser","браузер":"browser","хром":"chrome","chrome":"chrome",
    "google chrome":"chrome","edge":"edge","эдж":"edge","firefox":"firefox","фаерфокс":"firefox",
    "телеграм":"telegram","телеграмм":"telegram","телеграме":"telegram","телеграма":"telegram","телеграмма":"telegram","telegram":"telegram","телега":"telegram","телегу":"telegram","тележку":"telegram",
    "чат джипити":"chatgpt","чат гпт":"chatgpt","chatgpt":"chatgpt","джипити":"chatgpt","gpt":"chatgpt",
    "discord":"discord","дискорд":"discord","дискордик":"discord",
    "whatsapp":"whatsapp","ватсап":"whatsapp","вотсап":"whatsapp",
    "apple music":"music","эпл мьюзик":"music","епл мьюзик":"music","эпл мюзик":"music","епл мюзик":"music","музыку":"music",
}
LINKS={"browser":"https://www.google.com/","chrome":"https://www.google.com/","edge":"https://www.google.com/","firefox":"https://www.google.com/","telegram":"https://web.telegram.org/","chatgpt":"https://chatgpt.com/","discord":"https://discord.com/app","whatsapp":"https://web.whatsapp.com/","music":"https://music.apple.com/"}
LINUX_EXES={"chrome":("google-chrome","chromium","chromium-browser"),"edge":("microsoft-edge",),"firefox":("firefox",),"telegram":("telegram-desktop",),"discord":("discord",)}
WIN_EXES={"chrome":("chrome.exe",),"edge":("msedge.exe",),"firefox":("firefox.exe",),"telegram":("Telegram.exe",),"discord":("Discord.exe",),"chatgpt":("ChatGPT.exe",),"whatsapp":("WhatsApp.exe",)}
APP_LABEL={"browser":"браузер","chrome":"Chrome","edge":"Edge","firefox":"Firefox","telegram":"Telegram","chatgpt":"ChatGPT","discord":"Discord","whatsapp":"WhatsApp","music":"Apple Music"}

def canonical_app(name:str)->str|None:
    return ALIASES.get(name.casefold().strip())

def open_app(name:str,open_url=webbrowser.open)->str:
    key=canonical_app(name) or (name if name in LINKS else None)
    if not key:
        from installed_apps import open_installed
        return open_installed(name,platform.system())
    if key=="browser":return "Открываю браузер." if open_url(LINKS[key]) else "Не удалось открыть браузер."
    system=platform.system()
    if system=="Linux":
        for candidate in LINUX_EXES.get(key,()):
            exe=shutil.which(candidate)
            if exe:
                try:subprocess.Popen([exe],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);return "Открываю "+APP_LABEL[key]+"."
                except OSError:pass
    if system=="Windows":
        paths={
            "chrome":[Path(os.environ.get("PROGRAMFILES","C:/Program Files"))/"Google/Chrome/Application/chrome.exe",Path(os.environ.get("LOCALAPPDATA","C:/"))/"Google/Chrome/Application/chrome.exe"],
            "edge":[Path(os.environ.get("PROGRAMFILES(X86)","C:/Program Files (x86)"))/"Microsoft/Edge/Application/msedge.exe"],
            "firefox":[Path(os.environ.get("PROGRAMFILES","C:/Program Files"))/"Mozilla Firefox/firefox.exe"],
            "telegram":[Path(os.environ.get("APPDATA","C:/"))/"Telegram Desktop/Telegram.exe"],
        }
        for path in paths.get(key,[]):
            if path.is_file():
                try:subprocess.Popen([str(path)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);return "Открываю "+APP_LABEL[key]+"."
                except OSError:pass
        scheme={"telegram":"tg://","discord":"discord://","whatsapp":"whatsapp://"}.get(key)
        if scheme:
            try:os.startfile(scheme);return "Запросил открытие "+APP_LABEL[key]+"."
            except OSError:pass
    if key in LINKS:return ("Открываю "+APP_LABEL[key]+" в браузере.") if open_url(LINKS[key]) else "Не удалось открыть приложение."
    return "Не нашёл приложение."

def _win_close(names:tuple[str,...])->str:
    import ctypes
    from ctypes import wintypes as w
    user32=ctypes.WinDLL("user32",use_last_error=True);kernel=ctypes.WinDLL("kernel32",use_last_error=True)
    user32.GetWindowThreadProcessId.argtypes=[w.HWND,ctypes.POINTER(w.DWORD)];user32.GetWindowThreadProcessId.restype=w.DWORD
    user32.IsWindowVisible.argtypes=[w.HWND];user32.IsWindowVisible.restype=w.BOOL
    user32.GetWindowTextLengthW.argtypes=[w.HWND];user32.GetWindowTextLengthW.restype=ctypes.c_int
    kernel.OpenProcess.argtypes=[w.DWORD,w.BOOL,w.DWORD];kernel.OpenProcess.restype=w.HANDLE
    kernel.QueryFullProcessImageNameW.argtypes=[w.HANDLE,w.DWORD,w.LPWSTR,ctypes.POINTER(w.DWORD)];kernel.QueryFullProcessImageNameW.restype=w.BOOL
    kernel.CloseHandle.argtypes=[w.HANDLE]
    user32.PostMessageW.argtypes=[w.HWND,w.UINT,w.WPARAM,w.LPARAM];user32.PostMessageW.restype=w.BOOL
    matches=[];known={x.casefold() for x in names}
    callback=ctypes.WINFUNCTYPE(w.BOOL,w.HWND,w.LPARAM)
    @callback
    def inspect(hwnd,_):
        if not user32.IsWindowVisible(hwnd) or not user32.GetWindowTextLengthW(hwnd):return True
        pid=w.DWORD();user32.GetWindowThreadProcessId(hwnd,ctypes.byref(pid));h=kernel.OpenProcess(0x1000,False,pid.value)
        if h:
            try:
                buf=ctypes.create_unicode_buffer(32768);size=w.DWORD(len(buf))
                if kernel.QueryFullProcessImageNameW(h,0,buf,ctypes.byref(size)) and Path(buf.value).name.casefold() in known:matches.append(hwnd)
            finally:kernel.CloseHandle(h)
        return True
    user32.EnumWindows(callback,0)
    if len(matches)!=1:return "Не удалось однозначно определить окно; закрой нужное вручную."
    if not user32.PostMessageW(matches[0],0x0010,0,0):return "Программа не приняла запрос закрытия."
    return "Запросил обычное закрытие окна; проверь, нужно ли сохранить изменения."

def _linux_close(names:tuple[str,...])->str:
    exe=shutil.which("wmctrl")
    if not exe or not os.environ.get("DISPLAY"):return "На этой системе нет поддерживаемого адаптера окон X11; закрой программу вручную."
    result=subprocess.run([exe,"-lp"],capture_output=True,text=True,timeout=4)
    if result.returncode:return "Не удалось получить список окон."
    matches=[]
    for line in result.stdout.splitlines():
        p=line.split(None,4)
        if len(p)<4 or not p[2].isdigit():continue
        try:process=Path("/proc")/p[2]/"comm";name=process.read_text().strip()
        except OSError:continue
        if name.casefold() in {x.casefold() for x in names} and p[0].startswith("0x"):matches.append(p[0])
    if len(matches)!=1:return "Не удалось однозначно определить окно; ничего не закрыл."
    if subprocess.run([exe,"-ic",matches[0]],capture_output=True,timeout=4).returncode:return "Окно не приняло запрос."
    return "Запросил обычное закрытие окна; проверь сохранение."

def close_app(name:str)->str:
    key=canonical_app(name)
    if not key or key=="browser":return "Назови конкретное приложение. Ничего не закрыл."
    try:
        if platform.system()=="Windows" and WIN_EXES.get(key):return _win_close(WIN_EXES[key])
        if platform.system()=="Linux" and LINUX_EXES.get(key):return _linux_close(LINUX_EXES[key])
    except (OSError,ValueError,subprocess.SubprocessError):return "Не удалось безопасно закрыть приложение."
    return "Эта программа не поддерживается адаптером закрытия; ничего не закрыл."
