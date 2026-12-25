"""Fresh read-only classifier holdout after tightening. Synthetic authored; not production accuracy."""
import ast,json,pathlib,statistics,sys,time
root=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'portable'))
from fast_intent import predict
from jarvis_core import parse
from train_intents import norm,TRAIN,TEST
data={
"clock":["мне скажи который час сейчас","который нынче час","подскажи время пожалуйста сейчас","точное время мне подскажи","время сейчас скажи мне","какое время у нас сейчас","скільки часу зараз підкажи","what is the time now please","what time now","current time tell me"],
"date":["сегодня дата какая подскажи","какое число сейчас назови","скажи какое сегодня число пожалуйста","день месяца сегодня какой","дату на сегодня сообщи","сегодняшнюю дату мне подскажи","сьогодні яка дата підкажи","tell me what date today","current date please","какая сегодня дата пожалуйста"],
"hello":["приветствую тебя","эй привет ты на связи","привет ты слышишь меня","на связи ты сейчас","ты ещё здесь","доброе утро тебе","ты где на связи","hi my friend","hello there friend","ти тут ще"],
"help":["что ты конкретно умеешь","твои возможности покажи пожалуйста","подскажи какие твои функции","перечисли мне свои команды","скажи что ты умеешь","твои умения покажи","покажи мені свої можливості","tell me what you can do","show your capabilities","what can you do please"],
"diagnostics":["пожалуйста проверь состояние системы","проверь мне состояние компьютера","проведи диагностику моего пк","покажи информацию системы","сделай проверку системы","проверка состояния моего мака","перевір стан компютера будь ласка","system diagnostics now","check my computer health","show the system information"],
"other":["привет это название альбома","привет передай сестре пожалуйста","как мне узнать текущее время","когда будет время поезда","текущая дата в отчёте неправильная","сегодня какое число записано в договоре","число событий сегодня","сколько часов работает макбук от батареи","дата начала отпуска","время загрузки страницы","расскажи о времени в физике","сказать привет по французски","ты тут а я ухожу","привет выключи монитор","ты еще здесь чтобы закрыть браузер","проверку состояния файла сделай","диагностика системы охлаждения машины","проверь состояние моего заказа","покажи информацию о компании","зачем нужна проверка компьютера","почему ты не отвечаешь","что ты умеешь в музыке","что умеет этот компьютер","покажи команды python","какие команды в браузере","список функций калькулятора","какие возможности у редактора","время когда откроется магазин","дата дня рождения друга","назови время рейса","поставь время на таймере","сколько времени на часах у друга","в какое время начнется фильм","не надо говорить время сейчас","я не просил проверять компьютер","цитата \"скажи время\"","если произнесу \"открой приложение\"","что значит сегодняшний день в истории","сьогодні число учнів на уроці","котра година початку фільму","підкажи дату народження","ти тут не відповідай","що ти вмієш у фотошопі","перевір стан машини","what time does class start today","current date of birth","show python commands","how to check computer health","is it time to go","hello to my brother","what do you think about system diagnostics","check my computer's warranty","do not check the system","tell me the time zone in Kyiv","what are the features of this browser","i want to set a timer","could you write today's date in a note","what time is the appointment","say the word hello","do not tell me today's date"]
}
seen={norm(x) for corpus in (TRAIN,TEST) for rows in corpus.values() for x in rows}
for name,var in [('evaluate_runtime.py','samples'),('evaluate_blind.py','data')]:
    tree=ast.parse((root/'training'/name).read_text())
    for item in tree.body:
        if isinstance(item,ast.Assign) and any(isinstance(t,ast.Name) and t.id==var for t in item.targets):
            d=ast.literal_eval(item.value);seen|={norm(x) for rows in d.values() for x in rows}
pairs=[(s,k) for k,rows in data.items() for s in rows if norm(s) not in seen]
assert len(pairs)>=100
result=[];elapsed=[]
for phrase,expected in pairs:
    start=time.perf_counter_ns();actual=predict(phrase);elapsed.append((time.perf_counter_ns()-start)/1e6)
    route=parse(phrase).kind
    result.append(dict(phrase=phrase,expected=expected,fast=actual,parser=route))
accepted=[r for r in result if r["fast"]]
wrong=[r for r in accepted if r["fast"]!=r["expected"]]
positives=[r for r in result if r["expected"]!="other"]
negatives=[r for r in result if r["expected"]=="other"]
report=dict(total=len(result),positive=len(positives),negative=len(negatives),accepted=len(accepted),wrong_accepted=len(wrong),positive_correct=sum(r["fast"]==r["expected"] for r in positives),negative_false_accepted=sum(bool(r["fast"]) for r in negatives),median_model_ms=statistics.median(elapsed),p95_model_ms=statistics.quantiles(elapsed,n=20)[18],results=result)
print({k:v for k,v in report.items() if k!="results"})
print("Wrong accepts:",wrong)
(root/'training'/'readonly_holdout_eval.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
