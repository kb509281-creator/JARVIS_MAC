"""Portable signed release checker; no credentials or automatic executable launch."""
from __future__ import annotations
import base64, hashlib, json, os, platform, shutil, tempfile
import urllib.request, urllib.parse
from pathlib import Path
from typing import Callable

VERSION="1.4"
BUILD=12
PINNED_KEY="Wu1mrSo+QXcFFbvvS0nN5eJtkmHWxMQy86++quBUyo0="
PRIVATE_RELEASES="https://github.com/kb509281-creator/JARVIS_MAC/releases/latest"
PUBLIC_CHANNEL="https://github.com/kb509281-creator/JARVIS_UPDATES/releases/latest/download/"
MAX_ARTIFACT=100_000_000

def target()->str:
    system=platform.system().lower()
    if system not in ("windows","linux"):return "portable"
    return system

def asset_name(os_name:str)->str:
    if os_name not in ("windows","linux","portable"):raise ValueError("Unsupported platform")
    return "Jarvis-"+os_name+"-source.zip"

def verify_manifest(data:bytes,signature:bytes,os_name:str,key_b64:str=PINNED_KEY)->dict:
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
    if len(data)>16_384 or len(signature)!=64:raise ValueError("Некорректная подпись")
    Ed25519PublicKey.from_public_bytes(base64.b64decode(key_b64,validate=True)).verify(signature,data)
    result=json.loads(data)
    if set(result)!={"format","version","build","platform","artifact","sha256","bytes"} or result["format"]!=1 or result["platform"]!=os_name or result["artifact"]!=asset_name(os_name) or result["version"]!=VERSION or type(result["build"]) is not int or result["build"]<1 or type(result["bytes"]) is not int or not 1<=result["bytes"]<=MAX_ARTIFACT:raise ValueError("Манифест не подходит к этой платформе")
    digest=result["sha256"]
    if not isinstance(digest,str) or len(digest)!=64 or any(ch not in "0123456789abcdef" for ch in digest):raise ValueError("Некорректный хеш")
    return result

def verify_archive(path:Path,meta:dict)->None:
    if path.is_symlink() or not path.is_file() or path.stat().st_size!=meta["bytes"]:raise ValueError("Размер пакета не совпадает")
    digest=hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda:stream.read(1_048_576),b""):digest.update(chunk)
    if digest.hexdigest()!=meta["sha256"]:raise ValueError("Контрольная сумма пакета не совпадает")

class SafeRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,req,fp,code,msg,headers,newurl):
        u=urllib.parse.urlsplit(newurl)
        if u.scheme!="https" or u.username or u.password or u.hostname not in ("github.com","release-assets.githubusercontent.com","objects.githubusercontent.com","github-releases.githubusercontent.com"):raise ValueError("Недопустимый адрес обновления")
        return super().redirect_request(req,fp,code,msg,headers,newurl)

def remote_bytes(name:str,limit:int)->bytes:
    if "/" in name or "\\" in name:raise ValueError("Недопустимое имя файла")
    opener=urllib.request.build_opener(SafeRedirect())
    with opener.open(PUBLIC_CHANNEL+name,timeout=12) as res:
        data=res.read(limit+1)
        if len(data)>limit:raise ValueError("Пакет слишком большой")
        return data

def check_and_download(home:Path,open_url:Callable[[str],bool],os_name:str|None=None)->str:
    os_name=os_name or target()
    base=home/"updates"
    manifest="Jarvis-"+os_name+".manifest.json";signature="Jarvis-"+os_name+".manifest.sig"
    try:
        # Owner-controlled local feed (e.g. install on own machine). No key input.
        current=base/"latest"
        folder=base if not current.exists() else base/current.read_text().strip()
        if folder.is_symlink() or folder.resolve().parent not in (base.resolve().parent,base.resolve()):
            raise ValueError("Некорректный локальный канал")
        local=(folder/manifest).is_file()
        remote=os.environ.get("JARVIS_PUBLIC_UPDATES")=="1"
        if not local and not remote:
            if open_url(PRIVATE_RELEASES):
                return "Открыл приватный релиз в браузере. Вход в GitHub нужен только для закрытого репозитория. Автоматический общедоступный канал сборок пока не включён."
            return "Проверь приватный релиз: "+PRIVATE_RELEASES
        data=(folder/manifest).read_bytes() if local else remote_bytes(manifest,16384)
        sig=(folder/signature).read_bytes() if local else remote_bytes(signature,64)
        meta=verify_manifest(data,sig,os_name)
        if meta["build"]<=BUILD:return "Установлена актуальная сборка."
        dest=home/"downloads"/("build-"+str(meta["build"]));dest.mkdir(parents=True,exist_ok=True)
        output=dest/meta["artifact"]
        with tempfile.TemporaryDirectory(dir=dest) as tmp:
            candidate=Path(tmp)/meta["artifact"]
            if local:shutil.copyfile(folder/meta["artifact"],candidate)
            else:candidate.write_bytes(remote_bytes(meta["artifact"],meta["bytes"]))
            verify_archive(candidate,meta)
            os.replace(candidate,output)
        return "Проверенный подписанный пакет скачан: "+str(output)+". Закрой Jarvis и распакуй новую сборку. Автозапуск скачанного кода отключён."
    except Exception as exc:
        return "Не удалось безопасно проверить обновление: "+type(exc).__name__+"."

