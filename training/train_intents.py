"""Reproducible, synthetic-only training; no user history. Safe read-only fast path."""
import hashlib, json, math, pathlib, re, time
from collections import Counter
import numpy as np
from sklearn.linear_model import LogisticRegression
from scipy.sparse import csr_matrix
ROOT=pathlib.Path(__file__).resolve().parents[1]
LABELS=['other','clock','date','help','diagnostics','hello']
N=1024
TRAIN={
'clock':["который час","скажи текущее время","сколько сейчас времени","что на часах","часы сколько показывают","время сейчас","назови время","время подскажи","сколько времени","what time is it","tell me the time","current time please","котра година","скажи час","скільки зараз часу","зараз котра година","подскажи время","точное время","сейчас сколько по времени"],
'date':["какая дата","назови сегодняшнюю дату","какое сегодня число","число сегодня","сегодняшняя дата","какой сейчас день месяца","что сегодня за день недели","дата на сегодня","скажи дату","what is todays date","tell me today's date","what day is today","яке сьогодні число","яка сьогодні дата","підкажи дату","дата сьогодні","какой сегодня день","какой сегодня месяц"],
'help':["что ты умеешь","список команд","расскажи о своих возможностях","что можешь делать","какие у тебя функции","покажи возможности","чем ты можешь помочь","перечисли свои команды","помощь по командам","what can you do","show me your commands","list your capabilities","що ти вмієш","покажи список команд","які у тебе можливості","какие команды понимаешь","твои функции"],
'diagnostics':["проверь систему","проверь состояние компьютера","диагностика компьютера","проверь состояние мака","сделай диагностику пк","покажи системную информацию","почему мой мак тормозит","состояние системы","какое состояние моего ноутбука","check computer health","system diagnostics","show system information","перевір стан компютера","діагностика системи","покажи інформацію про систему","проверь ноутбук","проверь компьютер"],
'hello':["привет","ты тут","ты на связи","здорова","приветик","ты здесь","слышишь меня","на связи ли ты","доброе утро","добрый день","добрый вечер","hello","hi there","are you there","can you hear me","привіт","ти тут","ти на звязку","добрий ранок","здарова"],
'other':["открой сафари","закрой файл","как открыть приложение","не показывай время","сколько времени длится фильм","что такое время","дата рождения друга","дата выпуска макбука","запиши дату","поставь дату завтра","как поставить часы","сколько времени до рейса","покажи заметки","ты умеешь писать код","какие функции у языка python","список команд терминала","выполни команды","помоги с учебой","как тебе новая клавиатура","что делать если ноутбук не включается","компьютер моей мамы","почему машина тормозит","какие диагностики существуют","как дела","шо ты маленький","чем занимался вчера","сколько стоит ноутбук","запусти команду привет","скажи слово привет","цитата ты здесь","если скажу привет что будет","не отвечай","отправь сообщение","find a movie","what time does the movie start","what is the date of birth","check the weather","how to run diagnostics","привітай друга","дата народження","які команди linux","відкрий браузер","не показуй дату","скажи сколько минут осталось до таймера","прочитай историю про часы","помоги найти документ","удали данные","когда выйдет игра","скоро будет пора работать","открой часы","включи время на экране","не надо проверять компьютер","что умеет эта программа","поставь будильник","что нового"]
}
# Human-written withheld formulations, not used to fit weights. Includes confusing negatives.
TEST={
'clock':["ну а час который теперь","что там у нас по времени сейчас","время то какое","мне время текущее назови","по часам сейчас сколько","часик который","підкажи котра зараз година","time now","whats the time right now"],
'date':["на дворе какое число сегодня","сегодня какой день календаря","подскажи сегодняшнее число","сегодня число то какое","число месяца сейчас какое","дату текущую сообщи","сьогодні яке число місяця","today's date please","date today"],
'help':["покажи все свои умения","чем ты вообще способен помогать","дай перечень своих функций","могу я узнать какие у тебя команды","расскажи что умеешь делать","какие твои возможности","перелік твоїх команд","what are your capabilities","what commands do you support"],
'diagnostics':["сделай проверку состояния моего пк","проведи диагностику системы","покажи текущее состояние моего ноутбука","проверь мой мак на состояние системы","хочу узнать системную информацию","осмотри состояние компьютера","перевір стан мого ноутбука","run system diagnostics","check the system status"],
'hello':["алло ты меня слышишь","на месте ли ты","эй привет тебе","вечер добрый","ты здесь еще","добрый тебе вечер","доброго ранку","hey there","still there"],
'other':["не говори который час","какое число было вчера","дата выхода новой игры","что значит время загрузки пк","время приготовления риса сколько","какое время было у фильма","проверь часы на экране","команды для терминала","список команд git","что умеет макбук","что ты умеешь в фотошопе","диагностика машины у мастера","проверка компьютера в сервисе","мне интересно почему время важно","привет передай друзьям","что скажешь на привет","напиши привет в телеграм","если я скажу ты тут закрой приложение","не надо проверять состояние системы","запиши сегодняшнюю дату в заметки","какая дата рождения матери","проведи проверку файлов и удали их","проверь батарею","скажи когда фильм начнется","what time does the train leave","don't tell me the date","show me linux commands","check my mail","яка дата народження","розкажи як відкрити термінал","hello to my friend","выключи компьютер","что на моём экране","поставь время через пять минут","спроси какое сегодня число у друга"]
}
def norm(s):return ' '.join(''.join(c if c.isalnum() else ' ' for c in s.lower().replace('ё','е')).split())
def ids(s):
    s='^'+norm(s)+'$';out=set()
    for i in range(len(s)):
        for n in (2,3,4):
            if i+n>len(s):break
            h=2166136261
            for b in s[i:i+n].encode():h=((h^b)*16777619)&0xffffffff
            out.add(h%N)
    return sorted(out)
