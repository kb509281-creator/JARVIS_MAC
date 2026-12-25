"""Fresh independent runtime holdout, never used to fit or threshold the model."""
import json,sys,time,pathlib,statistics
root=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'portable'))
from fast_intent import predict
from jarvis_core import parse
from train_intents import norm,TRAIN,TEST
samples={
'clock':['так сколько сейчас у нас времени','сейчас скажи мне время','какой час теперь по часам','пожалуйста время сейчас назови','скільки зараз на годиннику часу','tell me current time','which hour is it now','можно текущее время','сколько на часах сейчас','время которое сейчас у нас'],
'date':['скажи мне какое число сегодня','подскажи какая нынче дата','какое именно сегодня число','число сегодняшнее','текущая дата какая','яке число нині сьогодні','скажи сегодняшнюю дату мне','какого числа сегодня','what is the date today','please tell me the current date'],
'hello':['ты на связи еще','привет мой помощник','алло ты тут сейчас','доброе утречко','здравствуй джарвис','ты меня слышишь сейчас','эй ты здесь','hello my assistant','hi are you there','ти мене чуєш привіт'],
'help':['что же ты умеешь вообще','подскажи свои возможности','какие же у тебя команды есть','покажи мне твои функции','расскажи свои возможности','у тебя какие команды','я хочу знать твои умения','which commands can you do','list all your capabilities','що саме ти вмієш'],
'diagnostics':['проверь состояние моего компьютера','проведи системную диагностику','можешь проверь систему','сделай диагностику моего мака','проверку состояния ноутбука сделай','покажи состояние моего компьютера','систему на ноутбуке проверь','system health check please','computer diagnostics please','перевір стан системи'],
'other':['ты умеешь писать стихи','ты умеешь в экселе работать','какие команды в терминале','команды для гитхаба','время до обеда сколько','подскажи как узнать время','сегодняшнюю дату запомни','какое число было прошлой недели','что такое время в философии','разбуди меня через час','не называй текущее время','не проверяй компьютер','сколько часов длится поездка','дата следующего обновления','сколько сейчас стоит ноутбук','привет скажи моей маме','привет я хочу закрыть браузер','ты тут закрой приложение','цитата "какая дата"','«который час» значит что','выполни команды из документа','проверь состояние зарядки на телефоне','что ты можешь рассказать про музыку','какое сейчас время в киеве и токио','покажи дату релиза приложения','какой день рождения у тебя','какого числа открывается театр','список команд для плагина','quote what time is it','what is the date of the exam','when does the movie start','please send hello to a friend','dont tell me the date','diagnostics for my car','check your email','скажи слово приветик','не відкривай програму','яка дата випуску гри','підкажи як відкрити браузер','перевір електронну пошту','what commands are in the terminal','время автобуса на завтра','помоги мне с домашкой','what is time dilation','что делать если нет времени','ты здесь мне нужно отправить письмо','диагностика автомобиля','покажи список своих заметок','tell me about computer diagnostics','what day does school start']
}
def main():
    seen={norm(x) for rows in [TRAIN,TEST] for ss in rows.values() for x in ss}
    rows=[(s,k) for k,ss in samples.items() for s in ss]
    assert not {norm(x) for x,_ in rows}&seen
    res=[];dur=[]
    for s,k in rows:
        st=time.perf_counter_ns();p=predict(s);dur.append((time.perf_counter_ns()-st)/1e6)
        res.append({'phrase':s,'expected':k,'fast':p,'parser':parse(s).kind})
    accept=[r for r in res if r['fast'] is not None]
    wrong=[r for r in accept if r['expected']!=r['fast']]
    print('Runtime independent:',len(rows),'accepted',len(accept),'wrong',len(wrong),'positive correct',sum(r['fast']==r['expected'] and r['expected']!='other' for r in res),'median ms',statistics.median(dur))
    print('Wrong:',wrong)
    (root/'training'/'runtime_eval.json').write_text(json.dumps({'count':len(rows),'accepted':len(accept),'wrong':len(wrong),'median_ms':statistics.median(dur),'results':res},ensure_ascii=False,indent=2))

if __name__=="__main__":main()
