import SwiftUI
import AppKit

func normalized(_ s:String)->String {
 s.lowercased().replacingOccurrences(of:"ё",with:"е").split{!$0.isLetter && !$0.isNumber}.joined(separator:" ")
}

func extra(_ s:String,_ raw:String)->Action? {
 for p in ["открой фильм ","найди фильм ","включи фильм "] where s.hasPrefix(p) {
 let title=String(s.dropFirst(p.count))
 if let r=title.range(of:" на ",options:.backwards){
 return .film(String(title[..<r.lowerBound]),String(title[r.upperBound...]).replacingOccurrences(of:"сайте ",with:""))
 }
 return .search(title+" фильм смотреть")
 }
 if let command=applicationCommand(s,closing:true){return command}
 if s.contains("погод") && applicationCommand(s,closing:false)==nil && !s.hasPrefix("найди") && !s.hasPrefix("почему") {
 return .weather(s)
 }
 if s.contains("на рынке") || s.contains("крипторын") || s.contains("курс биткоина") {return .market(s)}
 return nil
}

// A distinct internal target: never interpreted as an application name.
let currentApplicationTarget = "@frontmost"

func applicationCommand(_ phrase:String,closing:Bool)->Action? {
 let verbs = closing ? [
 "заверши работу","завершить работу","выйди из","выйти из","закрой","закрыть",
 "выключи","выключить","заверши","завершить","останови приложение","закроешь","закрой ка","убери приложение","заверши программу","выруби","закрий","закрий додаток","заверши застосунок","мне бы закрыть","мне нужно закрыть","quit","close"
 ] : ["открой","открыть","запусти","запустить","включи","включить","откроешь","запустишь","открой ка","запусти ка","зайди в","мне бы открыть","мне бы хотелось открыть","мне нужно открыть","покажи приложение","открывай","перекинь меня в","вруби","відкрий","запусти застосунок","open","launch"]
 guard let verb=verbs.sorted(by:{$0.count>$1.count}).first(where:{phrase==$0 || phrase.hasPrefix($0+" ")}) else{return nil}
 var target=String(phrase.dropFirst(verb.count)).trimmingCharacters(in:.whitespaces)
 // Natural Russian voice filler before the app name.
 let filler=["мне ","пожалуйста ","мне пожалуйста ","пожалуйста мне "]
 while let word=filler.first(where:{target.hasPrefix($0)}){target=String(target.dropFirst(word.count))}
 if target.hasSuffix(" пожалуйста"){target=String(target.dropLast(" пожалуйста".count))}
 // These phrases are already handled by the system-command parser.
 if closing && ["звук","микрофон"].contains(target){return nil}
 if target.isEmpty{return .clarify(closing ? "Какую программу закрыть?" : "Какую программу открыть?")}
 let generic=["программу","программа","программы","приложение","приложения","приложении",
 "текущую программу","текущее приложение","текущей программы","текущего приложения",
 "активную программу","активное приложение","активной программы","активного приложения",
 "эту программу","это приложение","этой программы","этого приложения",
 "переднюю программу","переднее приложение","current app","current application"]
 if closing && ["программы","приложения"].contains(target) && ["закрой","закрыть","выключи","выключить","close"].contains(verb){return .clarify("Назови одну программу, которую нужно закрыть.")}
 if generic.contains(target) {
 return closing ? .close(currentApplicationTarget) : .clarify("Какую программу открыть?")
 }
 if closing && ["ее","его","это","текущее","текущую"].contains(target){
 return .clarify("Назови программу, которую нужно закрыть, или скажи «закрой текущую программу».")
 }
 for prefix in ["приложение ","приложения ","программу ","программы ","программа ","застосунок ","додаток ","app ","application "] where target.hasPrefix(prefix) {
 target=String(target.dropFirst(prefix.count))
 break
 }
 if closing && (target.hasPrefix("все ") || target=="все" || target.hasPrefix("всех ") || target.contains(" и ") || target.contains(" затем ") || target.contains(" потом ")){
 return .clarify("Назови одну программу, которую нужно закрыть.")
 }
 if closing && ["окно","вкладку","вкладки","окна"].contains(where:{target==$0 || target.hasPrefix($0+" ")}){
 return .clarify("Уточни название программы. Закрытие окна не завершает работу приложения.")
 }
 return closing ? .close(target) : .open(target)
}

