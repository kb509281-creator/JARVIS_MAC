import Foundation
import AppKit

enum MessengerKind:String,CaseIterable {case telegram,discord}
func messengerIntent(_ raw:String,_ body:String)->Action? {
    guard ["напиши","отправь","пошли","передай","пришли"].contains(where:{body==$0||body.hasPrefix($0+" ")}) else{return nil}
    let service = #"(телеграм(?:м)?(?:е)?|telegram|дискорд(?:е)?|discord)"#
    let verb = #"(?:напиши|отправь|пошли|передай|пришли)"#
    let opts = #"(?:\s+(?:мне|пожалуйста|сообщение|текст)){0,4}"#
    let recipient = #"(?:\s+(?:пользователю|контакту|человеку|нику|с\s+ником|ник)){0,4}\s+@?([\p{L}\p{N}_.-]{2,64})"#
    let payload = #"[\s,:]+(?:(?:текст|сообщение|скажи|напиши)[\s,:]+)?(.+)"#
    let patterns=[verb+opts+#"\s+(?:в|через)\s+"#+service+recipient+payload,
                  verb+opts+recipient+#"\s+(?:в|через)\s+"#+service+payload]
    for (i,p) in patterns.enumerated(){
        guard let re=try? NSRegularExpression(pattern:p,options:[.caseInsensitive]),
              let m=re.firstMatch(in:raw,range:NSRange(raw.startIndex...,in:raw)),
              m.numberOfRanges==4 else{continue}
        func match(_ n:Int)->String?{guard let range=Range(m.range(at:n),in:raw) else{return nil};return String(raw[range])}
        guard let platform=match(i==0 ? 1:2),let nick=match(i==0 ? 2:1),let content=match(3) else{continue}
        let kind=normalized(platform).hasPrefix("дискорд")||platform.lowercased()=="discord" ? MessengerKind.discord:.telegram
        return kind == .telegram ? .message(nick,content) : .discordMessage(nick,content)
    }
    let looksLikeMessage=body.contains("сообщение")||body.contains("телеграм")||body.contains("telegram")||body.contains("дискорд")||body.contains("discord")
    return looksLikeMessage ? .messageHelp : nil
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
    alert.messageText=kind == .telegram ? "Запомнить контакт Telegram":"Запомнить личный чат Discord"
    alert.informativeText=kind == .telegram ? "Введи имя для голосовой команды и точный публичный @username." : "В Discord скопируй ссылку на личный чат (discord.com/channels/@me/ID) и укажи имя, которое будешь произносить. Jarvis не читает твои переписки."
    let name=NSTextField();name.placeholderString="Имя или ник"
    let address=NSTextField();address.placeholderString=kind == .telegram ? "@username":"Ссылка на личный чат или ID"
    let stack=NSStackView(views:[name,address]);stack.orientation = .vertical;stack.spacing=8;stack.frame=NSRect(x:0,y:0,width:400,height:62)
    name.widthAnchor.constraint(equalToConstant:380).isActive=true;address.widthAnchor.constraint(equalToConstant:380).isActive=true
    alert.accessoryView=stack;alert.addButton(withTitle:"Запомнить");alert.addButton(withTitle:"Отмена")
    guard alert.runModal() == .alertFirstButtonReturn else{return "Отменено."}
    let alias=messengerAlias(name.stringValue)
    guard alias.count>=2,alias.count<=64,alias.range(of:#"\A[\p{L}\p{N}_.-]+\z"#,options:.regularExpression) != nil else{return "Укажи короткий ник одним словом."}
    let value:String
    if kind == .telegram {
        let n=messengerAlias(address.stringValue);guard validTelegramNick(n) else{return "Неверный username Telegram."};value=n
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
        let target=messengerContacts(kind)[alias] ?? alias
        guard validTelegramNick(target) else{return "Назови латинский @username Telegram или добавь контакт в меню «Мессенджеры»."}
        let a=NSAlert();NSApp.activate(ignoringOtherApps:true);a.messageText="Telegram · @"+target
        a.informativeText=text+"\n\nПроверь получателя и текст. Отправка вручную."
        a.addButton(withTitle:"Открыть черновик");a.addButton(withTitle:"Отмена")
        guard a.runModal() == .alertFirstButtonReturn else{return "Отменено."}
        let draft=text.hasPrefix("@") ? " "+text:text
        guard let u=address("tg://resolve",["domain":target,"text":draft]),NSWorkspace.shared.open(u) else{return "Не удалось открыть Telegram."}
        return "Черновик готов. Проверь чат и отправь."
    }
    guard let id=messengerContacts(kind)[alias].flatMap(discordChannelID) ?? discordChannelID(alias) else {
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
    precondition(discordChannelID("https://discord.com/channels/@me/123456789012345678")=="123456789012345678")
    precondition(discordChannelID("https://evil.com/channels/@me/123456789012345678")==nil)
    precondition(discordChannelID("https://discord.com/channels/123/123456789012345678")==nil)
    print("PASS messenger parsing, exact recipient IDs, safe draft routes")
}
