import Foundation
// Only an explicit user-issued invocation can execute a local taught alias.
private let aliasKey="jarvis.userAliases.v1"
private let aliasCommands:[String:String] = ["который час":"который час","время":"который час","дата":"дата","какое сегодня число":"дата","диагностика":"диагностика","проверь мак":"диагностика","проверь компьютер":"диагностика","давай поработаем":"давай поработаем","рабочий режим":"давай поработаем","режим работы":"давай поработаем","давай отдохнем":"давай отдохнем","режим отдыха":"давай отдохнем","тихий режим":"помолчи","помолчи":"помолчи","сколько осталось на таймере":"сколько осталось на таймере","отмени таймер":"отмени таймер","открой telegram":"открой telegram","открой телеграм":"открой telegram","открой телегу":"открой telegram","открой chatgpt":"открой chatgpt","открой чат джипити":"открой chatgpt","открой safari":"открой браузер","открой сафари":"открой браузер","открой браузер":"открой браузер","открой firefox":"открой firefox","открой chrome":"открой chrome","открой хром":"открой chrome","открой discord":"открой discord","открой дискорд":"открой discord"]
func validAliasName(_ value:String)->String? {
    let n=value.lowercased().replacingOccurrences(of:"ё",with:"е").split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")
    guard (3...40).contains(n.count),(1...4).contains(n.split(separator:" ").count),
          n.unicodeScalars.allSatisfy({CharacterSet.alphanumerics.contains($0)||$0==" "}),
          !["стоп","отмена","да","нет","команда","команды","stop","yes","no"].contains(n) else{return nil}
    return n
}
func canonicalAliasTarget(_ value:String)->String? {
    guard !value.isEmpty,value.count<=120,!value.contains("\n"),!value.contains("\r"),!value.contains("\t"),
          value.unicodeScalars.allSatisfy({CharacterSet.alphanumerics.contains($0)||$0==" "}) else{return nil}
    let n=normalized(value)
    if let target=aliasCommands[n]{return target}
    if case .timer(let seconds)?=timerIntent(n,raw:value){return "таймер на "+String(seconds)+" секунд"}
    return nil
}
func customAliasIntent(_ n:String,raw:String)->Action? {
    if ["мои команды","покажи мои команды","список моих команд"].contains(n){return .aliasList}
    // Check original punctuation before normalized slots can silently remove a slash or sign.
    let learning=n.hasPrefix("запомни команду ") || n.hasPrefix("новая команда ")
    if learning {
        guard raw.range(of:#"[;:/\\{}<>|&=\"«»“”]|[-−–]\s*[0-9]|[0-9][.,][0-9]"#,options:.regularExpression)==nil else{return .aliasInvalid}
        let pattern=#"^(?:запомни команду|новая команда) (.+?) означает (.+)$"#
        if let re=try? NSRegularExpression(pattern:pattern),let m=re.firstMatch(in:n,range:NSRange(n.startIndex...,in:n)),let r1=Range(m.range(at:1),in:n),let r2=Range(m.range(at:2),in:n),let name=validAliasName(String(n[r1])),let command=canonicalAliasTarget(String(n[r2])) {return .aliasSave(name,command)}
        return .aliasInvalid
    }
    for p in ["выполни команду ","забудь команду "] where n.hasPrefix(p) {
        guard let name=validAliasName(String(n.dropFirst(p.count))) else{return .aliasInvalid}
        return p.hasPrefix("выполни") ? .aliasRun(name):.aliasForget(name)
    }
    if ["запомни команду","новая команда","выполни команду","забудь команду"].contains(n){return .aliasInvalid}
    return nil
}
func validatedAliases(_ raw:[String:String])->[String:String]{
    var out:[String:String]=[:]
    for (name,target) in raw.sorted(by:{$0.key<$1.key}).prefix(50){if let n=validAliasName(name),let a=canonicalAliasTarget(target){out[n]=a}}
    return out
}
@MainActor func learnedAliases()->[String:String]{validatedAliases(UserDefaults.standard.dictionary(forKey:aliasKey) as? [String:String] ?? [:])}
@MainActor func saveLearnedAlias(_ name:String,_ target:String)->String {
    guard let n=validAliasName(name),let a=canonicalAliasTarget(target) else{return "Не удалось безопасно сохранить действие."}
    var aliases=learnedAliases()
    if let old=aliases[n],old != a{return "Такая команда уже есть. Сначала скажи «забудь команду "+n+"»."}
    guard aliases.count<50 || aliases[n] != nil else{return "Уже 50 команд. Сначала забудь одну из них."}
    aliases[n]=a;UserDefaults.standard.set(aliases,forKey:aliasKey)
    return "Запомнил: «"+n+"» означает «"+a+"». Для запуска скажи «выполни команду "+n+"». Ничего пока не выполняю."
}
@MainActor func forgetLearnedAlias(_ name:String)->String{
    var aliases=learnedAliases();guard aliases.removeValue(forKey:name) != nil else{return "Такой команды нет."}
    UserDefaults.standard.set(aliases,forKey:aliasKey);return "Забыл команду "+name+"."
}
func testCustomAlias(){
    precondition(parse("Джарвис запомни команду Фокус означает таймер на 5 минут",voice:true) == .aliasSave("фокус","таймер на 300 секунд"))
    precondition(parse("выполни команду Фокус",voice:false) == .aliasRun("фокус"))
    precondition(parse("мои команды",voice:false) == .aliasList)
    precondition(parse("забудь команду Фокус",voice:false) == .aliasForget("фокус"))
    for v in ["закрой Firefox","напиши в Телеграме @example_user привет","открой /bin/bash","открой терминал","открой https://example.com","таймер на -5 минут","посмотри на экран","выполни команду другая","открой Telegram и ChatGPT","найди файл паспорт","таймер на 1.5 минуты"] {
        precondition(parse("запомни команду Тест означает "+v,voice:false) == .aliasInvalid,v)
    }
    precondition(validatedAliases(["bad":"закрой Safari","loop":"выполни команду loop","safe":"таймер на 5 секунд"])==["safe":"таймер на 5 секунд"])
    precondition(DialoguePlan(kind:"action",answer:"",command:"запомни команду тест означает дата").action()==nil)
    print("PASS typed local aliases, catalog validation and model denial")
}
