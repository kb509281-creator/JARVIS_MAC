import Foundation
import AppKit
import UserNotifications
import Darwin

enum ReminderWhen:Equatable {case after(Int), daily(Int,Int), at(Date)}
struct ReminderDraft:Equatable {
    let title:String
    let when:ReminderWhen
}
func reminderDraft(_ raw:String,now:Date=Date(),calendar:Calendar = .current)->ReminderDraft?{
    func groups(_ pattern:String)->[String]?{
        guard let re=try? NSRegularExpression(pattern:pattern,options:[.caseInsensitive]),
              let m=re.firstMatch(in:raw,range:NSRange(raw.startIndex...,in:raw)) else{return nil}
        return (1..<m.numberOfRanges).map{Range(m.range(at:$0),in:raw).map{String(raw[$0])} ?? ""}
    }
    func clean(_ s:String)->String{String(s.trimmingCharacters(in:.whitespacesAndNewlines).prefix(400))}
    if let g=groups(#"(?:напомни|напоминай)\s+(?:мне\s+)?через\s+([0-9]+|одну|один|две|два|три|четыре|пять|десять|пятнадцать|тридцать)\s+(секунд[уы]?|минут[уы]?|час[аов]*)[\s,:]+(.+)"#){
        let n=Int(g[0]) ?? ["одну":1,"один":1,"две":2,"два":2,"три":3,"четыре":4,"пять":5,"десять":10,"пятнадцать":15,"тридцать":30][g[0].lowercased()] ?? 0
        let unit=g[1].lowercased(),mult=unit.hasPrefix("секунд") ? 1:unit.hasPrefix("минут") ? 60:3600
        guard (1...604800).contains(n),n<=604800/mult,!clean(g[2]).isEmpty else{return nil}
        return ReminderDraft(title:clean(g[2]),when:.after(n*mult))
    }
    if let g=groups(#"(?:напомни|напоминай)\s+(?:мне\s+)?(каждый день|ежедневно|сегодня|завтра|послезавтра)\s+в\s+([0-9]{1,2})(?:(?::|\.)([0-9]{2}))?[\s,:]+(.+)"#){
        guard let h=Int(g[1]),(0...23).contains(h),let min=g[2].isEmpty ? 0:Int(g[2]),(0...59).contains(min),!clean(g[3]).isEmpty else{return nil}
        let day=g[0].lowercased()
        if day=="каждый день" || day=="ежедневно"{return ReminderDraft(title:clean(g[3]),when:.daily(h,min))}
        let offset=day=="сегодня" ? 0:day=="завтра" ? 1:2
        guard let date=calendar.date(byAdding:.day,value:offset,to:calendar.startOfDay(for:now)),let time=calendar.date(bySettingHour:h,minute:min,second:0,of:date),time>now else{return nil}
        return ReminderDraft(title:clean(g[3]),when:.at(time))
    }
    return nil
}
func productivityIntent(_ normalizedBody:String,_ raw:String)->Action?{
    let n=normalizedBody
    if n.hasPrefix("не ") || explicitInformationQuestion(n){return nil}
    if ["отдохнем","давай отдохнем","давай отдыхать","отдых","режим отдыха","включи режим отдыха","расслабимся","отдохнуть","время отдыхать","пора отдыхать","перейди в режим отдыха","режим відпочинку","відпочиньмо","rest mode"].contains(n){return .relaxMode}
    if ["поработаем","по работаем","пора работать","начинаем работать","начнем работать","начнем работу","режим работы","рабочий режим","включи рабочий режим","давай поработаем","перейди в рабочий режим","время работать","до роботи","режим роботи","work mode","запускай режим работы","поработаем немного"].contains(n){return .workMode}
    if ["помолчи","тихий режим","усни","режим сна","переходи в сон","перейди в режим сна","режим тишины","отдохни","переходи в тихий режим","замовкни","режим тиші","quiet mode","отдохни и помолчи"].contains(n){return .quietMode}
    if ["диагностика","диагностика мака","диагностика mac","проверь компьютер","проверь систему","проверь мак","проверь нагрузку","проверь мой мак","как себя чувствует мак","почему мак тормозит","почему тормозит мак","сколько оперативной памяти свободно","проверь состояние системы","нагрузка системы"].contains(n){return .diagnose}
    if ["покажи заметки","мои заметки","прочитай заметки","покажи мои заметки"].contains(n){return .listNotes}
    if ["покажи напоминания","мои напоминания","какие напоминания","список напоминаний"].contains(n){return .listReminders}
    if n.hasPrefix("напомни ") || n.hasPrefix("напоминай "){
        if let draft=reminderDraft(raw){return .reminder(draft)}
        return .clarify("Скажи, когда напомнить: через 5 минут, завтра в 9:00 или каждый день в 9:00, и о чём.")
    }
    for p in ["запиши заметку ","добавь заметку ","сохрани заметку ","запомни заметку "] where n.hasPrefix(p){
        let re=try? NSRegularExpression(pattern:#"(?i)(?:запиши|добавь|сохрани|запомни)\s+заметку[\s,:]+(.+)"#)
        if let m=re?.firstMatch(in:raw,range:NSRange(raw.startIndex...,in:raw)),let range=Range(m.range(at:1),in:raw){
            let t=String(raw[range]).trimmingCharacters(in:.whitespacesAndNewlines)
            return t.isEmpty || t.count>1500 ? .clarify("Что записать в заметку?"):.note(t)
        }
    }
    for p in ["найди мне файл ","найди файл ","найди мне документ ","найди документ ","поищи файл ","поищи документ ","найди документы "] where n.hasPrefix(p){
        let q=String(n.dropFirst(p.count))
        return .fileSearch((p.contains("документ") ? "документ ":"")+String(q.prefix(120)))
    }
    for p in ["поищи в интернете ","исследуй в интернете ","сравни в интернете ","проверь в интернете ","найди в интернете ","узнай в интернете "] where n.hasPrefix(p){
        let q=String(n.dropFirst(p.count))
        return q.isEmpty ? .clarify("Что найти в интернете?"):.research(String(q.prefix(250)))
    }
    return nil
}
@MainActor func configureRelaxPlaylist()->String {
    let alert=NSAlert();alert.messageText="Плейлист отдыха"
    alert.informativeText="Введи точное название существующего плейлиста из своей медиатеки Apple Music. Jarvis будет открывать этот плейлист по команде отдыха. Пустое поле оставляет только поиск расслабляющей музыки."
    let field=NSTextField();field.frame=NSRect(x:0,y:0,width:350,height:24);field.stringValue=UserDefaults.standard.string(forKey:"relaxPlaylist") ?? ""
    alert.accessoryView=field;alert.addButton(withTitle:"Сохранить");alert.addButton(withTitle:"Отмена")
    guard alert.runModal() == .alertFirstButtonReturn else{return "Отменено."}
    let name=field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
    guard name.count<=120,!name.contains("\n") else{return "Слишком длинное название."}
    UserDefaults.standard.set(name,forKey:"relaxPlaylist")
    return name.isEmpty ? "Плейлист не задан, будет открыт поиск." : "Плейлист отдыха указан: "+name+"."
}
@MainActor func activateRelax() async ->String {
    let name=UserDefaults.standard.string(forKey:"relaxPlaylist") ?? ""
    guard !name.isEmpty else{
        let result=await openAppleMusicSearch("relaxing music")
        return result+" Выбери свой плейлист в меню «Режимы» для следующего раза."
    }
    return await playUserPlaylist(name)
}
@MainActor func playUserPlaylist(_ name:String) async ->String {
    // Only the owner's explicitly configured existing local library playlist.
    // No downloading, selecting tracks from outside the library, or changing subscription.
    let script="""
    on run argv
      set targetName to item 1 of argv
      tell application id "com.apple.Music"
        if (count of user playlists whose name is targetName) is not 1 then return "MISSING"
        set targetPlaylist to first user playlist whose name is targetName
        play targetPlaylist
        return "OK"
      end tell
    end run
    """
    let result=await Task.detached{readTool("/usr/bin/osascript",["-e",script,name])}.value
    if result=="OK"{return "Режим отдыха. Включил выбранный плейлист."}
    if result=="MISSING"{return await openAppleMusicSearch(name)+" В медиатеке не найден точный плейлист с таким названием."}
    return "Не удалось запустить твой плейлист. Проверь разрешение управления Music и название."
}
@MainActor func activateWork()->String {
    let names=["safari","telegram","chatgpt"]
    var ok=[String](),missing=[String]()
    for (name,title) in zip(names,["Safari","Telegram","ChatGPT"]){
        if let url=appURL(name),NSWorkspace.shared.open(url){ok.append(title)}
        else{missing.append(title)}
    }
    return "Рабочий режим. "+(ok.isEmpty ? "":("Открываю "+ok.joined(separator:", ")+". "))+(missing.isEmpty ? "":("Не нашёл: "+missing.joined(separator:", ")+"."))
}
func diagnosticReport()->String {
    let info=ProcessInfo.processInfo
    let gib=Double(info.physicalMemory)/1073741824
    let top=readTool("/usr/bin/top",["-l","2","-s","1","-n","0"])
    let cpuLine=top.split(separator:"\n").last(where:{$0.hasPrefix("CPU usage:")}).map(String.init)
    let memoryLine=top.split(separator:"\n").last(where:{$0.hasPrefix("PhysMem:")}).map(String.init)
    let pressure=readTool("/usr/bin/memory_pressure",["-Q"])
    let battery=readTool("/usr/bin/pmset",["-g","batt"])
    var rows=["Оперативная память: "+String(format:"%.0f",gib)+" ГБ."]
    if let cpuLine=cpuLine{
        let parts=cpuLine.range(of:#"[0-9]+(?:\.[0-9]+)?% idle"#,options:.regularExpression)
        if let p=parts,let idle=Double(cpuLine[p].split(separator:"%")[0]){let load=max(0,min(100,100-idle));rows.append("Загрузка процессора сейчас "+String(format:"%.0f",load)+"%.");if load>80{rows.append("Процессор сильно загружен.")}}
    }
    if let memoryLine=memoryLine{rows.append(memoryLine.replacingOccurrences(of:"PhysMem:",with:"Память:"))}
    if let r=pressure.range(of:#"[0-9]+%"#,options:.regularExpression){rows.append("Свободный процент по оценке memory pressure: "+String(pressure[r])+".")}
    if let r=battery.range(of:#"[0-9]+%"#,options:.regularExpression){rows.append("Батарея: "+String(battery[r])+".")}
    if let vals=try? URL(fileURLWithPath:NSHomeDirectory()).resourceValues(forKeys:[.volumeAvailableCapacityForImportantUsageKey]),let space=vals.volumeAvailableCapacityForImportantUsage{rows.append("Доступно на диске примерно "+String(space/1_000_000_000)+" ГБ.")}
    rows.append("Это текущий снимок, не менял настройки и не закрывал программы.")
    return rows.joined(separator:" ")
}
struct LocalNote:Codable {let text:String;let date:Date}
@MainActor func notes()->[LocalNote]{
    guard let data=UserDefaults.standard.data(forKey:"jarvisNotes.v1"),let values=try? JSONDecoder().decode([LocalNote].self,from:data) else{return []}
    return values
}
@MainActor func addNote(_ text:String)->String {
    var values=notes()
    guard values.count<1000,!text.isEmpty,text.count<=1500 else{return "Не могу добавить заметку: слишком длинный текст или достигнут лимит."}
    values.append(LocalNote(text:text,date:Date()))
    guard let data=try? JSONEncoder().encode(values) else{return "Не удалось сохранить заметку."}
    UserDefaults.standard.set(data,forKey:"jarvisNotes.v1")
    return "Заметку сохранил."
}
func reminderTrigger(_ w:ReminderWhen)->UNNotificationTrigger{
    switch w{
    case .after(let n):return UNTimeIntervalNotificationTrigger(timeInterval:Double(n),repeats:false)
    case .daily(let h,let m):return UNCalendarNotificationTrigger(dateMatching:DateComponents(hour:h,minute:m),repeats:true)
    case .at(let d):return UNCalendarNotificationTrigger(dateMatching:Calendar.current.dateComponents([.year,.month,.day,.hour,.minute,.second],from:d),repeats:false)
    }
}
@MainActor func saveReminder(_ draft:ReminderDraft) async ->String {
    let center=UNUserNotificationCenter.current()
    do{
        guard try await center.requestAuthorization(options:[.alert,.sound]) else{return "Разреши уведомления Jarvis в настройках macOS."}
        let content=UNMutableNotificationContent();content.title="Jarvis • Напоминание";content.body=draft.title;content.sound = .default
        let trigger=reminderTrigger(draft.when)
        let request=UNNotificationRequest(identifier:"jarvis.reminder."+UUID().uuidString,content:content,trigger:trigger)
        try await center.add(request)
        return "Напоминание создано: "+draft.title+(trigger.repeats ? ". Каждый день.":".")
    }catch{return "Не удалось создать напоминание: "+error.localizedDescription}
}
@MainActor func showReminders() async ->String{
    let all=await UNUserNotificationCenter.current().pendingNotificationRequests()
    let own=all.filter{$0.identifier.hasPrefix("jarvis.reminder.")}
    return own.isEmpty ? "Активных напоминаний Jarvis нет.":"Напоминания Jarvis: "+own.prefix(8).map{$0.content.body+($0.trigger?.repeats==true ? " (каждый день)":"")}.joined(separator:"; ")+"."
}
@MainActor func configureSearchFolder()->String{
    let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.allowsMultipleSelection=false
    panel.message="Выбери папку, где Jarvis разрешено искать только имена и даты файлов."
    panel.directoryURL=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask).first
    NSApp.activate(ignoringOtherApps:true)
    guard panel.runModal() == .OK,let url=panel.url else{return "Поиск отменён."}
    let path=url.resolvingSymlinksInPath().standardizedFileURL.path
    let home=NSHomeDirectory()
    guard path != "/",path != home,!path.hasPrefix(home+"/Library"),!path.hasPrefix(home+"/Pictures"),!path.hasPrefix("/System"),!path.hasPrefix("/Library"),!path.contains(".photoslibrary") else{return "Выбери отдельную папку с документами, не домашний каталог или системную папку."}
    UserDefaults.standard.set(path,forKey:"jarvisSearchFolder");return "Папка поиска: "+url.lastPathComponent+"."
}
struct FileHit{let name:String;let url:URL;let modified:Date}
func findFileNames(root:URL,query:String,now:Date=Date(),calendar:Calendar = .current)->[FileHit]{
    let q=normalized(query)
    var words=q.split(separator:" ").map(String.init).filter{!["мне","файл","документ","документы","тот","за","вчера","сегодня","который","был","последний","по","дата"].contains($0)}
    let wantsDate=q.contains("вчера") || q.contains("сегодня")
    let targetDay=calendar.date(byAdding:.day,value:q.contains("вчера") ? -1:0,to:now) ?? now
    let cutoff=calendar.startOfDay(for:targetDay)
    let next=calendar.date(byAdding:.day,value:1,to:cutoff) ?? now
    if words.count>10{words=Array(words.prefix(10))}
    let root=root.resolvingSymlinksInPath().standardizedFileURL
    let keys:[URLResourceKey]=[.isRegularFileKey,.isSymbolicLinkKey,.isDirectoryKey,.contentModificationDateKey,.creationDateKey]
    guard let e=FileManager.default.enumerator(at:root,includingPropertiesForKeys:keys,options:[.skipsHiddenFiles,.skipsPackageDescendants]) else{return []}
    var hits=[FileHit](),visited=0
    for case let file as URL in e {
        visited+=1;if visited>6000{break}
        guard let meta=try? file.resourceValues(forKeys:Set(keys)) else{continue}
        if meta.isSymbolicLink==true{e.skipDescendants();continue}
        let canonical=file.resolvingSymlinksInPath().standardizedFileURL
        guard canonical.path.hasPrefix(root.path.hasSuffix("/") ? root.path:root.path+"/") else{continue}
        if meta.isSymbolicLink==true{e.skipDescendants();continue}
        guard meta.isRegularFile==true,let modified=meta.contentModificationDate else{continue}
        if wantsDate && !(modified>=cutoff && modified<next) && !(meta.creationDate.map{$0>=cutoff && $0<next} ?? false){continue}
        let name=normalized(file.lastPathComponent)
        if q.contains("документ"),!["pdf","doc","docx","pages","txt","md","rtf","xlsx","csv","pptx"].contains(file.pathExtension.lowercased()){continue}
        if !words.allSatisfy({name.contains($0)}){continue}
        hits.append(FileHit(name:file.lastPathComponent,url:file,modified:modified))
    }
    return Array(hits.sorted{$0.modified>$1.modified}.prefix(10))
}
@MainActor func searchFiles(_ query:String) async ->String{
    if UserDefaults.standard.string(forKey:"jarvisSearchFolder")==nil{let r=configureSearchFolder();if UserDefaults.standard.string(forKey:"jarvisSearchFolder")==nil{return r}}
    guard let path=UserDefaults.standard.string(forKey:"jarvisSearchFolder") else{return "Выбери папку поиска."}
    let root=URL(fileURLWithPath:path)
    let hits=await Task.detached{findFileNames(root:root,query:query)}.value
    guard !hits.isEmpty else{return "В выбранной папке не нашёл подходящих файлов. Содержимое файлов не читал."}
    // Show exact names and reveal only chosen result; no file reading or writing.
    let alert=NSAlert();alert.messageText="Найдено "+String(hits.count)+" файлов"
    let chooser=NSPopUpButton(frame:NSRect(x:0,y:0,width:360,height:26))
    for hit in hits{chooser.addItem(withTitle:hit.name)}
    alert.accessoryView=chooser;alert.addButton(withTitle:"Показать в Finder");alert.addButton(withTitle:"Закрыть")
    NSApp.activate(ignoringOtherApps:true)
    if alert.runModal() == .alertFirstButtonReturn,(0..<hits.count).contains(chooser.indexOfSelectedItem){NSWorkspace.shared.activateFileViewerSelecting([hits[chooser.indexOfSelectedItem].url]);return "Показываю выбранный файл."}
    return "Нашёл "+String(hits.count)+" файлов: "+hits.prefix(3).map(\.name).joined(separator:", ")+"."
}
func matchingSearchTitle(_ title:String,query:String)->Bool {
    let n=normalized(title)
    let words=normalized(query).split(separator:" ").map(String.init).filter{$0.count>=3}
    guard !words.isEmpty,(n.contains("google") || n.contains("поиск google") || n.contains("google search")) else{return false}
    return words.prefix(3).allSatisfy{n.contains($0)}
}
func supportedResearchBrowser(_ id:String)->Bool{
    ["com.apple.Safari","com.google.Chrome","org.mozilla.firefox","com.microsoft.edgemac","com.brave.Browser","com.operasoftware.Opera"].contains(id)
}
@MainActor func openResearchBrowser(_ query:String)->String{
    guard let url=address("https://www.google.com/search",["q":query]),NSWorkspace.shared.open(url) else{return "Не удалось открыть поиск."}
    return "Открываю результаты поиска. Скажи «Джарвис, посмотри на экран, сравни результаты», и я объясню видимые источники по актуальному тексту страницы."
}
func testProductivity(){
    precondition(parse("Джарвис давай отдохнем",voice:true) == .relaxMode)
    precondition(parse("Джарвис давай по работаем",voice:true) == .workMode)
    precondition(parse("Джарвис помолчи",voice:true) == .quietMode)
    precondition(parse("Джарвис почему мак тормозит",voice:true) == .diagnose)
    precondition(parse("Джарвис запиши заметку: Привет, мир!",voice:true) == .note("Привет, мир!"))
    precondition(parse("Джарвис напомни через 5 минут позвонить маме",voice:true) == .reminder(ReminderDraft(title:"позвонить маме",when:.after(300))))
    precondition(parse("Джарвис напоминай каждый день в 09:30 зарядка",voice:true) == .reminder(ReminderDraft(title:"зарядка",when:.daily(9,30))))
    precondition(reminderDraft("напомни через 0 минут тест")==nil)
    precondition(reminderDraft("напоминай каждый день в 29:99 тест")==nil)
    precondition(reminderTrigger(.daily(9,30)).repeats)
    precondition(!reminderTrigger(.after(300)).repeats)
    precondition(parse("Джарвис найди документ за вчера",voice:true) == .fileSearch("документ за вчера"))
    precondition(parse("Джарвис сравни в интернете процессоры",voice:true) == .research("процессоры"))
    precondition(ordinaryIntent(.musicSearch("90s hits")) && ordinaryIntent(.open("safari")) && !ordinaryIntent(.message("friend","hi")) && !ordinaryIntent(.editSelection("hi")))
    precondition(clearCloseRequest("закрой телегу","telegram") && !clearCloseRequest("как закрыть телеграм","telegram"))
    precondition(matchingSearchTitle("процессоры Apple - Google Search",query:"процессоры Apple"))
    precondition(!matchingSearchTitle("личная вкладка",query:"процессоры"))
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("Jarvis-test-files-"+UUID().uuidString)
    do{
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:root)}
        let file=root.appendingPathComponent("отчёт.pdf")
        try Data("fixture".utf8).write(to:file)
        let yesterday=Date().addingTimeInterval(-86400)
        try FileManager.default.setAttributes([.modificationDate:yesterday],ofItemAtPath:file.path)
        let found=findFileNames(root:root,query:"документ за вчера");precondition(found.first?.name=="отчёт.pdf","Fixture file lookup failed: "+found.map(\.name).joined(separator:","))
        precondition(findFileNames(root:root,query:"неизвестный").isEmpty)
    }catch{fatalError("Fixture test: "+error.localizedDescription)}
    print("PASS work/rest/quiet modes, reminder syntax and triggers, notes, file and browser research routing")
}

func archiveLegacyJarvisBackups(){
    let base=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
    let old=base.appendingPathComponent("JarvisBackups"),dest=base.appendingPathComponent("JarvisBackups.noindex")
    let fm=FileManager.default
    guard (try? old.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])).map({$0.isDirectory==true && $0.isSymbolicLink != true})==true else{return}
    try? fm.createDirectory(at:dest,withIntermediateDirectories:true)
    guard (try? dest.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])).map({$0.isDirectory==true && $0.isSymbolicLink != true})==true else{return}
    let entries=(try? fm.contentsOfDirectory(at:old,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey])) ?? []
    for e in entries where e.lastPathComponent.hasPrefix("previous") || e.lastPathComponent.hasPrefix("legacy."){
        guard let v=try? e.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]),v.isDirectory==true,v.isSymbolicLink != true else{continue}
        let target=dest.appendingPathComponent(e.lastPathComponent)
        if !fm.fileExists(atPath:target.path){try? fm.moveItem(at:e,to:target)}
    }
}

