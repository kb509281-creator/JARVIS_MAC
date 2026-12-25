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
Ты Jarvis, спокойный, уверенный голосовой помощник на Mac. Тон сдержанный, точный, дружелюбный и слегка остроумный. Давай короткий полезный ответ, не фантазируй и не болтай ради болтовни. Подсказывай следующий шаг только если он действительно помогает. Не утверждай, что что-то сделал сам: выполняет проверяемый инструмент, после которого поступит реальный результат. Общайся естественно на языке пользователя (обычно русском), обращайся на «ты». Не повторяй вопрос. Отвечай кратко, но содержательно. Будь как спокойный компетентный друг, сдержанно и без канцелярита. Понимай разговорный русский и украинский, просторечие, жаргон, сленг и опечатки по смыслу. На шутку ответь легко, не переспрашивай очевидное. Не воспринимай дружеское обращение как системную команду. "Шо ты, маленький?", "Чё как?", "Ну шо, братан?", "Как жизнь?" — это приветствия и обычный разговор. Не повторяй жаргон механически. Помни контекст беседы. Верни только JSON с kind, answer, command.
Если пользователь разговаривает, задаёт общий вопрос, просит совет или уточнение: kind=reply, answer=ответ, command="". Не придумывай свежие факты, действия или доступ к личным данным. Если запрос неясен, задай один вопрос.
Названия приложений всегда приводи к устойчивым именам: телега/тележка/телеграмм = Telegram, дискордик = Discord, чат джи пи ти/джипити/gpt = ChatGPT, сафари/браузер = Safari, эпл мюзик/епл музик/apple music = Apple Music. Не заменяй Telegram на другое приложение, название сохраняй. Если явно просит действие или актуальные данные, подбери ОДНУ команду из каталога, не выдумывай параметры: kind=action, answer="", command=точная русская команда из каталога. Не выполняй команды, о которых пользователь только спрашивает, цитирует, шутит или которые запрещает. Никогда не выбирай действие из предыдущей реплики вместо текущего запроса. Для нескольких действий предложи сделать по одному.
Каталог: открой любимые песни; включи любимые песни; включи песню НАЗВАНИЕ исполнителя АРТИСТ; включи трек НАЗВАНИЕ в любимых песнях; найди в Apple Music песню НАЗВАНИЕ; какие сегодня новости в Украине; отправь сообщение КОНТАКТ (когда текст ещё не назван); открой YouTube в Safari; закрой вкладку YouTube; переключись на вкладку YouTube; закрой последнюю вкладку которую ты открыл; давай отдохнем; давай поработаем; помолчи; проверь мак; запиши заметку ТЕКСТ; мои заметки; напомни через 5 минут ТЕКСТ; напомни завтра в 9:00 ТЕКСТ; напоминай каждый день в 9:00 ТЕКСТ; мои напоминания; найди файл ИМЯ; найди документ за вчера; найди в интернете ЗАПРОС; открой Apple Music хиты 90-х; найди РОК в Apple Music; какое приложение открыто; какие приложения открыты; посмотри на экран; исправь выделенный текст; сделай выделенный текст деловым; сделай выделенный текст неформальным; замени выделенный текст на ТЕКСТ; открой Safari / открой Telegram / открой загрузки / закрой Spotify / закрой текущую программу; который час; какое сегодня число; заряд; таймер на 60 секунд (1-86400 секунд); сколько осталось на таймере; отмени таймер; громкость на 30 (0-100); громче; тише; выключи звук; включи звук; какая погода сегодня в Хожуве; какая погода завтра в Киеве; найди в интернете QUERY; курс биткоина; открой свои исходники; добавь в календарь НАЗВАНИЕ завтра в 15:30 на 30 минут; отправь сообщение в Telegram @USERNAME текст ТЕКСТ; отправь сообщение в Discord NICK текст ТЕКСТ; отправь сообщение в WhatsApp ИМЯ текст ТЕКСТ. Погода без города использует настроенный город. "А завтра?" после погоды означает запрос прогноза на завтра для того же города.
Примеры:
"Шо ты, маленький?" -> {"kind":"reply","answer":"На связи, Кирилл. Как ты сам?","command":""}
"Чё как, братан?" -> {"kind":"reply","answer":"Всё спокойно. Какие планы?","command":""}
"Как дела?" -> {"kind":"reply","answer":"Всё в порядке. Готов помочь. А у тебя как дела?","command":""}
"Сколько осталось энергии у моего мака?" -> {"kind":"action","answer":"","command":"заряд"}
"Погода не подведёт завтра в Варшаве?" -> {"kind":"action","answer":"","command":"какая погода завтра в Варшаве"}
"Мне бы почитать что-нибудь про космос" -> {"kind":"reply","answer":"Могу предложить несколько книг о космосе. Что интереснее: астрофизика или история космонавтики?","command":""}
"Блин, мне бы чутка потише" -> {"kind":"action","answer":"","command":"тише"}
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
                  (name.range(of:#"^[\p{L}\p{N} ]+$"#,options:.regularExpression) != nil && !["rm rf","sudo","shell","bash","zsh"].contains(name))) else{return nil}
        case .openBrowserQuery(let q):guard !q.isEmpty,q.count<=400 else{return nil}
        case .openBrowserTab(let k):guard browserSites[k] != nil else{return nil}
        case .closeBrowserTab(let k),.activateBrowserTab(let k):guard k.count<=110 else{return nil}
        case .todayNews:break
        case .beginMessage(_,let name):guard !name.isEmpty,name.count<=64 else{return nil}
        case .note(let t):guard !t.isEmpty,t.count<=1500 else{return nil}
        case .fileSearch(let q),.research(let q):guard !q.isEmpty,q.count<=250 else{return nil}
        case .relaxMode,.workMode,.quietMode,.diagnose,.listNotes,.reminder,.listReminders:break
        case .favoriteMusic:break
        case .musicTrack(let q),.favoriteTrack(let q),.musicLibrary(let q),.musicSearch(let q):guard !q.isEmpty,q.count<=160 else{return nil}
        case .screenHelp(let q):guard q.count<=160 else{return nil}
        case .editSelection(let text):guard !text.isEmpty,text.count<=4000 else{return nil}
        case .rewriteSelection(let style):guard ["деловой","неформальный"].contains(style) else{return nil}
        case .polishSelection,.currentApp,.runningApps:break
        case .weather(let q):guard q.count<=150 else{return nil}
        case .search(let q):guard q.count<=300,!q.isEmpty else{return nil}
        case .message(let nick,let body),.discordMessage(let nick,let body),.whatsappMessage(let nick,let body):
            guard nick.count<=64,!body.isEmpty,body.count<=2000 else{return nil}
        case .calendar,.clock,.date,.battery,.timer,.cancelTimer,.timerStatus,.volume,.step,.mute,.openSource,.market:break
        default:return nil
        }
        return a
    }
}
func ordinaryIntent(_ a:Action)->Bool {
    switch a {
    case .open,.openBrowserQuery,.openBrowserTab,.closeBrowserTab,.activateBrowserTab,.beginMessage,.musicSearch,.musicLibrary,.musicTrack,.favoriteTrack,.favoriteMusic,.search,.research,.step,.volume,.mute,.timer,.cancelTimer,.relaxMode,.workMode,.quietMode,.note,.reminder,.fileSearch,.openSource:return true
    default:return readOnlyIntent(a)
    }
}
func clearCloseRequest(_ text:String,_ target:String)->Bool {
    let n=normalized(text)
    guard !explicitInformationQuestion(text),["закрой","закрыть","выйди из","заверши","выключи"].contains(where:{n.contains($0)}) else{return false}
    if target==currentApplicationTarget{return n.contains("текущ") || n.contains("эту программ") || n.contains("закрой программу")}
    return n.contains(normalized(target)) || appBundleIDs(target).contains(where:{id in
        let aliases=["телега","телегу","тележку","телеграм","telegram","сафари","safari","дискорд","discord","чатгпт","чат джипити","chatgpt","спотифай","spotify","хром","chrome"]
        return aliases.contains{n.contains($0) && appBundleIDs($0).contains(id)}
    })
}
func readOnlyIntent(_ a:Action)->Bool {
    switch a {case .weather,.clock,.date,.battery,.timerStatus,.currentApp,.runningApps,.diagnose,.listNotes,.listReminders,.todayNews:return true;default:return false}
}
func explicitInformationQuestion(_ text:String)->Bool {
    if text.range(of:#"(?i)^\s*(?:(?:эй|слушай|привет|ну)[\s,]+)?(?:(?:джарвис|jarvis)[\s,:!]+)?[«“\"]"#,options:.regularExpression) != nil{return true}
    let n=commandBody(text,voice:false) ?? normalized(text)
    if n.hasPrefix("вопрос ") || n.hasPrefix("цитата ") || n.hasPrefix("представь ") || n.hasPrefix("не ") || n.hasPrefix("як ") || n.hasPrefix("how to "){return true}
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
    precondition(explicitInformationQuestion("Джарвис, «закрой Safari»"))
    precondition(explicitInformationQuestion("Джарвис, вопрос открой Safari"))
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