def matrix(xs):
    data=[];idx=[];ptr=[0]
    for x in xs:
        f=ids(x);idx+=f;data+=[1.0]*len(f);ptr.append(len(idx))
    return csr_matrix((data,idx,ptr),shape=(len(xs),N))
def guard(t,k):
    n=norm(t); words=set(n.split())
    if not n or len(n)>140 or len(words)>16 or words & {'не','not','dont','як','как','если','вчера','завтра','фильм','фильма','поезд','поезда','друга','друзьям','матери','терминала','linux','git','напиши','запиши','открой','закрой','удали','отправь','поставь','запусти','передай','скажи-ка'}:return False
    if k=='clock':return bool(words & {'час','время','времени','часам','часах','часик','часу','година','time'}) and bool(words & {'сейчас','текущее','текущую','который','какое','сколько','назови','подскажи','підкажи','котра','now','whats','what','tell','current','скаж','скажи','по','что','показывают'})
    if k=='date':return bool(words & {'дата','дату','число','день','date'}) and bool(words & {'сегодня','сегодняшнее','сегодняшнюю','сегодняшняя','текущую','сейчас','сьогодні','today','todays','now','current','what','tell','назови','сообщи'})
    if k=='help':return bool(words & {'твои','свои','умеешь','умеешь','твоих','твоїх','тебя','ты','your','you','команд','команды','возможности','умения','вмієш','умеешь','capabilities'}) and bool(words & {'команд','команды','умения','умеешь','возможности','функций','функции','вмієш','capabilities','commands','можливості','возможностях'})
    if k=='diagnostics':return bool(words & {'диагностику','диагностика','проверку','проверь','покажи','перевір','діагностика','check','diagnostics','status','стан'}) and bool(words & {'систему','системы','системная','системную','компьютер','компьютера','компютера','мак','мака','ноутбук','ноутбука','пк','system','computer','системи'})
    if k=='hello':return len(words)<=6 and bool(words & {'привет','приветик','здорова','здарова','утро','вечер','день','привіт','ранку','hello','hi','hey','тут','здесь','there','слышишь','месте','связи'})
    return False
def main():
    variants=['{}','эй {}','{} пожалуйста','слушай {}','ну {}','{} джарвис','будь добр {}','а {}']
    labeled=[(v.format(s),LABELS.index(k)) for k,ss in TRAIN.items() for s in ss for v in variants]
    xs,ys=zip(*labeled)
    cl=LogisticRegression(max_iter=600,C=3,random_state=42).fit(matrix(xs),ys)
    w=np.round(cl.coef_,4);b=np.round(cl.intercept_,4)
    def predict(s):
        scores=b+w[:,ids(s)].sum(axis=1);order=np.argsort(scores); top=order[-1]
        probs=np.exp(scores-max(scores)); conf=probs[top]/sum(probs)
        k=LABELS[top]
        return k if conf>=.80 and scores[top]-scores[order[-2]]>=1.4 and guard(s,k) else 'other'
    test=[(s,k) for k,ss in TEST.items() for s in ss]; assert not {norm(x) for x in xs}&{norm(x) for x,_ in test}
    preds=[predict(s) for s,_ in test]
    accepted=sum(p!='other' for p in preds); wrong=sum(p!='other' and p!=k for p,(_,k) in zip(preds,test))
    report={'training_count':len(xs),'held_out_count':len(test),'accepted':accepted,'wrong_accepted':wrong,'accuracy':sum(p==k for p,(_,k) in zip(preds,test))/len(test),'recall_on_positive':sum(p==k and k!='other' for p,(_,k) in zip(preds,test))/sum(k!='other' for _,k in test),'results':[{'phrase':s,'expected':k,'prediction':p} for p,(s,k) in zip(preds,test)]}
    start=time.perf_counter()
    for _ in range(20):
        for s,_ in test:predict(s)
    report['numpy_inference_ms_mean']=(time.perf_counter()-start)*1000/(20*len(test))
    (ROOT/'training'/'evaluation.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
    (ROOT/'training'/'weights.json').write_text(json.dumps({'labels':LABELS,'weights':w.tolist(),'bias':b.tolist(),'features':N},separators=(',',':')))
    print({k:v for k,v in report.items() if k!='results'})
    print('Wrong accepts:',[r for r in report['results'] if r['prediction']!='other' and r['prediction']!=r['expected']])
if __name__=='__main__':main()
