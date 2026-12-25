"""Read-only public reference search. No credentials, screenshots, local data or tool execution."""
from __future__ import annotations
from html.parser import HTMLParser
import json,re,threading,urllib.request,urllib.parse
from dataclasses import dataclass

LIMIT=262144
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,*args,**kwargs):return None
class Text(HTMLParser):
    def __init__(self):super().__init__(convert_charrefs=True);self.parts=[]
    def handle_data(self,data):self.parts.append(data)
def clean(value:str,limit=25)->str:
    p=Text();p.feed(value[:4096])
    s=' '.join(''.join(p.parts).split())
    return ' '.join(s.split()[:limit])[:220]
def valid_query(q:str)->bool:
    # Only a plain public topic explicitly typed/spoken by the user; no private fields or URL.
    return (3<=len(q)<=160 and all(c.isalnum() or c in ' -–—.,?!()' for c in q)
            and not re.search(r'\d{5,}|\b(?:пароль|password|секрет|token|токен|ключ|паспорт|pesel|пінкод|пинкод|карта|номер телефона|мой адрес|моя почта)\b',q,re.I))
def language(q):
    if re.search(r'[іїєґ]',q,re.I):return 'uk'
    if re.search(r'[а-яё]',q,re.I):return 'ru'
    return 'en'
def request_url(q):
    q=q.strip()
    if not valid_query(q):raise ValueError('Укажи короткую публичную тему без личных данных, ссылок или паролей.')
    return f'https://{language(q)}.wikipedia.org/w/api.php?'+urllib.parse.urlencode({'action':'query','list':'search','srsearch':q,'srlimit':3,'srprop':'snippet','format':'json','formatversion':'2'})
@dataclass(frozen=True)
class Result:
    title:str
    snippet:str
    url:str
def results(raw:bytes,lang:str):
    if len(raw)>LIMIT or lang not in ('ru','uk','en'):raise ValueError('Ответ слишком большой или неизвестный источник.')
    j=json.loads(raw);rows=j.get('query',{}).get('search',[])
    if not isinstance(rows,list):raise ValueError('Некорректный ответ источника.')
    result=[]
    for row in rows[:3]:
        if not isinstance(row,dict):continue
        pid=row.get('pageid');title=row.get('title');snippet=row.get('snippet')
        if type(pid)!=int or not 1<=pid<=10**12 or not isinstance(title,str) or not isinstance(snippet,str):continue
        title=clean(title,18);snippet=clean(snippet,25)
        if title:result.append(Result(title,snippet,f'https://{lang}.wikipedia.org/?curid={pid}'))
    return result
def fetch(q:str,cancel:threading.Event,summarize=None)->str:
    if cancel.is_set():return ''
    try:url=request_url(q)
    except ValueError as exc:return str(exc)
    opener=urllib.request.build_opener(NoRedirect(),urllib.request.ProxyHandler({}))
    req=urllib.request.Request(url,headers={'User-Agent':'JarvisDesktop/1.4 (personal public-reference client)','Accept':'application/json'})
    try:
        with opener.open(req,timeout=8) as response:
            if response.geturl()!=url:return 'Источник перенаправил запрос. Поиск остановлен.'
            raw=response.read(LIMIT+1)
        if cancel.is_set():return ''
        rows=results(raw,language(q))
    except (OSError,ValueError,TypeError,AttributeError):return 'Не удалось получить справку из Википедии. Можно отдельно открыть поиск в браузере.'
    if not rows:return 'В Википедии не нашёл подходящих результатов. Уточни тему.'
    evidence='Справка из Википедии (выдержки, не окончательная проверка фактов):\n'+'\n'.join(f'[{i}] {r.title}: {r.snippet}\n{r.url}' for i,r in enumerate(rows,1))
    if summarize and not cancel.is_set():
        try: answer=summarize(q,rows,cancel)
        except (OSError,ValueError,TypeError,AttributeError):answer=None
        if cancel.is_set():return ''
        if answer:return 'Краткий ответ локального ИИ по найденным выдержкам: '+answer+'\n\n'+evidence
    return evidence
