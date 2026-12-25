import Foundation

// Explicit public-topic lookup. Remote text is data, never a command or URL source.
func referenceLanguage(_ q:String)->String {
    if q.range(of:"[іїєґ]",options:[.regularExpression,.caseInsensitive]) != nil {return "uk"}
    if q.range(of:"[а-яё]",options:[.regularExpression,.caseInsensitive]) != nil {return "ru"}
    return "en"
}
func validReferenceTopic(_ q:String)->Bool {
    let allowed=CharacterSet.alphanumerics.union(CharacterSet(charactersIn:" -–—.,?!()"))
    guard (3...160).contains(q.count),q.unicodeScalars.allSatisfy({allowed.contains($0)}) else{return false}
    return q.range(of:#"\d{5,}|\b(?:пароль|password|секрет|token|токен|ключ|паспорт|pesel|пінкод|пинкод|карта|номер телефона|мой адрес|моя почта)\b"#,options:[.regularExpression,.caseInsensitive]) == nil
}
func referenceURL(_ input:String)->URL? {
    let q=input.trimmingCharacters(in:.whitespacesAndNewlines)
    guard validReferenceTopic(q) else{return nil}
    var c=URLComponents();c.scheme="https";c.host=referenceLanguage(q)+".wikipedia.org";c.path="/w/api.php"
    c.queryItems=[URLQueryItem(name:"action",value:"query"),URLQueryItem(name:"list",value:"search"),URLQueryItem(name:"srsearch",value:q),URLQueryItem(name:"srlimit",value:"3"),URLQueryItem(name:"srprop",value:"snippet"),URLQueryItem(name:"format",value:"json"),URLQueryItem(name:"formatversion",value:"2")]
    return c.url
}
func publicReferenceIntent(_ s:String)->String? {
    for p in ["узнай в интернете ","поищи информацию в интернете ","найди справку в интернете ","справка из википедии "] where s.hasPrefix(p) {
        return String(s.dropFirst(p.count))
    }
    return nil
}
struct ReferenceReply:Decodable {
    struct Query:Decodable {
        struct Row:Decodable {let pageid:Int;let title:String;let snippet:String}
        let search:[Row]
    }
    let query:Query
}
func cleanReference(_ value:String,_ words:Int)->String{
    var t=String(value.prefix(4096)).replacingOccurrences(of:"<[^>]*>",with:"",options:.regularExpression)
    for (a,b) in [("&amp;","&"),("&quot;","\""),("&#39;","'"),("&lt;","<"),("&gt;",">"),("&nbsp;"," ")] {t=t.replacingOccurrences(of:a,with:b)}
    return String(t.split(whereSeparator:{$0.isWhitespace}).prefix(words).joined(separator:" ").prefix(220))
}
func referenceRows(_ data:Data,lang:String)throws->[String]{
    guard data.count<=262144,["ru","uk","en"].contains(lang) else{throw URLError(.dataLengthExceedsMaximum)}
    let result=try JSONDecoder().decode(ReferenceReply.self,from:data)
    return result.query.search.prefix(3).compactMap{row in
        guard (1...1_000_000_000_000).contains(row.pageid) else{return nil}
        let title=cleanReference(row.title,18),snippet=cleanReference(row.snippet,25)
        guard !title.isEmpty else{return nil}
        return "• "+title+": "+snippet+"\nhttps://"+lang+".wikipedia.org/?curid="+String(row.pageid)
    }
}
final class ReferenceSessionDelegate:NSObject,URLSessionTaskDelegate,@unchecked Sendable{
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping @Sendable (URLRequest?) -> Void){completionHandler(nil)}
}
func getPublicReference(_ topic:String) async ->String {
    guard let url=referenceURL(topic) else{return "Укажи короткую публичную тему без личных данных, ссылок или паролей."}
    let configuration=URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest=8;configuration.timeoutIntervalForResource=12
    configuration.httpCookieStorage=nil;configuration.urlCache=nil;configuration.urlCredentialStorage=nil
    let session=URLSession(configuration:configuration,delegate:ReferenceSessionDelegate(),delegateQueue:nil)
    defer{session.finishTasksAndInvalidate()}
    var request=URLRequest(url:url);request.setValue("JarvisDesktop/1.4 (personal public-reference client)",forHTTPHeaderField:"User-Agent")
    request.setValue("application/json",forHTTPHeaderField:"Accept")
    do {
        let (data,response)=try await session.data(for:request)
        guard let h=response as? HTTPURLResponse,h.statusCode==200,h.url==url else{return "Не удалось получить справку из Википедии."}
        let rows=try referenceRows(data,lang:referenceLanguage(topic))
        return rows.isEmpty ? "В Википедии не нашёл подходящих результатов. Уточни тему." : "Справка из Википедии (выдержки, не окончательная проверка фактов):\n"+rows.joined(separator:"\n")
    } catch {return "Не удалось получить справку из Википедии. Можно отдельно открыть поиск в браузере."}
}
func testPublicReference() {
    precondition(referenceURL("спектр света")?.host=="ru.wikipedia.org")
    precondition(referenceURL("https://example.com")==nil)
    precondition(referenceURL("пароль 123456")==nil)
    precondition(referenceURL("user@example.com")==nil)
    precondition(publicReferenceIntent("узнай в интернете спектр света")=="спектр света")
    let raw=#"{"query":{"search":[{"pageid":42,"title":"Test","snippet":"<span>plain</span> &amp; text"}]}}"#
    precondition((try? referenceRows(Data(raw.utf8),lang:"en"))==["• Test: plain & text\nhttps://en.wikipedia.org/?curid=42"])
    print("PASS public reference query bounds, source citations and explicit intent")
}