// Stable bundle identifiers for the two Telegram distributions and OpenAI apps.
// Aliases match complete normalized names only; no substring/fuzzy termination.
func appBundleIDs(_ name:String)->[String] {
 let n=normalized(name)
 switch n {
 case "telegram","телеграм","телеграмм","телеграма","телеграмма","телеграме","телега","телегу","телеги","тележка","тележку","телеграмчик","telegramm":
 return ["ru.keepcoder.Telegram","org.telegram.desktop"]
 case "telegram desktop","телеграм десктоп":return ["org.telegram.desktop"]
 case "telegram mac","телеграм мак":return ["ru.keepcoder.Telegram"]
 case "chatgpt","чат gpt","чат джипити","чат джи пи ти","чат гпт","джипити","джипити чат","чат джэпити","чат жпт","gpt","чат джи пи ти мак","чат джипити мак":
 return ["com.openai.chat","com.openai.codex"]
 case "codex","кодекс":return ["com.openai.codex"]
 case "google chrome","chrome","хром","хрома","гугл хром","гугл хрома":return ["com.google.Chrome"]
 case "сафари","сафарик","браузер","safari":return ["com.apple.Safari"]
 case "спотифая","спотифай","споти фай","spotify":return ["com.spotify.client"]
 case "стима","стим","steam":return ["com.valvesoftware.steam"]
 case "дискорда","дискорд","дискордик","discord":return ["com.hnc.Discord"]
 case "вс код","vs code","vscode","visual studio code","код","кода":return ["com.microsoft.VSCode"]
 case "терминал","терминала","терминал мак","terminal":return ["com.apple.Terminal"]
 case "файндер","файндера","finder":return ["com.apple.finder"]
 case "настройки","настроек","system settings":return ["com.apple.systempreferences"]
 case "почта","почту","почты","mail":return ["com.apple.mail"]
 case "календарь","календаря","calendar":return ["com.apple.iCal"]
 case "заметки","заметок","notes":return ["com.apple.Notes"]
 case "музыка","музыку","музыки","music","apple music","эпл мьюзик","эпл мюзик","епл мьюзик","епл мюзик":return ["com.apple.Music"]
 case "калькулятора","калькулятор","calculator":return ["com.apple.calculator"]
 default:return apps[n].map{[$0]} ?? []
 }
}

@MainActor func appURL(_ name:String)->URL? {
 let ws=NSWorkspace.shared,n=normalized(name)
 if let id=links[n]{return ws.urlForApplication(withBundleIdentifier:id)}
 for id in appBundleIDs(n) {
 if let url=ws.urlForApplication(withBundleIdentifier:id){return url}
 }
 let roots=["/Applications","/System/Applications","/System/Applications/Utilities","/Applications/Utilities",fm.homeDirectoryForCurrentUser.path+"/Applications"]
 for root in roots {
 let entries=(try? fm.contentsOfDirectory(at:URL(fileURLWithPath:root),includingPropertiesForKeys:nil,options:.skipsHiddenFiles)) ?? []
 for url in entries where url.pathExtension=="app" {
 if normalized(url.deletingPathExtension().lastPathComponent)==n || normalized(fm.displayName(atPath:url.path))==n {return url}
 }
 }
 return nil
}

@MainActor func closeApp(_ name:String) async ->String {
 let ws=NSWorkspace.shared
 let app:NSRunningApplication
 if name==currentApplicationTarget {
 guard let target=ws.frontmostApplication,target.activationPolicy == .regular,
 target.processIdentifier != ProcessInfo.processInfo.processIdentifier else{
 return "Не определил активную программу. Скажи её название."
 }
 app=target
 }else{
 let n=normalized(name)
 let ids=links[n].map{[$0]} ?? appBundleIDs(n)
 let matches=ws.runningApplications.filter{candidate in
 guard candidate.activationPolicy == .regular,!candidate.isTerminated else{return false}
 if !ids.isEmpty{return candidate.bundleIdentifier.map(ids.contains) ?? false}
 return normalized(candidate.localizedName ?? "")==n ||
 normalized(candidate.bundleURL?.deletingPathExtension().lastPathComponent ?? "")==n
 }
 guard matches.count==1,let target=matches.first else{
 return matches.isEmpty ? "Не нашёл такую запущенную программу. Назови её точнее." : "Открыто несколько подходящих программ. Уточни название, например Telegram Desktop или Telegram Mac."
 }
 app=target
 }
 let protected=["com.apple.finder","com.apple.dock","com.apple.SystemUIServer","com.apple.loginwindow","com.apple.controlcenter"]
 guard !app.isTerminated,app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
 !protected.contains(app.bundleIdentifier ?? "") else{return "Эту программу нужно закрыть через системное меню."}
 // Standard graceful application termination only; macOS/app handles unsaved
 // documents and may ask to save or cancel. Never force-terminate or send keys.
 let title=app.localizedName ?? "программа"
 guard app.terminate() else{return "Программа "+title+" отклонила запрос на выход."}
 for _ in 0..<20 {
 if Task.isCancelled{return "Запросил выход из "+title+". Проверь программу."}
 if app.isTerminated{return "Закрыл "+title+"."}
 try? await Task.sleep(nanoseconds:100000000)
 }
 return "Запросил выход из "+title+". Если есть несохранённые изменения, проверь диалог программы."
}

