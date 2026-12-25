import Foundation
import AppKit
import ScreenCaptureKit
import Vision
import CoreGraphics
import CoreText

// Explicitly scoped queries and actions. No arbitrary automation or input injection.
func contextIntent(_ phrase:String)->Action? {
    let n=normalized(phrase)
    guard !explicitInformationQuestion(n),!n.hasPrefix("не ") else{return nil}
    if ["чуть потише","чутка потише","мне бы чутка потише","блин мне бы чутка потише","сделай потише","убавь звук","убавь громкость","потише"].contains(n){return .step(-10)}
    if ["чуть погромче","чутка погромче","мне бы погромче","сделай погромче","прибавь звук","прибавь громкость","погромче"].contains(n){return .step(10)}
    if ["какое приложение открыто","в каком я приложении","какая программа открыта","где я сейчас","что у меня открыто","какое приложение сейчас активно"].contains(n){return .currentApp}
    if ["какие приложения открыты","какие программы запущены","список открытых приложений"].contains(n){return .runningApps}
    for p in ["посмотри на экран","посмотри мой экран","посмотри на мое окно","посмотри активное окно","что на экране","что ты видишь","помоги с экраном","глянь на экран","что здесь не так","подскажи что на экране","посмотри под курсором","посмотри куда я указываю","помоги здесь","помоги под курсором","посмотри что я делаю не так","подскажи где я ошибся на экране","посмотри и подскажи что не так","проверь что я делаю на экране","проверь правильно ли я здесь делаю","посмотри правильно ли я делаю","подскажи что я делаю не так на экране","посмотри что сейчас не так в моем окне","помоги здесь на экране","подскажи куда тут нажать","подскажи куда здесь нажать","куда тут нажать","куда здесь нажать","что я делаю не так на экране","глянь на мое окно","проанализируй мой экран"] where n==p || n.hasPrefix(p+" ") {
        return .screenHelp(String(n.dropFirst(p.count)).trimmingCharacters(in:.whitespaces))
    }
    let verbs=["открой ","открои ","найди ","поищи ","включи ","запусти ","покажи ","вруби ","откроешь "]
    let music=["apple music","applemusic","apple мюзик","apple мьюзик","эпл music","эплмузик","эплмюзик","эпл музык","эпл музыка","эпл мьюзик","эпл мюзик","епл мьюзик","епл мюзик","апл мьюзик","апл мюзик","apple музыке","в apple music","в эпл мьюзик","в эпл мюзик","в епл мьюзик","в епл мюзик"]
    if let v=verbs.first(where:n.hasPrefix) {
        let body=String(n.dropFirst(v.count))
        for name in music.sorted(by:{$0.count>$1.count}) {
            if body==name{return .open("музыку")}
            var term:String?
            if body.hasPrefix(name+" "){term=String(body.dropFirst(name.count+1))}
            else if body.hasPrefix("мне "+name+" "){term=String(body.dropFirst("мне ".count+name.count+1))}
            else if body.hasSuffix(" "+name){term=String(body.dropLast(name.count+1))}
            if var q=term {
                for p in ["найди ","поищи ","песни ","песню ","музыку ","трек ","плейлист ","категорию "] where q.hasPrefix(p){q=String(q.dropFirst(p.count))}
                guard !q.isEmpty,q.count<=160 else{return .clarify("Что найти в Apple Music?")}
                if q=="хиты 90" || q=="хиты 90 х" || q=="хиты девяностых"{q="90s hits"}
                return v=="включи " || v=="вруби " ? .musicLibrary(q) : .musicSearch(q)
            }
        }
    }
    for p in ["переключись на ","перейди в ","вернись в ","покажи приложение "] where n.hasPrefix(p){
        let name=String(n.dropFirst(p.count));if !name.isEmpty,name.count<=80{return .open(name)}
    }
    return nil
}
func appleMusicSearchURL(_ query:String,region:String="pl")->URL? {
    guard !query.isEmpty,query.count<=160,region.range(of:#"^[a-z]{2}$"#,options:.regularExpression) != nil else{return nil}
    return address("https://music.apple.com/"+region+"/search",["term":query])
}
@MainActor func openAppleMusicSearch(_ query:String) async ->String {
    let region=Locale.current.region?.identifier.lowercased() ?? "pl"
    guard let url=appleMusicSearchURL(query,region:region) ?? appleMusicSearchURL(query) else{return "Уточни, какую музыку найти."}
    // Forward a catalog search, never start playback or purchase anything.
    let workspace=NSWorkspace.shared
    if let music=workspace.urlForApplication(withBundleIdentifier:"com.apple.Music") {
        let native=URL(string:url.absoluteString.replacingOccurrences(of:"https://",with:"music://"))!
        let opened: Bool=await withCheckedContinuation{c in
            workspace.open([native],withApplicationAt:music,configuration:NSWorkspace.OpenConfiguration()){app,_ in c.resume(returning:app != nil)}
        }
        if opened{return "Открываю поиск Apple Music: "+query+"."}
    }
    return workspace.open(url) ? "Открываю поиск Apple Music в браузере: "+query+"." : "Не удалось открыть поиск Apple Music."
}
@MainActor func activeRegularApp()->NSRunningApplication?{
    guard let app=NSWorkspace.shared.frontmostApplication,app.activationPolicy == .regular,
          app.processIdentifier != ProcessInfo.processInfo.processIdentifier else{return nil}
    return app
}
@MainActor func appNames()->[String]{
    Array(Set(NSWorkspace.shared.runningApplications.filter{$0.activationPolicy == .regular && !$0.isTerminated}.compactMap{$0.localizedName})).sorted().prefix(30).map{$0}
}
// One frame, one app, only on request/opt-in wake. Never store image bytes to disk.
struct WindowContext {
    let app:String
    let text:String
    let nearPointer:String
    let capturedAt:Date
    let imageJPEG:Data?
    init(app:String,text:String,nearPointer:String,capturedAt:Date,imageJPEG:Data?=nil){self.app=app;self.text=text;self.nearPointer=nearPointer;self.capturedAt=capturedAt;self.imageJPEG=imageJPEG}
    var fresh:Bool{Date().timeIntervalSince(capturedAt)<45}
    func withoutImage()->WindowContext{WindowContext(app:app,text:text,nearPointer:nearPointer,capturedAt:capturedAt)}
}
enum WindowFault:LocalizedError {
    case noApp,privateApp,permission,noWindow,empty
    var errorDescription:String? {
        switch self{
        case .noApp:return "Открой окно нужной программы и обратись ко мне голосом."
        case .privateApp:return "Это личное или защищённое приложение. Я не просматриваю его содержимое."
        case .permission:return "Для просмотра окна разреши Jarvis «Запись экрана и системного звука» в настройках конфиденциальности macOS. Запись не ведётся."
        case .noWindow:return "Не удалось определить видимое окно."
        case .empty:return "В окне не найден читаемый текст. Я пока понимаю текст, а не произвольные изображения."
        }
    }
}
func privateWindow(_ bundle:String)->Bool {
    let id=bundle.lowercased()
    return ["telegram","discord","whatsapp","messages","ichat","mail","photos","password","keychain","1password","bitwarden","signal","bank","wallet"].contains{ id.contains($0) }
}
@MainActor func captureActiveWindow(_ app:NSRunningApplication?,requestPermission:Bool,searchQuery:String?=nil,includeImage:Bool=false) async throws ->WindowContext {
    guard let app=app,!app.isTerminated,let id=app.bundleIdentifier else{throw WindowFault.noApp}
    guard !privateWindow(id) else{throw WindowFault.privateApp}
    guard CGPreflightScreenCaptureAccess() else{
        if requestPermission{_ = CGRequestScreenCaptureAccess()}
        throw WindowFault.permission
    }
    let available=try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:true)
    let choices=available.windows.filter{window in
        guard window.owningApplication?.processID==app.processIdentifier && window.isOnScreen && window.windowLayer==0 && window.frame.width>150 && window.frame.height>120 else{return false}
        if let q=searchQuery{return matchingSearchTitle(window.title ?? "",query:q)}
        return true
    }
    let pointer=CGEvent(source:nil)?.location
    guard let w=pointer.flatMap({p in choices.first(where:{$0.frame.contains(p)})}) ?? choices.first else{throw WindowFault.noWindow}
    let position=pointer.flatMap{normalizedWindowPoint($0,frame:w.frame)}
    let cfg=SCStreamConfiguration()
    let scale=min(2.0,2400.0/max(w.frame.width,w.frame.height))
    cfg.width=max(1,Int(w.frame.width*scale));cfg.height=max(1,Int(w.frame.height*scale));cfg.showsCursor=false
    let filter=SCContentFilter(desktopIndependentWindow:w)
    let img=try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:cfg)
    let result=try await Task.detached(priority:.userInitiated){try ocrWindow(img,pointer:position)}.value
    let redacted=redactWindowText(result.text)
    let title=(w.title ?? "").lowercased()
    let sensitiveTitle=["password","пароль","sign in","log in","вход в аккаунт","bank","банк","wallet","кошелек","private browsing","incognito","инкогнито"].contains{title.contains($0)}
    // Do not feed even a local image model an obvious credential/private browser view.
    let safeImage=includeImage && redacted==result.text && !sensitiveTitle
    let jpeg=safeImage ? boundedVisionJPEG(img):nil
    guard !redacted.isEmpty || jpeg != nil else{throw WindowFault.empty}
    return WindowContext(app:app.localizedName ?? "программа",text:String(redacted.prefix(6500)),nearPointer:String(redactWindowText(result.near).prefix(700)),capturedAt:Date(),imageJPEG:jpeg)
}
func boundedVisionJPEG(_ image:CGImage)->Data? {
    let scale=min(1.0,1280.0/Double(max(image.width,image.height)))
    guard let ctx=CGContext(data:nil,width:max(1,Int(Double(image.width)*scale)),height:max(1,Int(Double(image.height)*scale)),bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else{return nil}
    ctx.interpolationQuality = .high
    ctx.draw(image,in:CGRect(x:0,y:0,width:CGFloat(ctx.width),height:CGFloat(ctx.height)))
    guard let small=ctx.makeImage(),let data=NSBitmapImageRep(cgImage:small).representation(using:.jpeg,properties:[.compressionFactor:0.72]),data.count<=2_000_000 else{return nil}
    return data
}
func redactWindowText(_ text:String)->String {
    text.split(separator:"\n",omittingEmptySubsequences:false).map{line in
        let n=line.lowercased()
        if ["password","пароль","api key","api_key","secret key","access token","bearer ","private key","секретный ключ"].contains(where:{n.contains($0)}){return "[скрыта потенциально секретная строка]"}
        return String(line)
    }.joined(separator:"\n")
}
func normalizedWindowPoint(_ point:CGPoint,frame:CGRect)->CGPoint?{
    guard frame.width>0,frame.height>0,frame.contains(point) else{return nil}
    return CGPoint(x:(point.x-frame.minX)/frame.width,y:1-(point.y-frame.minY)/frame.height)
}
func rectDistance(_ point:CGPoint,_ rect:CGRect)->Double{
    let dx=max(rect.minX-point.x,0,point.x-rect.maxX),dy=max(rect.minY-point.y,0,point.y-rect.maxY)
    return hypot(dx,dy)
}
struct OCRWindowResult{let text:String;let near:String}
func ocrWindow(_ img:CGImage,pointer:CGPoint?)throws->OCRWindowResult{
    let request=VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    let supported=(try? request.supportedRecognitionLanguages()) ?? []
    let langs=["ru-RU","en-US","uk-UA","pl-PL"].filter(supported.contains)
    if !langs.isEmpty{request.recognitionLanguages=langs}
    request.usesLanguageCorrection=true
    try VNImageRequestHandler(cgImage:img,options:[:]).perform([request])
    let observations=request.results ?? []
    let all=observations.compactMap{$0.topCandidates(1).first?.string}.joined(separator:"\n")
    var nearby="Курсор вне выбранного окна."
    if let point=pointer {
        let sorted=observations.sorted{rectDistance(point,$0.boundingBox)<rectDistance(point,$1.boundingBox)}
        let items=sorted.prefix(4).filter{rectDistance(point,$0.boundingBox)<0.16}.compactMap{$0.topCandidates(1).first?.string}
        nearby=items.isEmpty ? "Рядом с курсором читаемого текста нет." : items.joined(separator:" | ")
    }
    return OCRWindowResult(text:all,near:nearby)
}
func ocrText(_ img:CGImage)throws->String{try ocrWindow(img,pointer:nil).text
}
func testContextActions(){
    precondition(normalizedWindowPoint(CGPoint(x:150,y:250),frame:CGRect(x:100,y:200,width:100,height:100))==CGPoint(x:0.5,y:0.5))
    precondition(normalizedWindowPoint(CGPoint(x:0,y:0),frame:CGRect(x:100,y:200,width:100,height:100))==nil)
    precondition(rectDistance(CGPoint(x:0.5,y:0.5),CGRect(x:0.45,y:0.45,width:0.1,height:0.1))==0)
    precondition(parse("Джарвис, замени выделенный текст на Привет, мир!",voice:true) == .editSelection("Привет, мир!"))
    precondition(parse("Джарвис, исправь выделенный текст",voice:true) == .polishSelection)
    precondition(parse("Джарвис, сделай выделенный текст деловым",voice:true) == .rewriteSelection("деловой"))
    precondition(parse("Джарвис, сделай выделенный текст неформальным",voice:true) == .rewriteSelection("неформальный"))
    precondition(parse("Джарвис, блин, мне бы чутка потише",voice:true) == .step(-10))
    precondition(!redactWindowText("Password: abc123").contains("abc123"))
    precondition(parse("Джарвис открой епл мюзик песни хиты 90",voice:true) == .musicSearch("90s hits"))
    precondition(parse("джарвис найди рок в Apple Music",voice:true) == .musicSearch("рок"))
    precondition(parse("Джарвис открой Apple Music",voice:true) == .open("музыку"))
    precondition(parse("Джарвис в каком я приложении",voice:true) == .currentApp)
    precondition(parse("Джарвис какие приложения открыты",voice:true) == .runningApps)
    precondition(parse("Джарвис посмотри на экран что здесь не так",voice:true) == .screenHelp("что здесь не так"))
    precondition(parse("Джарвис как открыть apple music",voice:true) != .musicSearch("apple music"))
    precondition(appleMusicSearchURL("90s hits")?.host=="music.apple.com")
    precondition(URLComponents(url:appleMusicSearchURL("рок & поп")!,resolvingAgainstBaseURL:false)?.queryItems?.first?.value=="рок & поп")
    precondition(privateWindow("ru.keepcoder.Telegram") && privateWindow("com.apple.Photos") && !privateWindow("com.apple.TextEdit"))
    print("PASS natural music query, active context and privacy policy")
}
func testOCR(){
    // Synthetic UI text only; no screenshot or microphone permissions needed.
    let colorSpace=CGColorSpaceCreateDeviceRGB()
    let ctx=CGContext(data:nil,width:900,height:240,bitsPerComponent:8,bytesPerRow:0,space:colorSpace,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(red:1,green:1,blue:1,alpha:1);ctx.fill(CGRect(x:0,y:0,width:900,height:240))
    let attr=NSAttributedString(string:"Jarvis test window",attributes:[NSAttributedString.Key(kCTFontAttributeName as String):CTFontCreateWithName("Helvetica" as CFString,50,nil),NSAttributedString.Key(kCTForegroundColorAttributeName as String):CGColor(red:0,green:0,blue:0,alpha:1)])
    ctx.textPosition=CGPoint(x:35,y:100);CTLineDraw(CTLineCreateWithAttributedString(attr),ctx)
    let cg=ctx.makeImage()!
    let result=try! ocrText(cg)
    precondition(result.lowercased().contains("jarvis"),result)
    let vision=boundedVisionJPEG(cg)
    precondition(vision != nil && (vision?.count ?? 0)<2_000_000)
    let context=WindowContext(app:"Test",text:"safe",nearPointer:"",capturedAt:Date(),imageJPEG:vision)
    precondition(context.withoutImage().imageJPEG==nil)
    print("PASS synthetic window OCR, bounded local image and disposal")
}

// Accessibility editing is opt-in and limited to the exact selected text.
// It cannot save a document, type passwords, or send messages.
struct SelectionEdit {
    let element:AXUIElement
    let app:NSRunningApplication
    let original:String
}
@MainActor func currentSelection(_ app:NSRunningApplication?) throws ->SelectionEdit {
    guard let app=app,!app.isTerminated,let id=app.bundleIdentifier else{throw WindowFault.noApp}
    guard !["password","keychain","1password","bitwarden","bank","wallet","photos"].contains(where:{id.lowercased().contains($0)}) else{throw WindowFault.privateApp}
    if !AXIsProcessTrusted(){
        let key=kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _=AXIsProcessTrustedWithOptions([key:true] as CFDictionary)
        throw Fault("Разреши Jarvis «Универсальный доступ» в настройках конфиденциальности macOS. Затем выдели текст и повтори просьбу.")
    }
    let element=AXUIElementCreateApplication(app.processIdentifier)
    var focused:CFTypeRef?
    guard AXUIElementCopyAttributeValue(element,kAXFocusedUIElementAttribute as CFString,&focused) == .success,
          let focused=focused,CFGetTypeID(focused)==AXUIElementGetTypeID() else{throw Fault("Не нашёл активное поле текста.")}
    let field=focused as! AXUIElement
    var role:CFTypeRef?,subrole:CFTypeRef?
    _ = AXUIElementCopyAttributeValue(field,kAXRoleAttribute as CFString,&role)
    _ = AXUIElementCopyAttributeValue(field,kAXSubroleAttribute as CFString,&subrole)
    guard (role as? String).map({["AXTextField","AXTextArea"].contains($0)})==true,
          (subrole as? String) != "AXSecureTextField" else{throw Fault("Выдели текст именно в редактируемом поле, не в переписке или защищённом поле.")}
    var settable:DarwinBoolean=false
    guard AXUIElementIsAttributeSettable(field,kAXSelectedTextAttribute as CFString,&settable) == .success,settable.boolValue else{throw Fault("Это приложение не позволяет безопасно редактировать выделение через macOS.")}
    var selected:CFTypeRef?
    guard AXUIElementCopyAttributeValue(field,kAXSelectedTextAttribute as CFString,&selected) == .success,
          let original=selected as? String,!original.isEmpty,original.count<=6000 else{throw Fault("Сначала выдели фрагмент текста до 6000 символов.")}
    return SelectionEdit(element:field,app:app,original:original)
}
@MainActor func applySelection(_ selection:SelectionEdit,replacement:String)->String{
    guard !replacement.isEmpty,replacement.count<=8000 else{return "Уточни текст замены."}
    let alert=NSAlert();alert.messageText="Заменить выделенный текст в "+(selection.app.localizedName ?? "программе")+"?"
    alert.informativeText=String(replacement.prefix(1200))+(replacement.count>1200 ? "…":"")+"\n\nТолько выделение. Файл автоматически не сохраняется."
    alert.addButton(withTitle:"Заменить");alert.addButton(withTitle:"Отмена")
    NSApp.activate(ignoringOtherApps:true)
    guard alert.runModal() == .alertFirstButtonReturn else{return "Отменено."}
    var current:CFTypeRef?
    guard !selection.app.isTerminated,
          AXUIElementCopyAttributeValue(selection.element,kAXSelectedTextAttribute as CFString,&current) == .success,
          current as? String==selection.original else{return "Выделение изменилось. Ничего не заменил; выдели текст снова."}
    let result=AXUIElementSetAttributeValue(selection.element,kAXSelectedTextAttribute as CFString,replacement as CFString)
    return result == .success ? "Замена запрошена. Проверь текст в программе; файл не сохранял." : "Программа не приняла замену. Текст не изменён мной."
}
func replacementIntent(_ body:String,_ raw:String)->Action?{
    if body.contains("выдел") || body.contains("этот текст") || body.contains("сообщение") {
        if ["неформальн","разговорн","дружеск"].contains(where:body.contains){return .rewriteSelection("неформальный")}
        if ["делов","формальн","официальн"].contains(where:body.contains){return .rewriteSelection("деловой")}
        if ["граммат","опечатк","ошибк","исправь","поправь","улучши","отредактируй"].contains(where:body.contains){return .polishSelection}
    }
    if ["исправь выделенный текст","поправь выделенный текст","улучши выделенный текст","отредактируй выделенный текст"].contains(body){return .polishSelection}
    let starts=["замени выделенный текст на ","замени выделенное слово на ","замени выделение на ","перепиши выделенный текст на "]
    guard starts.contains(where:body.hasPrefix) else{return nil}
    let pattern = #"(?i)(?:замени|перепиши)\s+(?:выделенный\s+текст|выделенное\s+слово|выделение)\s+на\s*[:\-]?\s*(.+)"#
    guard let r=try? NSRegularExpression(pattern:pattern),let m=r.firstMatch(in:raw,range:NSRange(raw.startIndex...,in:raw)),let range=Range(m.range(at:1),in:raw) else{return .clarify("На какой текст заменить выделение?")}
    let value=String(raw[range]).trimmingCharacters(in:.whitespacesAndNewlines)
    return value.isEmpty || value.count>8000 ? .clarify("Уточни текст замены."):.editSelection(value)
}
