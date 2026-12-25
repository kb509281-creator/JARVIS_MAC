"""Small bounded timer grammar; no model-supplied duration or multi-command inference."""
from __future__ import annotations
import re
NUMBERS={"одну":1,"один":1,"одна":1,"две":2,"два":2,"три":3,"четыре":4,"пять":5,"шесть":6,"семь":7,"восемь":8,"девять":9,"десять":10,"пятнадцать":15,"двадцать":20,"тридцать":30,"сорок":40,"шестьдесят":60,"одну":1,"одна":1,"дві":2,"чотири":4,"п'ять":5,"шість":6,"сім":7,"вісім":8,"дев'ять":9,"десять":10,"п'ятнадцять":15,"двадцять":20,"тридцять":30,"one":1,"two":2,"three":3,"four":4,"five":5,"six":6,"seven":7,"eight":8,"nine":9,"ten":10,"fifteen":15,"twenty":20,"thirty":30}
UNITS={"секунда":1,"секунду":1,"секунды":1,"секунд":1,"секунди":1,"сек":1,"second":1,"seconds":1,"sec":1,"secs":1,"минута":60,"минуту":60,"минуты":60,"минут":60,"мин":60,"хвилина":60,"хвилину":60,"хвилини":60,"хвилин":60,"хв":60,"minute":60,"minutes":60,"min":60,"mins":60,"час":3600,"часа":3600,"часов":3600,"година":3600,"годину":3600,"години":3600,"годин":3600,"hour":3600,"hours":3600}
CANCEL={"отмени таймер","сбрось таймер","выключи таймер","останови таймер","таймер отмена","скасуй таймер","зупини таймер","cancel timer","stop timer","cancel the timer"}
STATUS={"сколько осталось на таймере","сколько осталось времени на таймере","сколько времени осталось на таймере","сколько до конца таймера","таймер сколько осталось","скільки залишилося на таймері","скільки часу на таймері","time left on timer","how much time is left on the timer","timer status"}
HALVES={"полминуты":30,"полчаса":1800,"пол минуты":30,"пол часа":1800,"пів хвилини":30,"півхвилини":30,"пів години":1800,"півгодини":1800,"half a minute":30,"half an hour":1800}
PREFIX=r"^(?:(?:поставь|поставить|заведи|запусти|включи|установи|постав|запусти|увімкни)\s+(?:мне\s+)?таймер(?:\s+на)?|таймер(?:\s+на)?|засеки(?:\s+мне)?|засечь|відлічи|відрахуй|засічи|set\s+(?:a\s+|the\s+)?timer(?:\s+for)?|start\s+(?:a\s+|the\s+)?timer(?:\s+for)?|timer(?:\s+for)?)\s+"
def timer_intent(raw:str)->tuple[str,str]|None:
    n=" ".join(raw.lower().replace("ё","е").replace("’","'").strip(" ,.?!").split())
    n=re.sub(r" (?:пожалуйста|плиз|будь ласка)$","",n)
    if n in CANCEL:return ("timer_cancel","")
    if n in STATUS:return ("timer_status","")
    # Full-string grammar, never discard minus signs, embedded quotes, decimals or extra commands.
    m=re.match(PREFIX,n)
    if m:duration=n[m.end():]
    else:
        rev=re.fullmatch(r"(?:поставь|постав|установи) (.+) таймер",n)
        if not rev:return None
        duration=rev[1]
    if duration in HALVES:return ("timer",str(HALVES[duration]))
    tokens=duration.split()
    if len(tokens)!=2:return ("timer_invalid","")
    v,u=tokens
    number=int(v) if re.fullmatch(r"[0-9]{1,5}",v) else NUMBERS.get(v,0)
    seconds=number*UNITS.get(u,0)
    return ("timer",str(seconds)) if 1<=seconds<=86400 else ("timer_invalid","")
