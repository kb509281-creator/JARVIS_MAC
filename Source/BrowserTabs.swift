import Foundation
import AppKit

struct BrowserSite {
    let name:String, url:String, hosts:[String]
}
let browserSites:[String:BrowserSite]=[
    "youtube":.init(name:"YouTube",url:"https://www.youtube.com/",hosts:["youtube.com","www.youtube.com","m.youtube.com","youtu.be"]),
    "google":.init(name:"Google",url:"https://www.google.com/",hosts:["google.com","www.google.com","google.pl","www.google.pl"]),
    "github":.init(name:"GitHub",url:"https://github.com/",hosts:["github.com","www.github.com"]),
    "chatgpt":.init(name:"ChatGPT",url:"https://chatgpt.com/",hosts:["chatgpt.com","www.chatgpt.com"]),
    "docs":.init(name:"Google Docs",url:"https://docs.google.com/",hosts:["docs.google.com","drive.google.com"]),
    "goit":.init(name:"GoIT",url:"https://edu.goit.global/",hosts:["edu.goit.global","www.edu.goit.global"]),
    "netflix":.init(name:"Netflix",url:"https://www.netflix.com/",hosts:["netflix.com","www.netflix.com"])
]
func browserSite(_ body:String)->String?{
    let n=normalized(body),words=Set(n.split(separator:" ").map(String.init))
    let aliases:[String:[String]]=["youtube":["youtube","ютуб","ютюб","ютуба","ютюба"],"google":["google","гугл","гугла"],"github":["github","гитхаб","гитхаба"],"chatgpt":["chatgpt","чат джипити","чат гпт"],"netflix":["netflix","нетфликс","нетфликса"],"docs":["google docs","гугл докс","гугл документы","мои документы"],"goit":["goit","гоит","го айти","го ай ти"]]
    let hits=aliases.filter{_,a in a.contains{v in v.contains(" ") ? n.contains(v):words.contains(v)}}.map(\.key)
    if hits.contains("docs"){return "docs"}
    return hits.count==1 ? hits[0]:nil
}
func browserIntent(_ n:String,raw:String?=nil)->Action?{
    if n.hasPrefix("не ") || explicitInformationQuestion(n) || [" и закрой "," и открой "," затем "," потом "].contains(where:n.contains){return nil}
    let close=["закрой","закрыть","убери","закрывай","заверши","закрий","close"]
    let activate=["переключись на","переключи меня на","перейди на","покажи","вернись на","перейди до","перемкнись на","switch to","activate"]
    let open=["открой","открыть","запусти","перейди","откроешь","создай новую вкладку","новая вкладка","відкрий","open new tab","open a new tab"]
    let closing=close.contains(where:{n==$0||n.hasPrefix($0+" ")})
    let switching=activate.contains(where:{n==$0||n.hasPrefix($0+" ")})
    if (closing || switching) && (n.contains("вкладк") || n.contains("таб ") || n.contains("tab ")) {
        if n.contains(" и ") || n.contains(" та ") || n.contains(" and ") || n.contains("все вкладки") || n.contains("усі вкладки"){return .clarify("Назови одну конкретную вкладку.")}
        func route(_ key:String)->Action{closing ? .closeBrowserTab(key):.activateBrowserTab(key)}
        let ordinals=["первую":1,"первая":1,"вторую":2,"вторая":2,"третью":3,"третья":3,"четвертую":4,"четвертая":4,"пятую":5,"пятая":5,"шестую":6,"седьмую":7,"восьмую":8,"девятую":9,"десятую":10]
        let words=n.split(separator:" ").map(String.init)
        var ordinal=words.compactMap{ordinals[$0]}.first
        if ordinal==nil,let i=words.firstIndex(of:"номер"),i+1<words.count{ordinal=Int(words[i+1])}
        let site=browserSite(n)
        if let number=ordinal,(1...100).contains(number){return route("index:"+String(number)+":"+(site ?? ""))}
        if n.contains("последн") || n.contains("которую ты открыл") || n.contains("которую открыл"){return route(site.map{"last:"+$0} ?? "last")}
        if let site=site{return route(site)}
        if n.contains("текущ") || n.contains("активн") || n.contains("эту вкладк") || n.contains("current tab"){return route("current")}
        let ignored=Set(["закрой","закрыть","убери","закрывай","заверши","закрий","close","переключись","переключи","меня","перейди","покажи","вернись","перемкнись","switch","to","activate","до","на","tab","вкладку","вкладка","вкладке","мне","там","с","в","сафари","safari","пожалуйста","сайта","сайт","которую","который"])
        let title=words.filter{!ignored.contains($0)}.joined(separator:" ")
        if title.count>=3,title.count<=100{return route("title:"+title)}
        return .clarify("Какую вкладку Safari закрыть? Назови сайт, заголовок или номер вкладки.")
    }
    if open.contains(where:{n==$0||n.hasPrefix($0+" ")}),(n.contains("вкладк") || n.contains("new tab") || n.contains("в safari") || n.contains("в сафари") || n.contains("в браузере")),let raw=raw,let r=raw.range(of:#"https?://[^\s]+"#,options:.regularExpression){
        let entered=String(raw[r]).trimmingCharacters(in:CharacterSet(charactersIn:"!?,;"))
        guard validBrowserURL(entered) != nil else{return .clarify("Укажи корректный HTTP(S)-адрес без логина и пароля.")}
        return .openBrowserQuery(entered)
    }
    if open.contains(where:{n==$0||n.hasPrefix($0+" ")}),let site=browserSite(n),
       n.contains("safari") || n.contains("сафари") || n.contains("вкладк") || n.contains("в браузере"){
        return .openBrowserTab(site)
    }
    if open.contains(where:{n==$0||n.hasPrefix($0+" ")}),(n.contains("новую вкладку") || n.hasPrefix("новая вкладка") || n.contains("new tab") || n.contains("в safari") || n.contains("в сафари") || n.contains("в браузере")){
        if let raw=raw,let r=raw.range(of:#"https?://[^\s]+"#,options:.regularExpression){
            let address=String(raw[r]).trimmingCharacters(in:CharacterSet(charactersIn:"!?,;"))
            if validBrowserURL(address) != nil{return .openBrowserQuery(address)}
        }
        if n.contains("новую вкладку") || n.hasPrefix("новая вкладка") || n.contains("new tab"){return .clarify("Укажи название известного сайта или точный HTTP(S)-адрес.")}
        let query=n.split(separator:" ").map(String.init).filter{!["открой","открыть","запусти","перейди","откроешь","мне","пожалуйста","сайт","в","сафари","safari","браузере","вкладку"].contains($0)}.joined(separator:" ")
        if !query.isEmpty,query.count<=180{return .openBrowserQuery(query)}
    }
    return nil
}
func validBrowserURL(_ text:String)->URL?{
    guard let c=URLComponents(string:text),["https","http"].contains(c.scheme?.lowercased() ?? ""),c.user==nil,c.password==nil,let host=c.host,!host.isEmpty else{return nil}
    return c.url
}
struct BrowserTabRecord:Codable {let site:String;let windowID:Int;let index:Int;let url:String}
func browserHostMatches(_ url:String,_ site:BrowserSite)->Bool{
    guard let u=URLComponents(string:url),["https","http"].contains(u.scheme?.lowercased() ?? ""),u.user==nil,u.password==nil,let host=u.host?.lowercased() else{return false}
    return site.hosts.contains(host)
}
let safariOpenScript="""
on run argv
    set targetURL to item 1 of argv
    tell application id "com.apple.Safari"
        activate
        if (count of windows) is 0 then
            make new document with properties {URL:targetURL}
            set w to front window
        else
            set w to front window
            tell w
                set createdTab to make new tab at end of tabs with properties {URL:targetURL}
                set current tab to createdTab
            end tell
        end if
        return ((id of w) as text) & "|" & ((index of current tab of w) as text)
    end tell
end run
"""
let safariCloseScript="""
on matchesSite(u, hostList)
    if u is missing value then return false
    repeat with h in hostList
        set hText to h as text
        repeat with p in {"https://", "http://"}
            set base to (p as text) & hText
            if u is base or u starts with (base & "/") or u starts with (base & "?") then return true
        end repeat
    end repeat
    return false
end matchesSite
on run argv
    set trackWindow to item 1 of argv as integer
    set trackURL to item 2 of argv
    set targetTitle to item 3 of argv
    set ordinal to item 4 of argv as integer
    set operation to item 5 of argv
    if operation is not "close" and operation is not "activate" then return "UNSUPPORTED"
    set hostList to items 6 thru -1 of argv
    tell application id "com.apple.Safari"
        if (count of windows) is 0 then return "NOT_FOUND"
        if ordinal is not 0 then
            set w to front window
            if ordinal = -1 then set ordinal to index of current tab of w
            if ordinal < 1 or ordinal > (count of tabs of w) then return "NOT_FOUND"
            set t to tab ordinal of w
            if (item 1 of hostList) is not "" and not my matchesSite(URL of t, hostList) then return "CHANGED"
            if targetTitle is not "" and (name of t does not contain targetTitle) then return "CHANGED"
            if operation is "activate" then
                set current tab of w to t
                set index of w to 1
                activate
                return "OK"
            end if
            if (count tabs of w) is 1 then
                tell w to make new tab at end of tabs with properties {URL:"about:blank"}
            end if
            close t
            return "OK"
        end if
        set matches to {}
        set scopedMatches to {}
        set exactMatches to {}
        repeat with w in windows
            set winID to id of w
            repeat with t in tabs of w
                set tabURL to URL of t
                if ((item 1 of hostList) is not "" and my matchesSite(tabURL, hostList)) or (targetTitle is not "" and name of t contains targetTitle) then
                    set entry to {winID, index of t}
                    set end of matches to entry
                    if winID = trackWindow then
                        set end of scopedMatches to entry
                        if tabURL is trackURL then set end of exactMatches to entry
                    end if
                end if
            end repeat
        end repeat
        set selectedEntry to missing value
        if trackWindow is not 0 then
            -- "Last opened by Jarvis" is the recorded exact URL, not a random tab on the same host.
            if (count of exactMatches) is 1 then
                set selectedEntry to item 1 of exactMatches
            else if (count of exactMatches) > 1 then
                return "AMBIGUOUS"
            else if (count of scopedMatches) > 0 then
                return "CHANGED"
            else
                return "NOT_FOUND"
            end if
        else
            if (count of matches) is 1 then
                set selectedEntry to item 1 of matches
            else if (count of matches) > 1 then
                return "AMBIGUOUS"
            else
                return "NOT_FOUND"
            end if
        end if
        set selectedWindow to item 1 of selectedEntry
        set selectedIndex to item 2 of selectedEntry
        set targetTab to tab selectedIndex of window id selectedWindow
        if (item 1 of hostList) is not "" and not my matchesSite(URL of targetTab, hostList) then return "CHANGED"
        if targetTitle is not "" and name of targetTab does not contain targetTitle then return "CHANGED"
        if operation is "activate" then
            set current tab of window id selectedWindow to targetTab
            set index of window id selectedWindow to 1
            activate
            return "OK"
        end if
        if (count tabs of window id selectedWindow) is 1 then
            -- Do not close the whole Safari window as a side effect.
            tell window id selectedWindow to make new tab at end of tabs with properties {URL:"about:blank"}
        end if
        close targetTab
        return "OK"
    end tell
end run
"""
@MainActor func openSafariTab(_ key:String) async ->String {
    guard let site=browserSites[key] else{return "Уточни сайт."}
    return await openSafariSite(site,key:key)
}
@MainActor func openSafariQuery(_ q:String) async ->String{
    if let url=validBrowserURL(q),let host=url.host {return await openSafariSite(.init(name:host,url:url.absoluteString,hosts:[host]),key:"custom")}
    guard let url=address("https://www.google.com/search",["q":q]) else{return "Уточни поисковый запрос."}
    return await openSafariSite(.init(name:"поиск "+q,url:url.absoluteString,hosts:["www.google.com"]),key:"google")
}
@MainActor func openSafariSite(_ site:BrowserSite,key:String) async ->String{
    let result=await Task.detached{readTool("/usr/bin/osascript",["-e",safariOpenScript,site.url])}.value
    let parts=result.split(separator:"|")
    if parts.count==2,let w=Int(parts[0]),let i=Int(parts[1]),w != 0,i>0 {
        let rec=BrowserTabRecord(site:key,windowID:w,index:i,url:site.url)
        if let data=try? JSONEncoder().encode(rec){UserDefaults.standard.set(data,forKey:"jarvis.lastSafariTab");UserDefaults.standard.set(data,forKey:"jarvis.safariTab."+key)}
        return "Открыл вкладку "+site.name+" в Safari."
    }
    if let app=NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.Safari"),let url=URL(string:site.url) {
        let opened:Bool=await withCheckedContinuation{c in NSWorkspace.shared.open([url],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration()){result,_ in c.resume(returning:result != nil)}}
        if opened{return "Открываю "+site.name+" в Safari. Для точного управления вкладками разреши Jarvis автоматизацию Safari в macOS."}
    }
    return "Не удалось открыть Safari."
}
@MainActor func closeSafariTab(_ target:String) async ->String{return await operateSafariTab(target,closing:true)}
@MainActor func activateSafariTab(_ target:String) async ->String{return await operateSafariTab(target,closing:false)}
@MainActor private func operateSafariTab(_ target:String,closing:Bool) async ->String{
    guard !NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.Safari").isEmpty else{return "Safari не запущен."}
    let parts=target.split(separator:":",omittingEmptySubsequences:false).map(String.init)
    let isLast=parts.first=="last"
    let recordKey=isLast ? "jarvis.lastSafariTab":"jarvis.safariTab."+target
    let record=isLast ? UserDefaults.standard.data(forKey:recordKey).flatMap{try? JSONDecoder().decode(BrowserTabRecord.self,from:$0)}:nil
    if isLast && record==nil{return "Не нашёл вкладку, которую я открывал последней. Назови сайт или номер."}
    let key:String?=isLast ? (parts.count>1 ? parts[1]:record?.site):parts.first=="index" ? (parts.count>2 && !parts[2].isEmpty ? parts[2]:nil):browserSites[target] != nil ? target:nil
    let title=parts.first=="title" && parts.count==2 ? parts[1]:""
    let ordinal=parts.first=="index" && parts.count>=2 ? (Int(parts[1]) ?? 0):target=="current" ? -1:0
    if isLast,let explicit=key,record?.site != explicit,record != nil{return "Последняя открытая мной вкладка относится к другому сайту."}
    var site=key.flatMap{browserSites[$0]}
    if isLast,key=="custom",let record=record,let url=validBrowserURL(record.url),let host=url.host{site=BrowserSite(name:host,url:record.url,hosts:[host])}
    guard site != nil || !title.isEmpty || ordinal != 0 else{return "Назови сайт: например, «закрой вкладку YouTube»."}
    let display=site?.name ?? (!title.isEmpty ? title:ordinal == -1 ? "текущую":String(ordinal))
    let result=await Task.detached{readTool("/usr/bin/osascript",["-e",safariCloseScript,String(record?.windowID ?? 0),record?.url ?? "",title,String(ordinal),closing ? "close":"activate"]+(site?.hosts ?? [""]))}.value
    switch result{
    case "OK":
        if !closing{return "Переключил вкладку "+display+" в Safari."}
        if let key=key{UserDefaults.standard.removeObject(forKey:"jarvis.safariTab."+key)}
        if let data=UserDefaults.standard.data(forKey:"jarvis.lastSafariTab"),let last=try? JSONDecoder().decode(BrowserTabRecord.self,from:data),last.site==key{UserDefaults.standard.removeObject(forKey:"jarvis.lastSafariTab")}
        return "Закрыл вкладку "+display+". Safari оставил открытым."
    case "AMBIGUOUS":return "В Safari несколько вкладок "+display+". Не буду выбирать случайную; укажи точный номер или заголовок."
    case "NOT_FOUND":return "Не нашёл вкладку "+display+" в нужном окне."
    case "CHANGED":return "Вкладка успела измениться. Ничего не изменил."
    default:return "Нет доступа к управлению вкладками Safari. Разреши Jarvis автоматизацию Safari в настройках macOS."
    }
}
func testBrowserTabs(){
    precondition(parse("Джарвис переключись на вкладку YouTube",voice:true) == .activateBrowserTab("youtube"))
    precondition(parse("Джарвис перейди на вторую вкладку",voice:true) == .activateBrowserTab("index:2:"))
    precondition(parse("Джарвис покажи вкладку с расписанием",voice:true) == .activateBrowserTab("title:расписанием"))
    precondition(parse("Джарвис открой YouTube в Safari",voice:true) == .openBrowserTab("youtube"))
    precondition(parse("Джарвис закрой вкладку YouTube последнюю которую ты открыл",voice:true) == .closeBrowserTab("last:youtube"))
    precondition(parse("Джарвис закрой вкладку Google Docs",voice:true) == .closeBrowserTab("docs"))
    precondition(parse("Джарвис закрой там GoIT вкладку она первая по счету",voice:true) == .closeBrowserTab("index:1:goit"))
    precondition(parse("Джарвис закрой вкладку с результатами экзамена",voice:true) == .closeBrowserTab("title:результатами экзамена"))
    precondition(parse("Джарвис закрой последнюю вкладку которую ты открыл",voice:true) == .closeBrowserTab("last"))
    precondition(parse("Джарвис закрой Safari",voice:true) == .close("safari"))
    precondition(parse("Джарвис открой сайт https://example.com в Safari",voice:true) == .openBrowserQuery("https://example.com"))
    precondition(browserHostMatches("https://www.youtube.com/watch?v=test",browserSites["youtube"]!))
    precondition(!browserHostMatches("https://youtube.com.evil.example/",browserSites["youtube"]!))
    precondition(!browserHostMatches("https://youtube.com@evil.example/",browserSites["youtube"]!))
    print("PASS Safari tab-specific parser, exact site validation and ambiguity safety")
}
