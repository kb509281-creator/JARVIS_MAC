import SwiftUI
import AppKit

func normalized(_ s:String)->String {
 s.lowercased().replacingOccurrences(of:"ё",with:"е").split{!$0.isLetter && !$0.isNumber}.joined(separator:" ")
}

func extra(_ s:String,_ raw:String)->Action? {
 if s.hasPrefix("напиши в телеграм") || s.hasPrefix("напиши в telegram") {
 let pattern = #"(?i)напиши\s+в\s+(?:телеграмм?е?|telegram)[\s,:]+@?([a-z0-9_]+)[\s,:]+(?:текст[\s,:]+)?(.+)"#
 if let re=try? NSRegularExpression(pattern:pattern),let m=re.firstMatch(in:raw,range:NSRange(raw.startIndex...,in:raw)),let i=Range(m.range(at:1),in:raw),let j=Range(m.range(at:2),in:raw){
 return .message(String(raw[i]),String(raw[j]))
 }
 return .message("","")
 }
 for p in ["открой фильм ","найди фильм ","включи фильм "] where s.hasPrefix(p) {
 let title=String(s.dropFirst(p.count))
 if let r=title.range(of:" на ",options:.backwards){
 return .film(String(title[..<r.lowerBound]),String(title[r.upperBound...]).replacingOccurrences(of:"сайте ",with:""))
 }
 return .search(title+" фильм смотреть")
 }
 for p in ["закрой ","заверши работу ","заверши ","выйди из "] where s.hasPrefix(p){
 return .close(String(s.dropFirst(p.count)))
 }
 if s.contains("погод") && !s.hasPrefix("открой") && !s.hasPrefix("запусти") && !s.hasPrefix("найди") && !s.hasPrefix("почему") {
 return .weather(s)
 }
 if s.contains("на рынке") || s.contains("крипторын") || s.contains("курс биткоина") {return .market(s)}
 return nil
}

@MainActor func appURL(_ name:String)->URL? {
 let ws=NSWorkspace.shared
 if let id=links[name] ?? apps[name],let url=ws.urlForApplication(withBundleIdentifier:id){return url}
 let roots=["/Applications","/System/Applications","/System/Applications/Utilities","/Applications/Utilities",fm.homeDirectoryForCurrentUser.path+"/Applications"]
 for root in roots {
 let entries=(try? fm.contentsOfDirectory(at:URL(fileURLWithPath:root),includingPropertiesForKeys:nil,options:.skipsHiddenFiles)) ?? []
 for url in entries where url.pathExtension=="app" {
 if normalized(url.deletingPathExtension().lastPathComponent)==name || normalized(fm.displayName(atPath:url.path))==name {return url}
 }
 }
 return nil
}

@MainActor func closeApp(_ name:String) async ->String {
 let id=appURL(name).flatMap{Bundle(url:$0)?.bundleIdentifier}
 let matches=NSWorkspace.shared.runningApplications.filter{app in
 guard app.activationPolicy == .regular else{return false}
 if let id=id{return app.bundleIdentifier==id}
 return normalized(app.localizedName ?? "")==name
 }
 guard matches.count==1,let app=matches.first else{return matches.isEmpty ? "Не нашёл такую запущенную программу." : "Открыто несколько копий. Уточни программу."}
 guard app.bundleIdentifier != "com.apple.finder",app.processIdentifier != ProcessInfo.processInfo.processIdentifier else{return "Используй системное меню."}
 guard app.terminate() else{return "Программа отклонила запрос на выход."}
 for _ in 0..<20 {
 if app.isTerminated{return "Готово."}
 try? await Task.sleep(nanoseconds:100000000)
 }
 return "Запросил выход. Проверь, нужно ли сохранить изменения."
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
 let names=["хожув":"Chorzów","хожуве":"Chorzów","катовице":"Katowice","киеве":"Kyiv","варшаве":"Warsaw"]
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
