"""Resolve exact installed UI app names from OS app registries; no arbitrary commands."""
from __future__ import annotations
import configparser, os, re, subprocess, shutil
from pathlib import Path
from dataclasses import dataclass

@dataclass(frozen=True)
class AppEntry:
    label:str
    entry:Path
    desktop_id:str|None=None

def clean(name:str)->str:
    return ' '.join(re.sub(r'[^\w]+',' ',name.casefold()).split())

def valid_name(name:str)->bool:
    # Only names, never file paths, shell operators, multi-action sequences or admin utilities.
    if not name or len(name)>100 or re.search(r'[\\/;|&$`<>\r\n]',name):return False
    n=clean(name)
    if not n or re.search(r'\b(?:все|затем|потом)\b| и ',n):return False
    return not any(x in n.split() for x in ('powershell','cmd','sudo','shell','bash','zsh','regedit','терминал'))

def windows_entries(roots:list[Path])->list[AppEntry]:
    out=[]
    for root in roots:
        if not root.is_dir():continue
        for f in root.rglob('*.lnk'):
            if f.is_file() and not f.is_symlink() and f.resolve().is_relative_to(root.resolve()) and valid_name(f.stem):out.append(AppEntry(f.stem,f))
    return out

def linux_entries(roots:list[Path])->list[AppEntry]:
    out=[];seen=set()
    for root in roots:
        if not root.is_dir():continue
        for f in root.rglob('*.desktop'):
            if not f.is_file() or f.is_symlink() or not f.resolve().is_relative_to(root.resolve()):continue
            desktop=f.relative_to(root).as_posix().replace('/','-')
            if desktop in seen:continue
            seen.add(desktop)
            c=configparser.ConfigParser(interpolation=None,strict=False)
            try:
                c.read(f,encoding='utf-8');d=c['Desktop Entry'];name=d.get('Name','');exe=d.get('Exec','')
                if d.get('Type','')!='Application' or any(d.get(x,'false').casefold()=='true' for x in ('Hidden','NoDisplay','Terminal')) or not exe or not valid_name(name):continue
                if re.match(r'^\s*(?:sh|bash|zsh|sudo|pkexec|/bin/sh|/bin/bash)\b',exe,re.I):continue
            except (OSError,ValueError,KeyError,configparser.Error):continue
            out.append(AppEntry(name,f,desktop))
    return out

def exact(entries:list[AppEntry],name:str)->AppEntry|None:
    if not valid_name(name):return None
    n=clean(name);matches=[a for a in entries if clean(a.label)==n]
    return matches[0] if len(matches)==1 else None

def open_installed(name:str,system:str)->str:
    if not valid_name(name):return 'Назови конкретное обычное приложение; команды системы не запускаю.'
    if system=='Windows':
        data=os.environ.get('APPDATA');program=os.environ.get('PROGRAMDATA')
        roots=[Path(v)/'Microsoft/Windows/Start Menu/Programs' for v in (data,program) if v]
        one=exact(windows_entries(roots),name)
        if not one:return 'Не нашёл единственное установленное приложение с таким названием. Уточни его имя из меню Пуск.'
        try:os.startfile(str(one.entry));return 'Запросил открытие '+one.label+'.'
        except OSError:return 'Не удалось открыть выбранное приложение.'
    if system=='Linux':
        data=Path(os.environ.get('XDG_DATA_HOME',str(Path.home()/'.local/share')))
        dirs=[Path(x) for x in os.environ.get('XDG_DATA_DIRS','/usr/local/share:/usr/share').split(':') if x]
        one=exact(linux_entries([data/'applications']+[d/'applications' for d in dirs]),name)
        exe=shutil.which('gtk-launch')
        if not one or not exe:return 'Не нашёл приложение однозначно в меню или недоступен системный запуск.'
        try:subprocess.Popen([exe,one.desktop_id],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);return 'Запросил открытие '+one.label+'.'
        except OSError:return 'Не удалось открыть приложение.'
    return 'Открытие из системного меню доступно только на Windows/Linux.'
