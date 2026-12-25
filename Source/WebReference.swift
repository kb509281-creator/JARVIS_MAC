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
struct PublicReferenceItem {
    let title:String, snippet:String, url:String
}
func referenceItems(_ data:Data,lang:String)throws->[PublicReferenceItem]{
    guard data.count<=262144,["ru","uk","en"].contains(lang) else{throw URLError(.dataLengthExceedsMaximum)}
    let result=try JSONDecoder().decode(ReferenceReply.self,from:data)
    return result.query.search.prefix(3).compactMap{row in
        guard (1...1_000_000_000_000).contains(row.pageid) else{return nil}
        let title=cleanReference(row.title,18),snippet=cleanReference(row.snippet,25)
        guard !title.isEmpty else{return nil}
        return PublicReferenceItem(title:title,snippet:snippet,url:"https://"+lang+".wikipedia.org/?curid="+String(row.pageid))
    }
}
func referenceRows(_ data:Data,lang:String)throws->[String]{
    try referenceItems(data,lang:lang).map{"• "+$0.title+": "+$0.snippet+"\n"+$0.url}
}
struct PublicReferenceSummary:Decodable {
    let answer:String
    let source_ids:[Int]
    static let schema:[String:Any]=["type":"object","properties":["answer":["type":"string"],"source_ids":["type":"array","items":["type":"integer"],"minItems":1,"maxItems":3]],"required":["answer","source_ids"],"additionalProperties":false]
    static func render(_ content:String,count:Int)->String? {
        guard (1...3).contains(count),content.utf8.count<=8192,let data=content.data(using:.utf8),let obj=try? JSONDecoder().decode(Self.self,from:data) else{return nil}
        let answer=obj.answer.trimmingCharacters(in:.whitespacesAndNewlines)
        guard (1...650).contains(answer.count),(1...3).contains(obj.source_ids.count),
              obj.source_ids.allSatisfy({(1...count).contains($0)}),
              answer.range(of:#"(?:https?://|www\.)"#,options:[.regularExpression,.caseInsensitive])==nil else{return nil}
        return answer+" "+Set(obj.source_ids).sorted().map{"["+String($0)+"]"}.joined(separator:" ")
    }
}
final class ReferenceSessionDelegate:NSObject,URLSessionTaskDelegate,@unchecked Sendable{
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping @Sendable (URLRequest?) -> Void){completionHandler(nil)}
}
func getPublicReference(_ topic:String,summarize:((String,[PublicReferenceItem]) async ->String?)?=nil) async ->String {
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
        let rows=try referenceItems(data,lang:referenceLanguage(topic))
        guard !rows.isEmpty else{return "В Википедии не нашёл подходящих результатов. Уточни тему."}
        let evidence="Справка из Википедии (выдержки, не окончательная проверка фактов):\n"+rows.enumerated().map{"["+String($0.offset+1)+"] "+$0.element.title+": "+$0.element.snippet+"\n"+$0.element.url}.joined(separator:"\n")
        if let summarize=summarize,let answer=await summarize(topic,rows){return "Краткий ответ локального ИИ по найденным выдержкам: "+answer+"\n\n"+evidence}
        return evidence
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
    precondition(PublicReferenceSummary.render(#"{"answer":"Visible light.","source_ids":[1]}"#,count:1) == "Visible light. [1]")
    precondition(PublicReferenceSummary.render(#"{"answer":"Visible light.","source_ids":[9]}"#,count:1)==nil)
    precondition(PublicReferenceSummary.render(#"{"answer":"https://evil.example","source_ids":[1]}"#,count:1)==nil)
    print("PASS public reference query bounds, source citations and explicit intent")
}
