"""Final fresh blind holdout. Do not tune against this file; if changes, create new holdout."""
import sys,pathlib,time,statistics,json
root=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'portable'))
from fast_intent import predict
from jarvis_core import parse
from train_intents import norm,TRAIN,TEST
from evaluate_runtime import samples as dev # development evaluation prints results
data={
'clock':['так а какое у нас сейчас время','часы сколько показывают сейчас','назови мне текущее время пожалуйста','подскажи время по часам','час сейчас какой','время сейчас точное какое','котра година зараз підкажи','what is the current time','time right now please','сколько реально времени сейчас'],
'date':['какая у нас сегодня дата','пожалуйста подскажи дату сегодня','число какое нынче сегодня','сегодняшнюю дату назови','число дня сегодня какое','текущую дату скажи пожалуйста','підкажи сьогоднішню дату','tell me the date today','what date is today please','какая дата на сегодня'],
'hello':['здарова ты тут','алло привет ты здесь','привет мой друг','здравствуйте доброе утро','добрый вечер помощник','ты на месте сейчас','привіт ти на місці','hey are you there','hello are you there','день добрый тебе'],
'help':['что у тебя за возможности','какие свои команды можешь назвать','твои функции перечисли','что именно ты умеешь','какие функции у тебя есть','покажи твои умения','перерахуй свої можливості','tell me your capabilities','your commands please','покажи какие у тебя есть команды'],
'diagnostics':['проверь систему моего компьютера','проведи диагностику компьютера','покажи состояние моего мака','сделай проверку моего ноутбука','диагностику моей системы проведи','проверь состояние пк','діагностику системи зроби','check computer system status','show my system diagnostics','сделай диагностику всей системы'],
'other':['что у тебя со временем реакции','сколько времени назад запустился мак','я не хочу знать время','открой приложение часы','таймер на час','скажи время работы магазина','какого числа родился брат','сегодня дата в документе неверная','напиши мне дату в телеграм','что ты умеешь в программировании','какие возможности у фотошопа','твои команды не работают','как сделать диагностику системы','зачем нужна диагностика компьютера','диагностика системы охлаждения автомобиля','почему мой друг не отвечает привет','привет передать ему можешь','ты тут пожалуйста открой сафари','цитирую «добрый вечер»','привет это название песни','что такое абсолютное время','расскажи что умеет искусственный интеллект','проверка компьютера сколько стоит','диагностика ноутбука ремонт цена','сколько времени лететь до киева','дата сегодняшнего рейса','как показать системную информацию','какие команды знает терминал мак','my current time zone is what','what is the date of the exam again','please do not show the current date','say hello to dad','how to run system diagnostics please','check the price of a computer','what are the commands in git','котра година у фільмі','не перевіряй стан системи','як відкрити термінал','привіт передай мамі','покажи дату релиза игры','покажи мне список приложений','сегодня число новых сообщений','ты тут чтобы отправить сообщение','какое приложение открыто сейчас','запиши что сегодня дата важная','скажи на каком сейчас времени остановился ролик','проверка системы безопасности компании','время по маршруту автобуса','what is the time of the football match','если ты тут то сделай диагностику']
}
seen={norm(x) for rows in [TRAIN,TEST,dev] for ss in rows.values() for x in ss}
pairs=[(s,k) for k,ss in data.items() for s in ss]
assert not {norm(x) for x,_ in pairs}&seen
res=[];dur=[];parse_dur=[]
for s,k in pairs:
    st=time.perf_counter_ns();p=predict(s);dur.append((time.perf_counter_ns()-st)/1e6)
    st=time.perf_counter_ns();route=parse(s).kind;parse_dur.append((time.perf_counter_ns()-st)/1e6)
    res.append({'phrase':s,'expected':k,'fast':p,'parser':route})
accepted=[r for r in res if r['fast'] is not None]
result={'count':len(pairs),'accepted':len(accepted),'wrong':sum(r['fast']!=r['expected'] for r in accepted),'positive_recall':sum(r['fast']==r['expected'] and r['expected']!='other' for r in res)/50,'median_ms':statistics.median(dur),'parser_median_ms':statistics.median(parse_dur),'results':res}
print({k:v for k,v in result.items() if k!='results'})
print('Wrong accepts',[r for r in accepted if r['fast']!=r['expected']])
(root/'training'/'blind_eval.json').write_text(json.dumps(result,ensure_ascii=False,indent=2))
