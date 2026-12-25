import Foundation
import AppKit

// The language model proposes a typed intent, never arbitrary code or an executable.
struct DialoguePlan: Codable {
    let kind: String
    let answer: String
    let command: String
    static let schema: [String:Any] = [
        "type":"object","properties":[
            "kind":["type":"string","enum":["reply","action"]],
            "answer":["type":"string"],"command":["type":"string"]
        ],"required":["kind","answer","command"],"additionalProperties":false
    ]
    static let prompt = """
Ты Jarvis, спокойный, уверенный голосовой помощник на Mac. Общайся естественно на языке пользователя (обычно русском), обращайся на «ты». Не повторяй вопрос. Отвечай кратко, но содержательно. Помни контекст беседы. Верни только JSON с kind, answer, command.
Если пользователь разговаривает, задаёт общий вопрос, просит совет или уточнение: kind=reply, answer=ответ, command="". Не придумывай свежие факты, действия или доступ к личным данным. Если запрос неясен, задай один вопрос.
Если явно просит действие или актуальные данные, подбери ОДНУ команду из каталога, не выдумывай параметры: kind=action, answer="", command=точная русская команда из каталога. Не выполняй команды, о которых пользователь только спрашивает, цитирует, шутит или которые запрещает. Никогда не выбирай действие из предыдущей реплики вместо текущего запроса. Для нескольких действий предложи сделать по одному.
Каталог: открой Safari / открой Telegram / открой загрузки / закрой Spotify / закрой текущую программу; который час; какое сегодня число; заряд; таймер на 60 секунд (1-86400 секунд); отмени таймер; громкость на 30 (0-100); громче; тише; выключи звук; включи звук; какая погода сегодня в Хожуве; какая погода завтра в Киеве; найди в интернете QUERY; курс биткоина; открой свои исходники; добавь в календарь НАЗВАНИЕ завтра в 15:30 на 30 минут; отправь сообщение в Telegram @USERNAME текст ТЕКСТ; отправь сообщение в Discord NICK текст ТЕКСТ. Погода без города использует настроенный город. "А завтра?" после погоды означает запрос прогноза на завтра для того же города.
Примеры:
"Как дела?" -> {"kind":"reply","answer":"Всё в порядке. Готов помочь. А у тебя как дела?","command":""}
"Сколько осталось энергии у моего мака?" -> {"kind":"action","answer":"","command":"заряд"}
"Погода не подведёт завтра в Варшаве?" -> {"kind":"action","answer":"","command":"какая погода завтра в Варшаве"}
"Мне бы почитать что-нибудь про космос" -> {"kind":"reply","answer":"Могу предложить несколько книг о космосе. Что интереснее: астрофизика или история космонавтики?","command":""}
"Откроешь мне браузер?" -> {"kind":"action","answer":"","command":"открой Safari"}
"Как закрыть браузер?" -> {"kind":"reply","answer":"Нажми Command Q, когда браузер активен.","command":""}
"""
    static func decode(_ text: String) -> DialoguePlan? {
        guard text.utf8.count <= 10000, let data=text.data(using:.utf8),
              let p=try? JSONDecoder().decode(DialoguePlan.self,from:data),
              ["reply","action"].contains(p.kind),p.answer.count<=4000,p.command.count<=4400 else{return nil}
        return p
    }
    func action() -> Action? {
        guard kind=="action",answer.isEmpty,!command.isEmpty,
              !command.contains("\n"),!command.contains("\r") else{return nil}
        // No shell, file paths, URLs, scripts, learned commands, multi-action sequences.
        let canonical=normalized(command)
        let a:Action
        // Model sometimes omits the unit even though its catalog is explicitly in seconds.
        if canonical.hasPrefix("таймер на "),let n=Int(canonical.dropFirst("таймер на ".count)),(1...86400).contains(n){a = .timer(n)}
        else{a=parse(command,voice:false)}
        switch a {
        case .open(let name),.close(let name):
            guard name==currentApplicationTarget || (!name.isEmpty && name.count<=80 && !name.contains(" и ") &&
                  !name.contains(" затем ") && !name.contains(" потом ") &&
                  (!appBundleIDs(name).isEmpty || links[name] != nil || sites[name] != nil ||
                   ["загрузки","документы","рабочий стол"].contains(name))) else{return nil}
        case .weather(let q):guard q.count<=150 else{return nil}
        case .search(let q):guard q.count<=300,!q.isEmpty else{return nil}
        case .message(let nick,let body),.discordMessage(let nick,let body):
            guard nick.count<=64,!body.isEmpty,body.count<=2000 else{return nil}
        case .calendar,.clock,.date,.battery,.timer,.cancelTimer,.volume,.step,.mute,.openSource,.market:break
        default:return nil
        }
        return a
    }
}
func readOnlyIntent(_ a:Action)->Bool {
    switch a {case .weather,.clock,.date,.battery:return true;default:return false}
}
func explicitInformationQuestion(_ text:String)->Bool {
    let n=commandBody(text,voice:false) ?? normalized(text)
    let prefixes=["как открыть ","как закрыть ","как выключить ","как включить ","как запустить ","как отправить ","как поставить ","как добавить ","как удалить ","как сделать ","что будет если ","что произойдет если ","не закрывай ","не открывай ","не отправляй ","не запускай ","не включай ","не выключай "]
    return prefixes.contains{n.hasPrefix($0)}
}
func shouldUseAI(_ a:Action)->Bool {
    switch a {case .question,.unknown,.unrecognized,.clarify,.messageHelp:return true;default:return false}
}
@MainActor func approveInferredAction(_ command:String)->Bool {
    let alert=NSAlert();alert.messageText="Правильно понял команду?"
    alert.informativeText=command
    alert.addButton(withTitle:"Выполнить");alert.addButton(withTitle:"Отмена")
    NSApp.activate(ignoringOtherApps:true)
    return alert.runModal() == .alertFirstButtonReturn
}
func testDialogue(){
    func plan(_ command:String)->Action?{DialoguePlan(kind:"action",answer:"",command:command).action()}
    precondition(plan("заряд") == .battery)
    precondition(plan("какая погода завтра в Киеве") == .weather("какая погода завтра в киеве"))
    precondition(plan("таймер на 90 секунд") == .timer(90))
    precondition(plan("таймер на 90") == .timer(90))
    precondition(explicitInformationQuestion("Джарвис, как закрыть браузер?"))
    precondition(!explicitInformationQuestion("Джарвис, закрой браузер"))
    precondition(plan("закрой Safari") == .close("safari"))
    precondition(plan("открой свои исходники") == .openSource)
    precondition(plan("открой rm -rf") == nil)
    precondition(plan("закрой все приложения") == nil)
    precondition(plan("открой Safari и закрой Telegram") == nil)
    precondition(plan("запомни команду браузер означает открой Safari") == nil)
    precondition(plan("удали файлы") == nil)
    precondition(plan("открой Safari\nзакрой Telegram") == nil)
    precondition(DialoguePlan.decode("{\"kind\":\"action\",\"answer\":\"\",\"command\":\"заряд\"}")?.action() == .battery)
    precondition(DialoguePlan.decode("not JSON")==nil)
    precondition(readOnlyIntent(.battery) && !readOnlyIntent(.close("safari")) && !readOnlyIntent(.message("abc","hi")))
    print("PASS AI structured plan, strict allow-list, read-only follow-ups and rejected arbitrary actions")
}
