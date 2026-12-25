import Foundation
// Bounded multilingual timer grammar; raw punctuation is checked before normalization.
private let timerNumbers:[String:Int] = ["одну":1,"один":1,"одна":1,"две":2,"два":2,"три":3,"четыре":4,"пять":5,"шесть":6,"семь":7,"восемь":8,"девять":9,"десять":10,"пятнадцать":15,"двадцать":20,"тридцать":30,"сорок":40,"шестьдесят":60,"дві":2,"чотири":4,"п'ять":5,"шість":6,"сім":7,"вісім":8,"дев'ять":9,"п'ятнадцять":15,"двадцять":20,"тридцять":30,"one":1,"two":2,"three":3,"four":4,"five":5,"six":6,"seven":7,"eight":8,"nine":9,"ten":10,"fifteen":15,"twenty":20,"thirty":30]
private let timerUnits:[String:Int] = ["секунда":1,"секунду":1,"секунды":1,"секунд":1,"секунди":1,"сек":1,"second":1,"seconds":1,"sec":1,"secs":1,"минута":60,"минуту":60,"минуты":60,"минут":60,"мин":60,"хвилина":60,"хвилину":60,"хвилини":60,"хвилин":60,"хв":60,"minute":60,"minutes":60,"min":60,"mins":60,"час":3600,"часа":3600,"часов":3600,"година":3600,"годину":3600,"години":3600,"годин":3600,"hour":3600,"hours":3600]
private let timerHalves:[String:Int] = ["полминуты":30,"полчаса":1800,"пол минуты":30,"пол часа":1800,"пів хвилини":30,"півхвилини":30,"пів години":1800,"півгодини":1800,"half a minute":30,"half an hour":1800]
private let timerCancel = Set(["cancel the timer","cancel timer","stop timer","выключи таймер","зупини таймер","останови таймер","отмени таймер","сбрось таймер","скасуй таймер","таймер отмена"])
private let timerStatus = Set(["how much time is left on the timer","time left on timer","timer status","сколько времени осталось на таймере","сколько до конца таймера","сколько осталось времени на таймере","сколько осталось на таймере","скільки залишилося на таймері","скільки часу на таймері","таймер сколько осталось"])
private let timerPrefix = #"^(?:(?:поставь|поставить|заведи|запусти|включи|установи|постав|запусти|увімкни)\s+(?:мне\s+)?таймер(?:\s+на)?|таймер(?:\s+на)?|засеки(?:\s+мне)?|засечь|відлічи|відрахуй|засічи|set\s+(?:a\s+|the\s+)?timer(?:\s+for)?|start\s+(?:a\s+|the\s+)?timer(?:\s+for)?|timer(?:\s+for)?)\s+"#
func timerIntent(_ body:String,raw:String)->Action? {
    var n=body
    for (a,b) in [("п ять","п'ять"),("дев ять","дев'ять"),("п ятнадцять","п'ятнадцять")]{n=n.replacingOccurrences(of:a,with:b)}
    if timerCancel.contains(n){return .cancelTimer}
    if timerStatus.contains(n){return .timerStatus}
    var duration:String
    if let r=n.range(of:timerPrefix,options:.regularExpression){duration=String(n[r.upperBound...])}
    else if let re=try? NSRegularExpression(pattern:#"^(?:поставь|постав|установи) (.+) таймер$"#),let match=re.firstMatch(in:n,range:NSRange(n.startIndex...,in:n)),let r=Range(match.range(at:1),in:n){duration=String(n[r])}
    else{return nil}
    guard raw.range(of:#"(?:[-−–]\s*[0-9]|[0-9]\s*[.,]\s*[0-9])"#,options:.regularExpression)==nil,raw.rangeOfCharacter(from:CharacterSet(charactersIn:"“”«»\"\n\r"))==nil else{return .unknown}
    if let seconds=timerHalves[duration]{return .timer(seconds)}
    let words=duration.split(separator:" ").map(String.init)
    guard words.count==2,let unit=timerUnits[words[1]] else{return .unknown}
    let number=Int(words[0]) ?? timerNumbers[words[0]] ?? 0
    guard number>=1,number<=86400/unit else{return .unknown}
    return .timer(number*unit)
}
func testTimerIntent(){
    for (phrase,seconds) in [("поставь таймер на 5 минут",300),("поставь 2 минуты таймер",120),("засеки десять секунд",10),("таймер на полчаса",1800),("таймер на полминуты",30),("постав таймер на п’ять хвилин",300),("set a timer for five minutes",300),("start timer for 1 hour",3600),("таймер на 86400 секунд",86400)]{
        precondition(parse("Джарвис "+phrase,voice:true) == .timer(seconds),phrase)
    }
    for phrase in ["таймер на -5 секунд","таймер на 1.5 минуты","таймер на 0 минут","таймер на 25 часов","таймер на 5 минут и открой Safari","таймер на 1 минуту потом закрой браузер"]{precondition(parse("Джарвис "+phrase,voice:true) == .unknown,phrase)}
    precondition(parse("сколько осталось на таймере",voice:false) == .timerStatus)
    precondition(parse("скасуй таймер",voice:false) == .cancelTimer)
    print("PASS multilingual timer grammar and bounded durations")
}
