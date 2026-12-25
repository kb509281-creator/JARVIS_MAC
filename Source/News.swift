import Foundation

struct NewsItem:Equatable {let title:String;let url:URL;let date:Date}
final class NewsRSS:NSObject,XMLParserDelegate {
    private var title="",link="",date="",field="",inside=false
    private(set) var rows:[NewsItem]=[]
    private let formatter:DateFormatter={
        let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.dateFormat="EEE, dd MMM yyyy HH:mm:ss Z";return f
    }()
    func parser(_ parser:XMLParser,didStartElement elementName:String,namespaceURI:String?,qualifiedName:String?,attributes:[String:String]){
        if elementName=="item"{inside=true;title="";link="";date=""}
        if inside{field=elementName}
    }
    func parser(_ parser:XMLParser,foundCharacters string:String){
        guard inside else{return}
        switch field{case "title":title+=string;case "link":link+=string;case "pubDate":date+=string;default:break}
    }
    func parser(_ parser:XMLParser,foundCDATA CDATABlock:Data){if let s=String(data:CDATABlock,encoding:.utf8){self.parser(parser,foundCharacters:s)}}
    func parser(_ parser:XMLParser,didEndElement elementName:String,namespaceURI:String?,qualifiedName:String?){
        if elementName=="item"{
            if let date=formatter.date(from:date.trimmingCharacters(in:.whitespacesAndNewlines)),
               let url=URL(string:link.trimmingCharacters(in:.whitespacesAndNewlines)),url.scheme=="https",
               ["www.pravda.com.ua","pravda.com.ua"].contains(url.host ?? ""),title.count>=5,rows.count<80{
                rows.append(NewsItem(title:String(title.trimmingCharacters(in:.whitespacesAndNewlines).prefix(250)),url:url,date:date))
            }
            inside=false
        }
        field=""
    }
}
func parseNews(_ data:Data,now:Date=Date(),calendar:Calendar?=nil)->[NewsItem]{
    guard data.count<=1_000_000 else{return []}
    let delegate=NewsRSS(),parser=XMLParser(data:data);parser.shouldResolveExternalEntities=false;parser.delegate=delegate
    guard parser.parse() else{return []}
    var c=calendar ?? Calendar(identifier:.gregorian)
    if calendar==nil{c.timeZone=TimeZone(identifier:"Europe/Kyiv") ?? .current}
    // Avoid detailed incident/weapon/casualty headlines; ordinary policy/social/economy
    // headlines are available for the local summary.
    let sensitive=["загину","поранен","постраждал","обстріл","обстрел","атак","удар","ракет","дрон","вибух","взрыв","терорист","теракт","збро","оружи","вбив","убий","жертв","погиб","убит"]
    var seen=Set<URL>()
    return delegate.rows.filter{ item in c.isDate(item.date,inSameDayAs:now) && item.date<=now.addingTimeInterval(300) &&
        !sensitive.contains(where:{item.title.lowercased().contains($0)}) && seen.insert(item.url).inserted
    }.sorted{$0.date>$1.date}
}
func fetchTodayNews() async throws->[NewsItem]{
    let url=URL(string:"https://www.pravda.com.ua/rss/view_news/")!
    let (data,response)=try await URLSession.shared.data(for:URLRequest(url:url,timeoutInterval:10))
    guard (response as? HTTPURLResponse)?.statusCode==200,response.url?.host=="www.pravda.com.ua" else{throw Fault("Новостная лента недоступна.")}
    return Array(parseNews(data).prefix(6))
}
func newsIntent(_ n:String)->Action?{
    guard !n.hasPrefix("не "),!n.hasPrefix("как "),!n.hasPrefix("что такое") else{return nil}
    if n.contains("новост") && ["сегодня","сейчас","какие","расскажи","что в","что там","свеж","последн","украин"].contains(where:{n.contains($0)}){return .todayNews}
    return nil
}
func testNews(){
    let now=Date(timeIntervalSince1970:1798200000)
    var c=Calendar(identifier:.gregorian);c.timeZone=TimeZone(secondsFromGMT:0)!
    let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.timeZone=c.timeZone;f.dateFormat="EEE, dd MMM yyyy HH:mm:ss Z"
    let date=f.string(from:now)
    let xml="<rss><channel><item><title>Парламент ухвалив новий закон</title><link>https://www.pravda.com.ua/news/1/</link><pubDate>"+date+"</pubDate></item><item><title>Дані з чужого сайту</title><link>https://evil.example/x</link><pubDate>"+date+"</pubDate></item><item><title>Масована атака</title><link>https://www.pravda.com.ua/news/2/</link><pubDate>"+date+"</pubDate></item></channel></rss>"
    let items=parseNews(Data(xml.utf8),now:now,calendar:c)
    precondition(items.count==1 && items[0].url.host=="www.pravda.com.ua")
    precondition(parse("Джарвис какие сегодня новости в Украине",voice:true) == .todayNews)
    print("PASS dated official RSS parsing, source allow-list and safety filters")
}
