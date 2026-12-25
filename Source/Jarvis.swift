import SwiftUI
import AppKit
import Speech
import AVFoundation
import UniformTypeIdentifiers

var links:[String:String] {
 get {UserDefaults.standard.dictionary(forKey:"shortcuts") as? [String:String] ?? [:]}
 set {UserDefaults.standard.set(newValue,forKey:"shortcuts")}
}

let apps = ["спотифай":"com.spotify.client","споти фай":"com.spotify.client","spotify":"com.spotify.client","хром":"com.google.Chrome","гугл хром":"com.google.Chrome","телега":"ru.keepcoder.Telegram","слак":"com.tinyspeck.slackmacgap","фото":"com.apple.Photos","погоду":"com.apple.weather","карты":"com.apple.Maps","напоминания":"com.apple.reminders","часы":"com.apple.clock","терминал мак":"com.apple.Terminal","чат джи пи ти":"com.openai.codex","чат джипити мак":"com.openai.codex","safari":"com.apple.Safari","discord":"com.hnc.Discord","steam":"com.valvesoftware.steam","telegram":"ru.keepcoder.Telegram","chatgpt":"com.openai.codex","сафари":"com.apple.Safari","браузер":"com.apple.Safari","телеграм":"ru.keepcoder.Telegram","телеграмм":"ru.keepcoder.Telegram","стим":"com.valvesoftware.steam","дискорд":"com.hnc.Discord","заметки":"com.apple.Notes","калькулятор":"com.apple.calculator","музыку":"com.apple.Music","настройки":"com.apple.systempreferences","календарь":"com.apple.iCal","почту":"com.apple.mail","код":"com.microsoft.VSCode","файндер":"com.apple.finder","чат джипити":"com.openai.codex","чат gpt":"com.openai.codex","роблокс":"com.roblox.RobloxPlayer"]
let sites = ["ютуб":"https://www.youtube.com","youtube":"https://www.youtube.com","гугл":"https://www.google.com","чат":"https://chatgpt.com"]
enum Action:Equatable {
 case discordMessage(String,String), messageHelp, calendar(CalendarDraft), teach(String,String), unrecognized(String), openSource, close(String), clarify(String), weather(String), market(String), film(String,String), message(String,String), timer(Int),cancelTimer,ignore, hello, stop, clock, date, battery, mute(Bool), volume(Int), step(Int), open(String), search(String), question(String), unknown
}
func commandBody(_ input:String, voice:Bool)->String? {
 let words=normalized(input).split(separator:" ").map(String.init)
 let wake=["джарвис","джарвес","джервис","jarvis","джарвисc","джарвисс","джар вис"]
 let greetings=["эй","привет","слушай","так","алло","ну"]
 var start=0
 if words.first.map(wake.contains)==true {start=1}
 else if words.count>=2,greetings.contains(words[0]),wake.contains(words[1]) {start=2}
 else if words.count>=2,words[0]=="джар",words[1]=="вис" {start=2}
 else if words.count>=3,greetings.contains(words[0]),words[1]=="джар",words[2]=="вис" {start=3}
 if voice && start==0{return nil}
 var s=words.dropFirst(start).joined(separator:" ")
 // Remove polite wrappers only at the command boundary, never from its payload.
 let polite=["пожалуйста ","можешь пожалуйста ","можешь ","мог бы ","будь добр ","давай ","ну давай ","а можешь ","а теперь "]
 while let p=polite.first(where:{s.hasPrefix($0)}){s=String(s.dropFirst(p.count))}
 if s.hasSuffix(" пожалуйста"){s=String(s.dropLast(" пожалуйста".count))}
 return s
}
func parse(_ input:String, voice:Bool)->Action {
 guard var s=commandBody(input,voice:voice) else{return .ignore}
 // A question about commands is not permission to execute one.
 for p in ["вопрос ","скажи мне ","скажи ","подскажи "] where s.hasPrefix(p){
 s=String(s.dropFirst(p.count))
 if applicationCommand(s,closing:true) != nil || applicationCommand(s,closing:false) != nil{return .question(s)}
 break
 }
 if let action=messengerIntent(input,s){return action}
 if let action=teachingAction(s){return action}
 if let action=calendarIntent(s){return action}
 if sourceRequest(s){return .openSource}
 if let result=extra(s,input){return result}
 if s=="отмени таймер" || s=="сбрось таймер"{return .cancelTimer}
 for prefix in ["поставь таймер на ","таймер на ","таймер "] where s.hasPrefix(prefix) {
 let parts=s.dropFirst(prefix.count).split(separator:" ")
 guard parts.count==2 else{return .unknown}
 let names=["одну":1,"один":1,"две":2,"два":2,"три":3,"четыре":4,"пять":5,"десять":10,"пятнадцать":15,"двадцать":20,"тридцать":30]
 guard let n=Int(parts[0]) ?? names[String(parts[0])],(1...86400).contains(n) else{return .unknown}
 let k=parts[1].hasPrefix("минут") ? 60 : parts[1].hasPrefix("секунд") ? 1 : parts[1].hasPrefix("час") ? 3600 : 0
 if (1...86400).contains(n*k){return .timer(n*k)}
 return .unknown
 }
 switch s {
 case "","привет","ты тут","ты здесь":return .hello
 case "отключись","перестань слушать","стоп","выключи микрофон":return .stop
 case "который час","время","сколько времени","сколько сейчас времени":return .clock
 case "дата","какое сегодня число","какой сегодня день":return .date
 case "заряд","сколько заряда","какой заряд","заряд батареи","батарея":return .battery
 case "выключи звук","без звука":return .mute(true)
 case "включи звук","верни звук":return .mute(false)
 case "громче","сделай громче":return .step(10)
 case "тише","сделай тише":return .step(-10)
 default:break
 }
 for p in ["установи громкость на ","поставь громкость на ","громкость на ","установи громкость ","громкость "] where s.hasPrefix(p) {
 let n=String(s.dropFirst(p.count)).split(separator:" ").first.map(String.init) ?? ""
 if let i=Int(n) ?? ["ноль":0,"десять":10,"двадцать":20,"тридцать":30,"сорок":40,"пятьдесят":50,"шестьдесят":60,"семьдесят":70,"восемьдесят":80,"девяносто":90,"сто":100][n], (0...100).contains(i){return .volume(i)}
 return .unknown
 }
 if let a=applicationCommand(s,closing:false){return a}
 for p in ["найди в интернете ","найди ","загугли "] where s.hasPrefix(p){return .search(String(s.dropFirst(p.count)))}
 if ["покажи ","перейди ","сверни ","разверни ","сделай "].contains(where:s.hasPrefix){return .unrecognized(s)}
 return .question(s)
}
func testParser(){
 let tests:[(String,Action)]=[("Джарвис таймер на пять минут",.timer(300)),("Джарвис таймер на 20 секунд",.timer(20)),("Джарвис отмени таймер",.cancelTimer),("Джарвис открой ChatGPT",.open("chatgpt")),("Джарвис таймер на 99 часов",.unknown),("Привет, Джарвис!",.hello),("Джарвис, открой Сафари!",.open("сафари")),("Джарвис громкость 40%",.volume(40)),("Джарвис, громкость на пятьдесят",.volume(50)),("Джарвис открой терминал",.open("терминал")),("Джарвис, закрой Спотифай",.close("спотифай")),("Джарвис, открой Spotify",.open("spotify")),("Джарвис, какая сегодня погода?",.weather("какая сегодня погода")),("Джарвис, почему небо голубое?",.question("почему небо голубое")),("Джарвис, открой фильм Дюна на Киного",.film("дюна","киного")),("Джарвис напиши в Телеграме @test_user Привет!",.message("test_user","Привет!")),("закрой Spotify",.ignore),("Джарвис что на рынке",.market("что на рынке")),("включи звук",.ignore),("Джарвис выключи звук",.mute(true)),("Джарвис тише",.step(-10)),("Джарвис стоп",.stop),("Jarvis вопрос как дела",.question("как дела")),("Джарвис найди в интернете тест",.search("тест")),("не слушай джарвис открой стим",.ignore),("Джарвис громкость 130",.unknown),("Джарвис заряд",.battery)]
 let appTests:[(String,Action)]=[
 ("Джарвис, закрой программу",.close(currentApplicationTarget)),
 ("Джарвис, заверши работу текущего приложения",.close(currentApplicationTarget)),
 ("Эй, Джарвис, можешь пожалуйста закрыть приложение Telegram?",.close("telegram")),
 ("Джарвис, выйди из Телеграма",.close("телеграма")),
 ("Джарвис, выключи Сафари",.close("сафари")),
 ("Джарвис, пожалуйста, запусти программу Google Chrome",.open("google chrome")),
 ("Джарвис, открыть Safari, пожалуйста",.open("safari")),
 ("Джар вис, открой VS Code",.open("vs code")),
 ("Джарвис, закрой",.clarify("Какую программу закрыть?")),
 ("Джарвис, закрой все приложения",.clarify("Назови одну программу, которую нужно закрыть.")),
 ("Джарвис, закрой Safari и Telegram",.clarify("Назови одну программу, которую нужно закрыть.")),
 ("Джарвис, закрой окно",.clarify("Уточни название программы. Закрытие окна не завершает работу приложения.")),
 ("Джарвис, не закрывай Safari",.question("не закрывай safari")),
 ("Джарвис, как закрыть Telegram?",.question("как закрыть telegram")),
 ("Джарвис, не открой Safari",.question("не открой safari")),
 ("Джарвис, вопрос: закрыть Safari?",.question("закрыть safari")),
 ("Джарвис закрой программы",.clarify("Назови одну программу, которую нужно закрыть.")),
 ("Мой Джарвис закрой Safari",.ignore),
 ("Джарвис, открой программу",.clarify("Какую программу открыть?")),
 ("Джарвис открой мне пожалуйста Telegram",.open("telegram")),
 ("Джарвис открой мне пожалуйста исходники твоей программы",.openSource)
 ]
 for (s,a) in tests+appTests {precondition(parse(s,voice:true)==a,s)}
 precondition(parse("закрой Telegram",voice:false) == .close("telegram"))
 precondition(parse("обсуждаем Джарвис открой Safari",voice:false) == .question("обсуждаем джарвис открой safari"))
 precondition(appBundleIDs("телеграма").contains("ru.keepcoder.Telegram"))
 precondition(appBundleIDs("telegram").contains("org.telegram.desktop"))
 precondition(appBundleIDs("chatgpt").contains("com.openai.chat"))
 precondition(appBundleIDs("safari") == ["com.apple.Safari"])
 let start=Date()
 for _ in 0..<500 {for (s,a) in tests+appTests {precondition(parse(s,voice:true)==a)}}
 print("OK",tests.count+appTests.count,"mean parser ms",Date().timeIntervalSince(start)*1000/Double(500*(tests.count+appTests.count)))
}
func readTool(_ path:String,_ args:[String])->String {
 let p=Process(),out=Pipe()
 p.executableURL=URL(fileURLWithPath:path);p.arguments=args;p.standardOutput=out;p.standardError=FileHandle.nullDevice
 do{try p.run();let data=out.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit()
 if p.terminationStatus==0{return String(decoding:data,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)}}catch{}
 return "ERROR"
}
@MainActor final class Pilot:ObservableObject {
 @Published var input=""
 @Published var guide=false
 @Published var listening=false
 @Published var status="Ожидаю запуска"
 @Published var reply="Я готов. Включи микрофон или напиши команду."
 @Published var heard=""
 @Published var network=false
 @Published var sound=true
 @Published var fast=true
 @Published var conversationMode=UserDefaults.standard.object(forKey:"conversationMode") as? Bool ?? true {
 didSet { UserDefaults.standard.set(conversationMode,forKey:"conversationMode");if !conversationMode{dialogueUntil = .distantPast} }
 }
 @Published var timerEnd:Date?
 private var countdown:Task<Void,Never>?
 func bind(){
 let panel=NSOpenPanel();panel.allowedContentTypes=[.applicationBundle];panel.directoryURL=URL(fileURLWithPath:"/Applications")
 panel.message="Выбери программу для голосового запуска"
 guard panel.runModal() == .OK,let url=panel.url,let id=Bundle(url:url)?.bundleIdentifier else{return}
 let alert=NSAlert();alert.messageText="Как называть программу?"
 let field=NSTextField(frame:NSRect(x:0,y:0,width:270,height:26));field.stringValue=url.deletingPathExtension().lastPathComponent
 alert.accessoryView=field;alert.addButton(withTitle:"Добавить");alert.addButton(withTitle:"Отмена")
 guard alert.runModal() == .alertFirstButtonReturn else{return}
 let alias=field.stringValue.lowercased().replacingOccurrences(of:"ё",with:"е").split{!$0.isNumber && !$0.isLetter}.joined(separator:" ")
 guard !alias.isEmpty,sites[alias]==nil,appBundleIDs(alias).isEmpty,!["загрузки","документы","рабочий стол"].contains(alias) else{reply="Выбери другое имя, это уже занято.";return}
 links[alias]=id;reply="Теперь скажи «Джарвис, открой "+alias+"»."
 }
 @Published var busy=false
 private var engine=AVAudioEngine()
 private var task:SFSpeechRecognitionTask?
 private var req:SFSpeechAudioBufferRecognitionRequest?
 private var installed=false
 private var generation=0
 private var debounce:Task<Void,Never>?
 private let silence=SpeechSilenceGate()
 private var bestPhrase=""
 private var lastResponse=""
 private var lastResponseAt=Date.distantPast
 private var speaker:AVAudioPlayer?
 private var active=0
 private var failures=0
 private var followUntil=Date.distantPast
 private var dialogueUntil=Date.distantPast
 @Published private(set) var learning = LearningStore(UserDefaults.standard.dictionary(forKey:"learnedCommands.v1") as? [String:String] ?? [:])
 private var pendingLearning: String?
 private var learningUntil = Date.distantPast
 func forgetLearned(_ phrase:String){learning.forget(phrase);saveLearned();reply="Команда забыта."}
 private func saveLearned(){UserDefaults.standard.set(learning.mappings,forKey:"learnedCommands.v1")}
 private func resolve(_ text:String, voice:Bool)->Action {
  if let phrase=commandBody(text,voice:voice),let learned=learning.action(phrase){return learned}
  return parse(text,voice:voice)
 }
 private func spoken(_ phrase:String)->Action{
 let a=resolve(phrase,voice:true)
 if a == .ignore && pendingLearning != nil && learningUntil>Date(),
    let body=commandBody(phrase,voice:false),case .teach(let p,let i)?=teachingAction(body),p.isEmpty,!i.isEmpty {return .teach(p,i)}
 if a == .ignore && conversationMode && dialogueUntil>Date() && !phrase.isEmpty {
 let follow=parse(phrase,voice:false)
 switch follow {case .question,.stop:return follow;default:return .ignore}
 }
 if a == .ignore && followUntil>Date() && !phrase.isEmpty{
 let follow=parse(phrase,voice:false)
 if case .close = follow{return .ignore} // A close request always needs a fresh wake word.
 return follow
 }
 return a
 }
 private var memory=[[String:String]]()
 func resetDialogue(){memory.removeAll();dialogueUntil = .distantPast;reply="Начали новый разговор."}
 private let rec=SFSpeechRecognizer(locale:Locale(identifier:"ru-RU"))
 func start(){
 listening=true;status="Запрашиваю доступ";failures=0
 Task{
 let mic=await AVCaptureDevice.requestAccess(for:.audio)
 guard listening else{return}
 guard mic else{fail("Разреши доступ к микрофону в настройках конфиденциальности.");return}
 let speech=await withCheckedContinuation{ c in SFSpeechRecognizer.requestAuthorization{c.resume(returning:$0)} }
 guard listening else{return}
 guard speech == .authorized else{fail("Разреши распознавание речи в настройках конфиденциальности.");return}
 listen()
 }
 }
 func fail(_ message:String){stop();reply=message}
 func clear(){
 generation+=1;debounce?.cancel();debounce=nil
 if installed{engine.stop();engine.inputNode.removeTap(onBus:0);installed=false}
 req?.endAudio();task?.cancel();task=nil;req=nil
 }
 func stop(){
 listening=false;pendingLearning=nil;learningUntil = .distantPast;followUntil = .distantPast;dialogueUntil = .distantPast;clear();active+=1;busy=false;status="Микрофон выключен"
 speaker?.stop();speaker=nil
 }
 func listen(){
 guard listening && !busy else{return}
 clear()
 silence.reset();bestPhrase=""
 guard let rec=rec,rec.isAvailable else{fail("Русское распознавание сейчас недоступно. Проверь настройки диктовки.");return}
 guard network || rec.supportsOnDeviceRecognition else{fail("На этом Mac нет локального распознавания русского. Можно разрешить обработку речи Apple и включить микрофон снова.");return}
 let r=SFSpeechAudioBufferRecognitionRequest();req=r
 r.requiresOnDeviceRecognition = !network
 r.shouldReportPartialResults=true;r.contextualStrings=["Джарвис","Спотифай","Spotify","Сафари","Стим","Телеграм","Дискорд","чат джипити"]
 let input=engine.inputNode, fmt=input.outputFormat(forBus:0)
 guard fmt.sampleRate>0 && fmt.channelCount>0 else{fail("Нет доступного микрофона.");return}
 let gate=silence
 input.installTap(onBus:0,bufferSize:1024,format:fmt){buffer,_ in gate.inspect(buffer);r.append(buffer)}
 installed=true
 do{try engine.start()}catch{fail(error.localizedDescription);return}
 let id=generation
 status=dialogueUntil>Date() ? "Диалог • можешь продолжить вопрос" : followUntil>Date() ? "Слушаю команду без обращения" : "Слушаю • пауза 2 секунды завершает команду"
 let deadline=max(followUntil,dialogueUntil)
 let waitSeconds=max(0.1,min(21,deadline.timeIntervalSinceNow+0.1))
 Task{
 try? await Task.sleep(nanoseconds:UInt64(waitSeconds*1_000_000_000))
 if generation==id && listening && followUntil<Date() && dialogueUntil<Date(){status="Слушаю • пауза 2 секунды завершает команду"}
 }
 task=rec.recognitionTask(with:r){ [weak self] result,error in
 let phrase=result?.bestTranscription.formattedString ?? ""
 Task{@MainActor in
 guard let self=self,self.generation==id,self.listening else{return}
 if !phrase.isEmpty{
  self.heard=phrase;self.failures=0
  if self.bestPhrase != phrase {self.bestPhrase=phrase;self.silence.text()}
 }
 if error != nil && phrase.isEmpty && (error as NSError?)?.code != 1110 {
 self.failures+=1
 if self.failures>=4{self.fail("Не удалось распознать речь. Проверь микрофон и языковые настройки.");return}
 }
 guard self.debounce==nil else{return}
 self.debounce=Task{
  while !Task.isCancelled,id==self.generation,!self.silence.ready(){try? await Task.sleep(nanoseconds:100_000_000)}
  guard !Task.isCancelled,id==self.generation else{return}
  let phrase=self.bestPhrase
  if Date().timeIntervalSince(self.lastResponseAt)<5,likelyEcho(phrase,self.lastResponse){self.listen();return}
  let a=self.spoken(phrase)
  if a == .ignore {self.listen()}else{self.run(phrase,voice:true)}
 }
 }
 }
 }
 func run(_ s:String,voice:Bool=false){
 guard !busy else{return}
 let a=voice ? spoken(s):resolve(s,voice:false)
 if a == .ignore{return}
 followUntil = .distantPast;dialogueUntil = .distantPast;clear();heard=s;busy=true;status="Выполняю";active+=1
 let id=active
 Task{
 var response=await perform(a)
 guard id==active else{return}
 if response=="Не нашёл приложение или папку.",case .open = a,let phrase=commandBody(s,voice:false),mayLearn(phrase){
  pendingLearning=phrase;learningUntil=Date().addingTimeInterval(60)
  response="Не понял, что открыть. Скажи: «Это новая команда, тебе нужно…» и объясни действие."
 }
 reply=response
 let skip=fast && (response=="Открываю." || response=="Готово." || response=="Открываю результаты поиска.")
 if sound && Components.shared.voice && !skip && !response.isEmpty {
 status="Отвечаю"
 do{
 let file=try await renderVoice(response,dir:voiceDir)
 defer{if response != testLine && response != greeting{try? fm.removeItem(at:file)}}
 guard id==active else{return}
 let player=try AVAudioPlayer(contentsOf:file);speaker=player;player.enableRate=true;player.rate=0.93
 if !player.play(){throw Fault("Нет звука.")}
 while player.isPlaying && id==active{try? await Task.sleep(nanoseconds:50000000)}
 lastResponse=response;lastResponseAt=Date();try? await Task.sleep(nanoseconds:450_000_000)
 }catch{if id==active{reply += "\nПроверь голос в разделе «Компоненты»."}}
 }
 guard id==active else{return}
 if pendingLearning != nil && learningUntil>Date(){
 switch a {case .teach,.unrecognized,.open:learningUntil=Date().addingTimeInterval(60);default:break}
 }
 if voice && a == .hello{followUntil=Date().addingTimeInterval(8)}
 if voice && conversationMode && Components.shared.ai {
 if case .question = a {dialogueUntil=Date().addingTimeInterval(20)}
 }
 busy=false;status="Готов";if listening{listen()}
 }
 }
 func perform(_ a:Action) async ->String {
 switch a{
 case .calendar(let draft):return await saveCalendarDraft(draft)
 case .openSource:
  let folder=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/JarvisLocal/ProjectSource")
  guard FileManager.default.fileExists(atPath:folder.path),NSWorkspace.shared.open(folder) else{return "Исходники закрыты в репозитории владельца. Эта сборка не содержит исходный код."}
  return "Открываю исходники Jarvis."
 case .unrecognized(let phrase):
  if mayLearn(phrase){pendingLearning=phrase;learningUntil=Date().addingTimeInterval(60);return "Не знаю эту команду. Скажи: «Это новая команда, тебе нужно…» и объясни действие."}
  return "Уточни команду."
 case .teach(let phrase,let instruction):
  let p=phrase.isEmpty && learningUntil>Date() ? pendingLearning : phrase
  guard let p=p,!p.isEmpty else{return "Сначала назови новую команду или скажи «Запомни команду ... означает ...»."}
  if instruction.isEmpty{
   guard mayLearn(p) else{return "Нельзя менять встроенную команду."}
   pendingLearning=p;learningUntil=Date().addingTimeInterval(60);return "Что должна делать команда «"+p+"»?"
  }
  guard learning.teach(p,instruction) else{return "Не могу запомнить это действие. Можно обучить открытию исходников, известных программ, закрытию одной программы, времени, батарее, таймеру или громкости. Нельзя менять встроенные команды или запускать код."}
  saveLearned();pendingLearning=nil;learningUntil = .distantPast
  return "Запомнил: «"+p+"» означает «"+normalized(instruction)+"». Скажи команду с обращением «Джарвис»."
 case .cancelTimer:countdown?.cancel();timerEnd=nil;return "Таймер отменён."
 case .timer(let seconds):
 countdown?.cancel();timerEnd=Date().addingTimeInterval(Double(seconds))
 countdown=Task{
 try? await Task.sleep(nanoseconds:UInt64(seconds)*1000000000)
 guard !Task.isCancelled else{return}
 self.timerEnd=nil;self.reply="Время вышло!"
 NSSound(named:"Glass")?.play()
 NSApp.requestUserAttention(.criticalRequest)
 }
 return "Таймер запущен."
 case .hello:return "На связи."
 case .stop:followUntil = .distantPast;dialogueUntil = .distantPast;listening=false;return "Микрофон выключен."
 case .clock,.date:
 let f=DateFormatter();f.locale=Locale(identifier:"ru_RU");f.dateFormat=a == .clock ? "HH:mm" : "EEEE, d MMMM";return f.string(from:Date())
 case .battery:
 let s=readTool("/usr/bin/pmset",["-g","batt"])
 if let i=s.range(of:"[0-9]+%",options:.regularExpression){return "Заряд батареи "+String(s[i])};return "Не удалось узнать заряд."
 case .volume,.step,.mute:
 var cmd=""
 switch a{
 case .volume(let n):cmd="set volume output volume "+String(n)
 case .step(let d):
 guard let n=Int(readTool("/usr/bin/osascript",["-e","output volume of (get volume settings)"])) else{return "Громкость недоступна."}
 cmd="set volume output volume "+String(max(0,min(100,n+d)))
 case .mute(let yes):cmd=yes ? "set volume with output muted" : "set volume without output muted"
 default:break
 }
 return readTool("/usr/bin/osascript",["-e",cmd])=="ERROR" ? "Не удалось изменить звук." : "Готово."
 case .close(let name):return await closeApp(name)
 case .clarify(let message):return message
 case .weather(let q):return await weather(q)
 case .market(let q):
 if q.contains("акци") || q.contains("фондов"){return await perform(.search("фондовый рынок сегодня"))}
 return await quotes()
 case .message(let nick,let text):return prepareMessenger(.telegram,nick,text)
 case .discordMessage(let nick,let text):return prepareMessenger(.discord,nick,text)
 case .messageHelp:return "Назови мессенджер, ник и текст: «Отправь сообщение в Телеграм @username текст Привет»."
 case .film(let title,let site):
 let targets=["ютуб":"https://www.youtube.com/results","youtube":"https://www.youtube.com/results","нетфликс":"https://www.netflix.com/search","netflix":"https://www.netflix.com/search","кинопоиск":"https://www.kinopoisk.ru/index.php"]
 if let base=targets[site] {
 let key=base.contains("youtube") ? "search_query" : site=="кинопоиск" ? "kp_query":"q"
 if let u=address(base,[key:title]),NSWorkspace.shared.open(u){return "Открываю результаты поиска."}
 }
 return await perform(.search(title+" фильм "+site))
 case .open(let name):
 let dirs:[String:FileManager.SearchPathDirectory]=["загрузки":.downloadsDirectory,"документы":.documentDirectory,"рабочий стол":.desktopDirectory]
 var url:URL?
 if let d=dirs[name]{url=FileManager.default.urls(for:d,in:.userDomainMask).first}
 if url==nil{url=appURL(name)}
 if let link=sites[name]{url=URL(string:link)}
 guard let u=url,NSWorkspace.shared.open(u) else{return "Не нашёл приложение или папку."}
 return "Открываю."
 case .search(let q):
 var url=URLComponents(string:"https://www.google.com/search")!;url.queryItems=[URLQueryItem(name:"q",value:q)]
 return NSWorkspace.shared.open(url.url!) ? "Открываю результаты поиска." : "Не удалось открыть браузер."
 case .question(let q):return await chat(q)
 default:return "Уточни команду или число."
 }
 }
 func chat(_ q:String) async ->String{
 let c=Components.shared
 guard c.ai else{c.visible=true;return "Чтобы беседовать, установи локальный ИИ в разделе «Компоненты»."}
 do{try await c.launch()}catch{return error.localizedDescription}
 var r=URLRequest(url:URL(string:c.base+"/api/chat")!,timeoutInterval:80)
 r.httpMethod="POST";r.setValue("application/json",forHTTPHeaderField:"Content-Type")
 let user=["role":"user","content":q]
 let msgs=[["role":"system","content":"Ты спокойный, уверенный и тактичный русскоязычный голосовой помощник. Отвечай по делу, короткими ясными предложениями, с лёгкой сдержанной интонацией. Не повторяй и не пересказывай слова пользователя; сразу отвечай на вопрос. Помни предыдущие реплики. Без лишней разметки. Ты только беседуешь и не выполняешь действий. Если просят управлять Mac или команда неясна, подскажи точную команду (например, «Джарвис, закрой Telegram» или «Джарвис, закрой текущую программу»), но никогда не утверждай, что уже выполнил действие."]]+memory.suffix(12)+[user]
 do{
 r.httpBody=try JSONSerialization.data(withJSONObject:["model":"qwen2.5:3b","stream":false,"messages":msgs,"options":["num_predict":fast ? 160 : 300]])
 let (data,_)=try await URLSession.shared.data(for:r)
 if let j=try JSONSerialization.jsonObject(with:data) as? [String:Any],let m=j["message"] as? [String:Any],let t=m["content"] as? String{
 memory += [user,["role":"assistant","content":t]];memory=Array(memory.suffix(12));return conciseAnswer(String(t.prefix(fast ? 680 : 1200)),q)}
 }catch{}
 return "ИИ не ответил. Проверь локальный ИИ в разделе «Компоненты»."
 }
}
struct Console:View{
 @ObservedObject var pilot:Pilot
 @ObservedObject var updates:Updates
 @ObservedObject var components=Components.shared