func address(_ base:String,_ params:[String:String])->URL? {
 var c=URLComponents(string:base)
 c?.queryItems=params.map{URLQueryItem(name:$0.key,value:$0.value)}
 let query=c?.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
 c?.percentEncodedQuery=query
 return c?.url
}
@MainActor func draft(_ nick:String,_ body:String)->String {
 guard !nick.isEmpty,!body.isEmpty,body.count<=4096 else{return "Скажи латинский ник и текст одной фразой или введи их в окне."}
 let a=NSAlert()
 a.messageText="Черновик для @"+nick
 a.informativeText=body+"\n\nСверь ник. Отправка вручную в Telegram."
 a.addButton(withTitle:"Отмена");a.addButton(withTitle:"Открыть черновик")
 NSApp.activate(ignoringOtherApps:true)
 guard a.runModal() == .alertSecondButtonReturn else{return "Отменено."}
 guard let u=address("tg://resolve",["domain":nick,"text":body]),NSWorkspace.shared.open(u) else{return "Не удалось открыть Telegram."}
 return "Проверь чат и текст в Telegram."
}

func fetch<T:Decodable>(_ url:URL?,_ type:T.Type) async throws ->T {
 guard let url=url else{throw URLError(.badURL)}
 let (data,response)=try await URLSession.shared.data(for:URLRequest(url:url,timeoutInterval:8))
 guard (response as? HTTPURLResponse)?.statusCode==200 else{throw URLError(.badServerResponse)}
 return try JSONDecoder().decode(type,from:data)
}
struct Locations:Decodable {
 struct City:Decodable{let name:String,latitude:Double,longitude:Double}
 let results:[City]?
}
struct Forecast:Decodable {
 struct Now:Decodable{let temperature_2m:Double,apparent_temperature:Double,weather_code:Int}
 struct Day:Decodable{let temperature_2m_min,temperature_2m_max:[Double];let precipitation_probability_max:[Int?]}
 let current:Now,daily:Day
}
func weather(_ phrase:String) async ->String {
 var city=UserDefaults.standard.string(forKey:"city") ?? "Хожув"
 if let r=phrase.range(of:" в ",options:.backwards){
 city=String(phrase[r.upperBound...]).split(separator:" ").filter{!["сегодня","сейчас","завтра","будет","погода"].contains($0)}.joined(separator:" ")
 }
 let names=["киев":"Kyiv","варшава":"Warsaw","хожув":"Chorzów","хожуве":"Chorzów","катовице":"Katowice","катовица":"Katowice","катовицах":"Katowice","киеве":"Kyiv","варшаве":"Warsaw"]
 do{
 let places=try await fetch(address("https://geocoding-api.open-meteo.com/v1/search",["name":names[normalized(city)] ?? city,"count":"1","language":"ru"]),Locations.self)
 guard let c=places.results?.first else{return "Не нашёл город. Укажи название в начальной форме."}
 let f=try await fetch(address("https://api.open-meteo.com/v1/forecast",["latitude":String(c.latitude),"longitude":String(c.longitude),"timezone":"auto","current":"temperature_2m,apparent_temperature,weather_code","daily":"temperature_2m_min,temperature_2m_max,precipitation_probability_max","forecast_days":"2"]),Forecast.self)
 let i=phrase.contains("завтра") ? 1:0
 let d=f.daily
 guard d.temperature_2m_min.count>i,d.temperature_2m_max.count>i,d.precipitation_probability_max.count>i else{throw URLError(.cannotParseResponse)}
 var reply=c.name+". "
 if i==0 {
 let n=f.current
 let sky:String
 switch n.weather_code {
 case 0:sky="ясно"
 case 1...3:sky="облачно"
 case 45,48:sky="туман"
 case 71...77,85,86:sky="снег"
 case 95...99:sky="гроза"
 default:sky="осадки"
 }
 reply+="Сейчас \(sky), \(Int(n.temperature_2m.rounded()))°, ощущается как \(Int(n.apparent_temperature.rounded()))°. "
 }
 reply+=(i==1 ? "Завтра":"Сегодня")+" от \(Int(d.temperature_2m_min[i].rounded())) до \(Int(d.temperature_2m_max[i].rounded()))°."
 if let chance=d.precipitation_probability_max[i]{reply+=" Вероятность осадков \(chance)%."}
 return reply
 }catch{return "Не удалось получить прогноз Open-Meteo. Проверь интернет."}
}
func quotes() async ->String {
 do {
 let data=try await fetch(address("https://api.coingecko.com/api/v3/simple/price",["ids":"bitcoin,ethereum","vs_currencies":"usd","include_24hr_change":"true","include_last_updated_at":"true"]),[String:[String:Double]].self)
 var rows=[String]()
 for (key,name) in [("bitcoin","Биткоин"),("ethereum","Эфир")] {
 if let q=data[key],let price=q["usd"],let change=q["usd_24h_change"],let t=q["last_updated_at"],abs(Date().timeIntervalSince1970-t)<1800 {
 rows.append(name+String(format:" %.2f USD, за сутки %+.2f%%.",price,change))
 }
 }
 if !rows.isEmpty{return "По данным CoinGecko. "+rows.joined(separator:" ")}
 }catch{}
 return "Свежие котировки CoinGecko недоступны."
}

