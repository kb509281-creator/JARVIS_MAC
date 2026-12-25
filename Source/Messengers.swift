import Foundation
import AppKit

enum MessengerKind:String,CaseIterable,Equatable {case telegram,discord,whatsapp}
func recipientVariants(_ name:String)->Set<String>{
    let n=normalized(name)
    var values:Set<String>=[n]
    if n.count>=3 && n.allSatisfy({$0.isLetter || $0 == " "}) {
        for suffix in ["у","ю","е","а","я","ом","ем"]{values.insert(n+suffix)}
        if n.hasSuffix("а") || n.hasSuffix("я"){
            let base=String(n.dropLast());for suffix in ["е","у","ю","ы","и"]{values.insert(base+suffix)}
        }
        if n.hasSuffix("ь"){values.insert(String(n.dropLast())+"ю")}
    }
    return values
}
func resolveMessengerContact(_ name:String,contacts:[String:String])->String?{
    let alias=messengerAlias(name)
    if let exact=contacts[alias]{return exact}
    let n=normalized(alias)
    let matches=Set(contacts.filter{recipientVariants($0.key).contains(n)}.map(\.value))
    if matches.count==1{return matches.first}
    return nil
}
func stripMessengerLabels(_ text:String)->String{
    var t=text.trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:",:")))
    let labels=["пользователю ","контакту ","человеку ","моему другу ","моей подруге ","другу ","подруге ","нику ","с ником ","ник ","сообщение ","пожалуйста ","мне "]
    while let p=labels.first(where:{t.lowercased().hasPrefix($0)}){t=String(t.dropFirst(p.count))}
    return t
}
func cleanDraftBody(_ raw:String)->String{
    var t=raw.trimmingCharacters(in:.whitespacesAndNewlines)
    for p in ["сообщение","текст","скажи","напиши"]{
        if t.lowercased().hasPrefix(p+" ") || t.lowercased().hasPrefix(p+":") || t.lowercased().hasPrefix(p+","){
            t=String(t.dropFirst(p.count)).trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:":,")))
            break
        }
    }
    return t
}
func cleanDraftNick(_ raw:String)->String{
    raw.trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:"@:,")))
}
func splitMessengerRecipient(_ remainder:String,contacts:[String:String])->(String,String)? {
    let text=stripMessengerLabels(remainder)
    guard !text.isEmpty else{return nil}
    // An explicit delimiter is strongest evidence for multiword saved contact names.
    for delimiter in [" текст "," сообщение "," скажи "," напиши ",":",","] {
        if let range=text.range(of:delimiter,options:.caseInsensitive){
            let nick=stripMessengerLabels(String(text[..<range.lowerBound]))
            let body=cleanDraftBody(String(text[range.upperBound...]))
            if !nick.isEmpty,!body.isEmpty,(nick.hasPrefix("@") || resolveMessengerContact(nick,contacts:contacts) != nil || !nick.contains(" ")){return (cleanDraftNick(nick),body)}
        }
    }
    // Longest saved alias (including case endings) wins, never fuzzy matching
    // across different recipients. The remaining message is preserved verbatim.
    let words=text.split(separator:" ",omittingEmptySubsequences:true)
    if words.count>=2 {
        for count in stride(from:min(5,words.count-1),through:1,by:-1) {
            let prefix=words.prefix(count).joined(separator:" ").trimmingCharacters(in:CharacterSet(charactersIn:",:"))
            if resolveMessengerContact(prefix,contacts:contacts) != nil || (count==1 && validTelegramNick(messengerAlias(prefix))) {
                let idx=words[count].startIndex
                let body=cleanDraftBody(String(text[idx...]))
                return (cleanDraftNick(prefix),body)
            }
        }
        let nick=String(words[0]).trimmingCharacters(in:CharacterSet(charactersIn:",:"))
        let idx=words[1].startIndex,body=cleanDraftBody(String(text[idx...]))
        if !body.isEmpty{return (cleanDraftNick(nick),body)}
    }
    return nil
}
func validWhatsAppPhone(_ raw:String)->String?{
 let phone=raw.filter{ $0.isASCII && $0.isNumber };guard (8...15).contains(phone.count),phone.first != "0",raw.allSatisfy({$0.isNumber || "+ -()".contains($0)}) else{return nil};return phone
}
func beginMessengerIntent(_ raw:String,_ body:String,knownTelegram:[String:String]?=nil,knownDiscord:[String:String]?=nil,knownWhatsApp:[String:String]?=nil)->Action?{
    guard !body.hasPrefix("не "),!explicitInformationQuestion(body) else{return nil}
    let pattern = #"(?i)(?:напиши|отправь|пошли|скинь|отошли)\s+(?:мне\s+)?(?:сообщение\s+)?(.+)$"#
    guard let r=try? NSRegularExpression(pattern:pattern),let m=r.firstMatch(in:raw,range:NSRange(raw.startIndex...,in:raw)),let range=Range(m.range(at:1),in:raw) else{return nil}
    var name=String(raw[range]).trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:"?,.!")))
    let n=normalized(name)
    let telegram=["в телеграме","в телеграмме","в телеграм","в телеге","в telegram"],discord=["в дискорде","в дискорд","в discord"],whatsapp=["в ватсапе","в ватсап","в вотсап","в whatsapp","в вацап"]
    var specified:MessengerKind?
    for suffix in telegram+discord+whatsapp {
        if n.hasSuffix(" "+suffix) {name=String(name.dropLast(suffix.count+1));specified=telegram.contains(suffix) ? .telegram:discord.contains(suffix) ? .discord:.whatsapp;break}
        if n.hasPrefix(suffix+" "){name=String(name.dropFirst(suffix.count+1));specified=telegram.contains(suffix) ? .telegram:discord.contains(suffix) ? .discord:.whatsapp;break}
    }
    name=cleanDraftNick(stripMessengerLabels(name))
    guard !name.isEmpty,name.count<=64 else{return nil}
    let tg=knownTelegram ?? messengerContacts(.telegram),dc=knownDiscord ?? messengerContacts(.discord)
    let wa=knownWhatsApp ?? messengerContacts(.whatsapp)
    let a=resolveMessengerContact(name,contacts:tg),b=resolveMessengerContact(name,contacts:dc),c=resolveMessengerContact(name,contacts:wa)
    if specified == .telegram && (a != nil || validTelegramNick(name)){return .beginMessage(.telegram,name)}
    if specified == .discord && b != nil{return .beginMessage(.discord,name)}
    if specified == .whatsapp && c != nil{return .beginMessage(.whatsapp,name)}
    if specified==nil,a != nil,b==nil,c==nil{return .beginMessage(.telegram,name)}
    if specified==nil,b != nil,a==nil,c==nil{return .beginMessage(.discord,name)}
    if specified==nil,c != nil,a==nil,b==nil{return .beginMessage(.whatsapp,name)}
    if specified==nil,[a,b,c].compactMap({$0}).count>1{return .clarify("В какой мессенджер: Telegram, Discord или WhatsApp?")}
    return nil
}
func messengerIntent(_ raw:String,_ body:String,knownTelegram:[String:String]?=nil,knownDiscord:[String:String]?=nil,knownWhatsApp:[String:String]?=nil)->Action? {
    guard !body.hasPrefix("не "),!explicitInformationQuestion(body) else{return nil}
    let verbs=["напиши","отправь","пошли","передай","пришли","скинь","отошли","скажи","напечатай"]
    guard verbs.contains(where:{body==$0||body.hasPrefix($0+" ")}) else{return nil}
    let service = #"(телеграм(?:м)?(?:е)?|телег[аеу]|тележк[еу]|telegram|дискорд(?:е)?|discord|ватсап(?:е)?|вотсап(?:е)?|вацап(?:е)?|whatsapp)"#
    let verb = #"(?:напиши|отправь|пошли|передай|пришли|скинь|отошли|скажи|напечатай)"#
    let opts = #"(?:\s+(?:мне|пожалуйста|сообщение|текст)){0,4}"#
    let channel = #"\s+(?:в|через|по)\s+"#+service
    let patterns=[verb+opts+channel+#"\s+(.+)"#,verb+opts+#"\s+(.+?)"#+channel+#"[\s,:]+(.+)"#]
    for (i,p) in patterns.enumerated(){
        guard let re=try? NSRegularExpression(pattern:p,options:[.caseInsensitive]),
              let m=re.firstMatch(in:raw,range:NSRange(raw.startIndex...,in:raw)) else{continue}
        func match(_ n:Int)->String?{guard n<m.numberOfRanges,let range=Range(m.range(at:n),in:raw) else{return nil};return String(raw[range])}
        guard let platform=match(i==0 ? 1:2) else{continue}
        let p=normalized(platform)
        let kind:MessengerKind=p.hasPrefix("дискорд") || p=="discord" ? .discord : ["ватсап","вотсап","вацап","whatsapp"].contains(where:{p.hasPrefix($0)}) ? .whatsapp:.telegram
        let contacts=kind == .telegram ? (knownTelegram ?? messengerContacts(.telegram)):kind == .discord ? (knownDiscord ?? messengerContacts(.discord)):(knownWhatsApp ?? messengerContacts(.whatsapp))
        var pair:(String,String)?
        if i==0,let rest=match(2){pair=splitMessengerRecipient(rest,contacts:contacts)}
        if i==1,let nick=match(1),let value=match(3){
            let name=cleanDraftNick(stripMessengerLabels(nick))
            let message=cleanDraftBody(value)
            if !name.isEmpty,!message.isEmpty{pair=(name,message)}
        }
        if let (nick,message)=pair{
            return kind == .telegram ? .message(nick,message):kind == .discord ? .discordMessage(nick,message):.whatsappMessage(nick,message)
        }
    }
    let looksLikeMessage=body.contains("ватсап")||body.contains("вотсап")||body.contains("whatsapp")||body.contains("сообщение")||body.contains("телеграм")||body.contains("телег")||body.contains("telegram")||body.contains("дискорд")||body.contains("discord")
    return looksLikeMessage ? .messageHelp:nil
}
func messengerAlias(_ name:String)->String {
    name.trimmingCharacters(in:CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn:"@"))).lowercased()
}
func validTelegramNick(_ value:String)->Bool{
    value.range(of:#"\A[A-Za-z0-9_]{3,32}\z"#,options:.regularExpression) != nil
}
func discordChannelID(_ input:String)->String? {
    let s=input.trimmingCharacters(in:.whitespacesAndNewlines)
    if s.range(of:#"\A[0-9]{17,20}\z"#,options:.regularExpression) != nil{return s}
    guard let u=URLComponents(string:s),u.scheme=="https",u.host=="discord.com",u.port==nil,u.user==nil,u.password==nil,u.query==nil,u.fragment==nil else{return nil}
    let parts=u.path.split(separator:"/").map(String.init)
    guard parts.count==3,parts[0]=="channels",parts[1]=="@me",parts[2].range(of:#"\A[0-9]{17,20}\z"#,options:.regularExpression) != nil else{return nil}
    return parts[2]
}
func messengerContacts(_ kind:MessengerKind)->[String:String]{
    UserDefaults.standard.dictionary(forKey:"messenger.contacts."+kind.rawValue) as? [String:String] ?? [:]
}
@MainActor func bindMessenger(_ kind:MessengerKind)->String {
    let alert=NSAlert();NSApp.activate(ignoringOtherApps:true)
    alert.messageText=kind == .telegram ? "Запомнить контакт Telegram":kind == .whatsapp ? "Запомнить контакт WhatsApp":"Запомнить личный чат Discord"
    alert.informativeText=kind == .telegram ? "Введи имя для голосовой команды и точный публичный @username." : kind == .whatsapp ? "Введи имя и полный международный номер контакта. Номер используется только для открытия чата по твоей команде." : "В Discord скопируй ссылку на личный чат (discord.com/channels/@me/ID) и укажи имя, которое будешь произносить. Jarvis не читает твои переписки."
    let name=NSTextField();name.placeholderString="Имя или ник"
    let address=NSTextField();address.placeholderString=kind == .telegram ? "@username":kind == .whatsapp ? "+48...":"Ссылка на личный чат или ID"
    let stack=NSStackView(views:[name,address]);stack.orientation = .vertical;stack.spacing=8;stack.frame=NSRect(x:0,y:0,width:400,height:62)
    name.widthAnchor.constraint(equalToConstant:380).isActive=true;address.widthAnchor.constraint(equalToConstant:380).isActive=true
    alert.accessoryView=stack;alert.addButton(withTitle:"Запомнить");alert.addButton(withTitle:"Отмена")
    guard alert.runModal() == .alertFirstButtonReturn else{return "Отменено."}
    let alias=messengerAlias(name.stringValue)
    guard alias.count>=2,alias.count<=64,alias.range(of:#"\A[\p{L}\p{N}_. -]+\z"#,options:.regularExpression) != nil else{return "Укажи короткое имя или ник."}
    let value:String
    if kind == .telegram {
        let n=messengerAlias(address.stringValue);guard validTelegramNick(n) else{return "Неверный username Telegram."};value=n
    }else if kind == .whatsapp {
        guard let phone=validWhatsAppPhone(address.stringValue) else{return "Нужен полный международный номер телефона."};value=phone
    }else{
        guard let id=discordChannelID(address.stringValue) else{return "Нужна точная ссылка на личный чат Discord."};value=id
    }
    var contacts=messengerContacts(kind);guard contacts.count<100 || contacts[alias] != nil else{return "Достигнут лимит контактов."}
    contacts[alias]=value;UserDefaults.standard.set(contacts,forKey:"messenger.contacts."+kind.rawValue)
    return "Контакт запомнил."
}
@MainActor func prepareMessenger(_ kind:MessengerKind,_ nick:String,_ body:String)->String {
    let text=body.trimmingCharacters(in:.whitespacesAndNewlines),alias=messengerAlias(nick)
    guard !alias.isEmpty,!text.isEmpty,text.count <= (kind == .telegram ? 4096:2000) else{return "Укажи точный ник и текст сообщения."}
    if kind == .telegram {
        let target=resolveMessengerContact(alias,contacts:messengerContacts(kind)) ?? alias
        guard validTelegramNick(target) else{return "Назови латинский @username Telegram или добавь контакт в меню «Мессенджеры»."}
        let draft=text.hasPrefix("@") ? " "+text:text
        guard let u=address("tg://resolve",["domain":target,"text":draft]),NSWorkspace.shared.open(u) else{return "Не удалось открыть Telegram."}
        let paste=NSPasteboard.general;paste.clearContents();paste.setString(text,forType:.string)
        return "Запросил черновик для @"+target+". Если клиент не заполнил поле, текст уже скопирован. Проверь чат и отправь."
    }
    if kind == .whatsapp {
        guard let phone=resolveMessengerContact(alias,contacts:messengerContacts(kind)).flatMap(validWhatsAppPhone) else{return "Сначала укажи точный контакт WhatsApp в меню «Мессенджеры»."}
        guard let url=address("https://wa.me/"+phone,["text":text]),NSWorkspace.shared.open(url) else{return "Не удалось открыть WhatsApp."}
        return "Открываю черновик WhatsApp. Проверь чат и отправь."
    }
    guard let id=resolveMessengerContact(alias,contacts:messengerContacts(kind)).flatMap(discordChannelID) ?? discordChannelID(alias) else {
        return "Для Discord сначала добавь точный личный чат в меню «Мессенджеры». Это исключит отправку не тому человеку."
    }
    let a=NSAlert();NSApp.activate(ignoringOtherApps:true);a.messageText="Discord · "+alias
    a.informativeText=text+"\n\nОткрою сохранённый личный чат и скопирую текст. Вставь и отправь после проверки."
    a.addButton(withTitle:"Открыть чат и скопировать");a.addButton(withTitle:"Отмена")
    guard a.runModal() == .alertFirstButtonReturn else{return "Отменено."}
    let paste=NSPasteboard.general;paste.clearContents();paste.setString(text,forType:.string)
    let native=URL(string:"discord://-/channels/@me/"+id)!
    if !NSWorkspace.shared.open(native){_ = NSWorkspace.shared.open(URL(string:"https://discord.com/channels/@me/"+id)!)}
    return "Текст скопирован. Проверь личный чат Discord, вставь и отправь."
}
func testMessengers(){
    precondition(messengerIntent("Джарвис, отправь сообщение в Discord пользователю @friend.name текст Привет, как дела?","отправь сообщение в discord пользователю friend name текст привет как дела") == .discordMessage("friend.name","Привет, как дела?"))
    precondition(messengerIntent("Джарвис, отправь сообщение @test_user в Телеграме текст Привет!", "отправь сообщение test user в телеграме текст привет") == .message("test_user","Привет!"))
    precondition(messengerIntent("Джарвис, напиши в телеграме @test_user Привет!","напиши в телеграме test user привет") == .message("test_user","Привет!"))
    precondition(messengerIntent("отправь сообщение","отправь сообщение") == .messageHelp)
    precondition(messengerIntent("не отправляй сообщение в Discord","не отправляй сообщение в discord")==nil)
    let contacts=["мама":"test_mom","иван петров":"test_ivan","саша":"test_sasha"]
    precondition(beginMessengerIntent("Джарвис, отправь сообщение маме","отправь сообщение маме",knownTelegram:contacts,knownDiscord:[:]) == .beginMessage(.telegram,"маме"))
    precondition(resolveMessengerContact("маме",contacts:contacts)=="test_mom")
    precondition(validWhatsAppPhone("+48 123 456 789")=="48123456789")
    precondition(validWhatsAppPhone("123") == nil)
    precondition(resolveMessengerContact("Иван Петрову",contacts:contacts)=="test_ivan")
    precondition(messengerIntent("Джарвис, скинь в телегу маме сообщение: Привет!", "скинь в телегу маме сообщение привет",knownTelegram:contacts) == .message("маме","Привет!"))
    precondition(messengerIntent("Джарвис, напиши Иван Петрову в Telegram текст Как дела?", "напиши иван петрову в telegram текст как дела",knownTelegram:contacts) == .message("Иван Петрову","Как дела?"))
    precondition(messengerIntent("Джарвис, отправь в Telegram сообщение Саше, Привет!", "отправь в telegram сообщение саше привет",knownTelegram:contacts) == .message("Саше","Привет!"))
    precondition(discordChannelID("https://discord.com/channels/@me/123456789012345678")=="123456789012345678")
    precondition(discordChannelID("https://evil.com/channels/@me/123456789012345678")==nil)
    precondition(discordChannelID("https://discord.com/channels/123/123456789012345678")==nil)
    print("PASS messenger parsing, exact recipient IDs, safe draft routes")
}