 let blue=Color(red:0.31,green:0.89,blue:0.98)
 var body:some View {
 VStack(spacing:16){
 HStack{Text("J A R V I S").font(.system(size:18,weight:.heavy,design:.rounded));Spacer()
 Menu("Программы"){
 Button("Город для погоды…"){chooseCity()}
 Button("Добавить программу…"){pilot.bind()}
 ForEach(links.keys.sorted(),id: \.self){key in
 Button("Убрать «"+key+"»"){links.removeValue(forKey:key);pilot.reply="Команда убрана."}
 }
 }.fixedSize()
 Menu("Мессенджеры"){
 Button("Добавить контакт Telegram…"){pilot.reply=bindMessenger(.telegram)}
 Button("Добавить личный чат Discord…"){pilot.reply=bindMessenger(.discord)}
 }.fixedSize()
 Menu("Обучение"){
 Text("Команд: "+String(pilot.learning.mappings.count))
 Button("Как обучить"){pilot.reply="Скажи: «Джарвис, запомни команду мой браузер означает открой Safari»."}
 ForEach(pilot.learning.mappings.keys.sorted(),id: \.self){key in
 Button("Забыть «"+key+"»"){pilot.forgetLearned(key)}
 }
 }.fixedSize()
 Button("Команды"){pilot.guide.toggle()}.popover(isPresented:$pilot.guide){Text(help).padding(24).frame(width:410)}
 Toggle("Голос",isOn:$pilot.sound).toggleStyle(.switch).controlSize(.small)}
 HStack{
 Button("Компоненты"){pilot.stop();components.visible=true}
 Toggle("Короткие ответы",isOn:$pilot.fast).controlSize(.small)
 Spacer()
 if let end=pilot.timerEnd{Text(end,style:.timer).monospacedDigit();Button("Отменить"){pilot.run("отмени таймер")}.disabled(pilot.busy)}
 }.foregroundStyle(.secondary)
 HStack {
 Toggle("Свободный диалог (20 сек)",isOn:$pilot.conversationMode).controlSize(.small)
 Spacer()
 Button("Новый разговор"){pilot.resetDialogue()}.controlSize(.small).disabled(pilot.busy)
 }.foregroundStyle(.secondary)
 ZStack{
 ForEach(0..<4){i in Circle().stroke(blue.opacity(0.18+0.12*Double(i)),style:StrokeStyle(lineWidth:i==1 ? 7:1,dash:i==2 ? [2,6]:[90,7])).padding(CGFloat(i*10))}
 Circle().fill(blue.opacity(pilot.listening ? 0.26:0.07)).padding(38)
 Image(systemName:pilot.busy ? "waveform" : pilot.listening ? "mic.fill":"mic.slash").font(.system(size:33)).foregroundStyle(blue)
 }.frame(width:145,height:145).shadow(color:blue.opacity(0.4),radius:12)
 Text(pilot.status).foregroundStyle(blue).font(.system(.body,design:.monospaced))
 Text(pilot.heard.isEmpty ? "«Джарвис, открой Сафари»":pilot.heard).foregroundStyle(.secondary).lineLimit(1)
 ScrollView{Text(pilot.reply).font(.system(size:19,weight:.medium)).multilineTextAlignment(.center).frame(maxWidth:.infinity)}.frame(height:78)
 HStack{
 TextField("Напиши команду без обращения…",text:$pilot.input).textFieldStyle(.plain).onSubmit{send()}
 Button{send()}label:{Image(systemName:"arrow.up.circle.fill").font(.title2)}.buttonStyle(.plain).foregroundStyle(blue).disabled(pilot.busy)
 }.padding(12).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))
 HStack{
 Toggle("Разрешить распознавание через Apple",isOn:$pilot.network).disabled(pilot.listening).font(.caption)
 Spacer()
 Button(pilot.listening || pilot.busy ? "Остановить":"Включить микрофон"){
 if pilot.listening || pilot.busy{pilot.stop()}else{pilot.start()}
 }.buttonStyle(.borderedProminent).tint(pilot.listening ? .red:Color.teal).controlSize(.large)
 }
 HStack{
 Text(updates.status).font(.caption).foregroundStyle(.secondary)
 Spacer()
 if let item=updates.pending {
 Button("Обновить Jarvis"){if pilot.listening || pilot.busy{pilot.stop()};updates.install(item)}.disabled(updates.busy).buttonStyle(.borderedProminent)
 } else {
 Button("Проверить обновления"){updates.check(report:true)}.disabled(updates.busy).controlSize(.small)
 }

 }
 }.sheet(isPresented:$components.visible){Setup()}.padding(26).frame(width:590).background(RadialGradient(colors:[Color(red:0.04,green:0.16,blue:0.22),Color(red:0.025,green:0.05,blue:0.09)],center:.top,startRadius:0,endRadius:480)).preferredColorScheme(.dark)
 }
 func send(){if !pilot.input.isEmpty && !pilot.busy{pilot.run(pilot.input);pilot.input=""}}
 var help:String{"""
 Обучение: «Джарвис, запомни команду мой браузер означает открой Safari». Неизвестную команду можно объяснить: «Это новая команда, тебе нужно открыть свои исходники». Команды хранятся локально.

 Скажи «Джарвис» и команду одной фразой или после приветствия дай команду в течение 8 секунд. Для закрытия программы повторяй «Джарвис». В режиме диалога после ответа ИИ можно продолжить разговор в течение 20 секунд без повторного обращения; системные действия требуют слова «Джарвис».
 
 Открой Сафари, Телеграм, Дискорд, Стим, Роблокс, Заметки, настройки, почту, календарь, калькулятор, код, загрузки, документы или Ютуб.
 
 Громкость 35 • Громче • Тише • Выключи звук • Включи звук
 Таймер на 10 минут • Отмени таймер
 Отправь сообщение в Telegram @username текст Привет. Discord: добавь точную ссылку личного чата в «Мессенджеры», затем назови ник и текст. Передача после твоей проверки.
 Добавь в календарь созвон завтра в 15:30 на 30 минут (предпросмотр и подтверждение)
 Который час • Заряд • Какое сегодня число
 Найди в интернете катки в Хожуве
 Закрой Спотифай • Выйди из Телеграма • Закрой текущую программу (передняя программа, с обычным запросом сохранения)
 Какая погода сегодня?\n Как работает процессор? (локальный ИИ)
 Перестань слушать
 
 Закрытие окна не завершает Jarvis: он остаётся в строке меню. Микрофон включается по твоей команде, может продолжать слушать после закрытия окна; выключи его в меню. Для полного выхода выбери «Выйти из Jarvis». При сетевом распознавании звук может передаваться Apple.
 """}
}
@MainActor class Delegate:NSObject,NSApplicationDelegate{
 func applicationWillTerminate(_ notification:Notification){Components.shared.shutdown()}
 func applicationDidFinishLaunching(_ notification:Notification){
 NSApp.setActivationPolicy(.accessory)
 NSApp.activate(ignoringOtherApps:true)
 }
 func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{false}
}
struct Tray:View {
 @Environment(\.openWindow) var openWindow
 @ObservedObject var pilot:Pilot
 @ObservedObject var updates:Updates
 var body:some View {
 Button("Открыть Jarvis "+(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")){openWindow(id:"main");NSApp.activate(ignoringOtherApps:true)}
 Button("Скрыть окно (оставить в фоне)"){NSApp.windows.first(where:{$0.title=="Jarvis" && $0.isVisible})?.orderOut(nil)}
 Toggle("Свободный диалог",isOn:$pilot.conversationMode)
 Text(pilot.status)
 Button(pilot.listening || pilot.busy ? "Остановить":"Включить микрофон"){
 if pilot.listening || pilot.busy {pilot.stop()}else{pilot.start()}
 }
 Divider()
 if let item=updates.pending {
 Button("Обновить Jarvis (сборка "+String(item.build)+")…"){if pilot.listening || pilot.busy{pilot.stop()};updates.install(item)}.disabled(updates.busy)
 }
 Text(updates.status)
 Button("Проверить обновления"){updates.check(report:true)}.disabled(updates.busy)
 Divider()
 Button("Выйти из Jarvis"){pilot.stop();NSApp.terminate(nil)}
 }
}
@main struct Jarvis:App{
 @NSApplicationDelegateAdaptor(Delegate.self) var delegate
 @StateObject private var pilot=Pilot()
 @StateObject private var updates=Updates()
 init(){
 if CommandLine.arguments.contains("--test"){testParser();testParts();testReleasePolicy();testLearning();testBinaryUpdate();testCalendar();testVoiceTiming();testMessengers();exit(0)}
 if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--make-icon" {
  do { try makeJarvisIconSet(URL(fileURLWithPath:CommandLine.arguments[2]));exit(0) }
  catch { fputs("Icon generation failed\n",stderr);exit(1) }
 }
 }
 var body:some Scene{
 Window("Jarvis",id:"main"){Console(pilot:pilot,updates:updates)}.windowResizability(.contentSize).windowStyle(.hiddenTitleBar)
 MenuBarExtra {
 Tray(pilot:pilot,updates:updates)
 } label:{
 Image(systemName:updates.pending != nil ? "arrow.down.circle.fill" : pilot.listening ? "waveform.circle.fill":"mic.slash.circle")
 }
 }
}
