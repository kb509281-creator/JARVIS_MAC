"""User-authored local aliases to a small typed catalog (not executable code or LLM memory)."""
from __future__ import annotations
import re
from timer_intent import timer_intent

def alias_name(value:str)->str|None:
    n=" ".join(value.casefold().replace("ё","е").split())
    if not 3<=len(n)<=40 or not 1<=len(n.split())<=4 or not all(c.isalnum() or c==" " for c in n):return None
    if n in {"стоп","отмена","да","нет","команда","команды","stop","yes","no"}:return None
    return n

# These canonical commands are deliberately small and identical in purpose across OSes.
COMMANDS={
    "который час":"который час","время":"который час","дата":"дата","какое сегодня число":"дата",
    "диагностика":"диагностика","проверь мак":"диагностика","проверь компьютер":"диагностика",
    "давай поработаем":"давай поработаем","рабочий режим":"давай поработаем","режим работы":"давай поработаем",
    "давай отдохнем":"давай отдохнем","режим отдыха":"давай отдохнем",
    "тихий режим":"помолчи","помолчи":"помолчи","сколько осталось на таймере":"сколько осталось на таймере","отмени таймер":"отмени таймер",
    "открой telegram":"открой telegram","открой телеграм":"открой telegram","открой телегу":"открой telegram",
    "открой chatgpt":"открой chatgpt","открой чат джипити":"открой chatgpt",
    "открой safari":"открой браузер","открой сафари":"открой браузер","открой браузер":"открой браузер",
    "открой firefox":"открой firefox","открой chrome":"открой chrome","открой хром":"открой chrome",
    "открой discord":"открой discord","открой дискорд":"открой discord",
}
def canonical_alias_target(value:str)->str|None:
    if not 1<=len(value)<=120 or not all(c.isalnum() or c.isspace() for c in value) or any(c in value for c in "\n\r\t"):return None
    n=" ".join(value.casefold().replace("ё","е").split())
    if n in COMMANDS:return COMMANDS[n]
    timer=timer_intent(n)
    if timer and timer[0]=="timer":return "таймер на "+timer[1]+" секунд"
    return None

def alias_intent(raw:str)->tuple[str,str]|None:
    n=raw.strip(" ,.?!")
    if n.casefold() in {"мои команды","покажи мои команды","список моих команд"}:return ("alias_list","")
    m=re.fullmatch(r"(?:запомни|новая) команд[ау]\s+(.+?)\s+означает\s+(.+)",n,re.I)
    if m:
        name=alias_name(m[1]);command=canonical_alias_target(m[2])
        return ("alias_save",name+"\n"+command) if name and command else ("alias_invalid","")
    m=re.fullmatch(r"(выполни|забудь) команду\s+(.+)",n,re.I)
    if m:
        name=alias_name(m[2])
        return ("alias_run" if m[1].casefold()=="выполни" else "alias_forget",name) if name else ("alias_invalid","")
    if re.match(r"^(?:запомни команду|новая команда|выполни команду|забудь команду)\b",n,re.I):return ("alias_invalid","")
    return None
def load_aliases(value)->dict[str,str]:
    if not isinstance(value,dict):return {}
    result={}
    for name,target in list(value.items())[:50]:
        if not isinstance(name,str) or not isinstance(target,str):continue
        n=alias_name(name);canonical=canonical_alias_target(target)
        if n and canonical:result[n]=canonical
    return result
