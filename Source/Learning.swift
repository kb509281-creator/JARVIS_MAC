import Foundation

// Learned phrases are data, not executable code. Every invocation is parsed
// again against a small allow-list; neither AI output nor ambient speech can
// change mappings. No shell, AppleScript, executable paths, or message sends.
let learningLimit = 100

func teachingAction(_ s: String) -> Action? {
    for prefix in ["запомни команду ", "выучи команду ", "новая команда "] where s.hasPrefix(prefix) {
        let remainder = String(s.dropFirst(prefix.count))
        for separator in [" означает ", " это значит ", " значит ", " это "] {
            if let range = remainder.range(of: separator) {
                return .teach(String(remainder[..<range.lowerBound]), String(remainder[range.upperBound...]))
            }
        }
        return .teach(remainder, "")
    }
    for prefix in ["это новая команда тебе нужно ", "это новая команда ", "тебе нужно ", "эта команда означает "] where s.hasPrefix(prefix) {
        return .teach("", String(s.dropFirst(prefix.count)))
    }
    return nil
}

func sourceRequest(_ s: String) -> Bool {
    let words = s.split(separator: " ")
    guard let first = words.first, ["открой","открыть","покажи","показать"].contains(String(first)) else { return false }
    let source = words.contains { $0.hasPrefix("исходник") || $0.hasPrefix("исходн") || $0.hasPrefix("файлы") || $0.hasPrefix("папк") || $0 == "код" }
    let own = words.contains { ["твои","твоей","твою","твой","свои","свою","свой","собственные","джарвиса","джарвис","jarvis"].contains(String($0)) }
    return source && own
}

func teachingTarget(_ instruction: String) -> Action? {
    let n = normalized(instruction)
    guard n.count <= 160, !n.contains(" затем "), !n.contains(" потом "), !n.contains(" и ") else { return nil }
    if sourceRequest(n) { return .openSource }
    switch parse(n, voice:false) {
    case .open(let name):
        return !appBundleIDs(name).isEmpty || links[name] != nil || ["загрузки","документы","рабочий стол"].contains(name) ? .open(name) : nil
    case .close(let name):
        return name != currentApplicationTarget && (!appBundleIDs(name).isEmpty || links[name] != nil) ? .close(name) : nil
    case .clock: return .clock
    case .date: return .date
    case .battery: return .battery
    case .timer(let n): return .timer(n)
    case .volume(let n): return .volume(n)
    case .mute(let yes): return .mute(yes)
    case .step(let d): return .step(d)
    case .openSource: return .openSource
    default: return nil
    }
}

func mayLearn(_ phrase: String) -> Bool {
    let n = normalized(phrase)
    guard (3...120).contains(n.count), !n.hasPrefix("не "), !n.hasPrefix("как "), !n.hasPrefix("почему "),
          !n.hasPrefix("что "), !n.hasPrefix("зачем "), !n.contains(" джарвис ") else { return false }
    switch parse(n,voice:false) {
    case .open(let name): return teachingTarget("открой " + name) == nil
    case .question, .unrecognized, .unknown: return true
    default: return false
    }
}

struct LearningStore {
    private(set) var mappings: [String:String]
    init(_ initial: [String:String] = [:]) {
        mappings = [:]
        for (phrase, instruction) in initial.sorted(by: {$0.key < $1.key}) {
            if mappings.count >= learningLimit { break }
            _ = teach(phrase, instruction)
        }
    }
    mutating func teach(_ phrase: String,_ instruction: String) -> Bool {
        let p = normalized(phrase), i = normalized(instruction)
        guard mayLearn(p), teachingTarget(i) != nil, mappings[p] != nil || mappings.count < learningLimit else { return false }
        mappings[p] = i
        return true
    }
    func action(_ phrase: String) -> Action? {
        mappings[normalized(phrase)].flatMap(teachingTarget)
    }
    mutating func forget(_ phrase: String) {
        mappings.removeValue(forKey: phrase)
    }
}

func testLearning() {
    var store = LearningStore()
    precondition(store.teach("Покажи чертежи", "открой свои исходники"))
    precondition(store.action("ПОКАЖИ ЧЕРТЕЖИ!") == .openSource)
    precondition(store.teach("Рабочий браузер", "открой Safari"))
    precondition(store.action("рабочий браузер") == .open("safari"))
    precondition(store.teach("До свидания браузер", "закрой Safari"))
    precondition(store.action("до свидания браузер") == .close("safari"))
    precondition(!store.teach("стоп", "открой Safari"))
    precondition(!store.teach("удалить файлы", "запусти rm -rf"))
    precondition(!store.teach("сделай дело", "напиши в телеграм @test hi"))
    precondition(!store.teach("сделай два дела", "открой Safari и закрой Telegram"))
    precondition(!store.teach("не закрывай", "закрой Safari"))
    let reopened = LearningStore(store.mappings)
    precondition(reopened.action("покажи чертежи") == .openSource)
    store.forget("покажи чертежи"); precondition(store.action("покажи чертежи") == nil)
    precondition(teachingAction("запомни команду рабочий браузер означает открой safari") == .teach("рабочий браузер", "открой safari"))
    precondition(teachingAction("это новая команда тебе нужно открыть свои файлы где находится все про тебя") == .teach("", "открыть свои файлы где находится все про тебя"))
    precondition(sourceRequest("открой мне пожалуйста ис…3137 tokens truncated…т только текстом.",c.voice)
 row(false,"Локальный ИИ  •  по желанию","Qwen 2.5 3B + движок Ollama  •  около 2,1 ГБ.\nДля свободных вопросов. Оставь 4 ГБ свободного места.",c.ai)
 if c.voice{Button("Послушать Дмитрия"){c.preview()}.disabled(c.working)}
 if c.working{HStack{ProgressView().controlSize(.small);Button("Отменить"){c.cancel()}}}
 Text(c.message).foregroundStyle(.cyan).lineLimit(5).fixedSize(horizontal:false,vertical:true)
 Text("Загрузка с GitHub и из реестра Ollama. Модули хранятся в папке JarvisLocal и запускаются на этом Mac. Системные разрешения на микрофон и распознавание запрашиваются отдельно.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
 }.padding(24).frame(width:520).preferredColorScheme(.dark)
 }
 func row(_ speech:Bool,_ title:String,_ detail:String,_ ready:Bool)->some View{
 VStack(alignment:.leading,spacing:8){
 HStack{Text(title).bold();Spacer();if ready{Image(systemName:"checkmark.circle.fill").foregroundStyle(.green)}}
 Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
 Button(ready ? "Переустановить":"Установить"){c.install(speech)}.buttonStyle(.borderedProminent).tint(.teal).disabled(c.working)
 }.padding(14).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:12))
 }
}
func testParts(){
 let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
 try! fm.createDirectory(at:root,withIntermediateDirectories:true)
 defer{try? fm.removeItem(at:root)}
 let item=root.appendingPathComponent("file")
 try! Data("abc".utf8).write(to:item)
 try! verified(item,"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
 precondition((try? verified(item,"bad"))==nil)
 let a=root.appendingPathComponent("bundle.tar.bz2")
 precondition(readTool("/usr/bin/tar",["-cjf",a.path,"-C",root.path,"file"]) != "ERROR")
 try! fm.removeItem(at:item)
 try! extract(a,root)
 precondition((try? String(contentsOf:item,encoding:.utf8))=="abc")
 precondition((try? findExe(in:root,name:"ollama"))==nil)
 let engine=root.appendingPathComponent("packed/folder")
 let model=root.appendingPathComponent("data/"+profile)
 for d in [engine.appendingPathComponent("bin"),engine.appendingPathComponent("lib"),model.appendingPathComponent("espeak-ng-data")]{try! fm.createDirectory(at:d,withIntermediateDirectories:true)}
 let exe=engine.appendingPathComponent("bin/sherpa-onnx-offline-tts")
 try! Data().write(to:exe)
 try! fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:exe.path)
 for f in ["tokens.txt","ru_RU-dmitri-medium.onnx"]{try! Data().write(to:model.appendingPathComponent(f))}
 try! prepareVoice(root)
 precondition(fm.fileExists(atPath:root.appendingPathComponent(runtime+"/bin/sherpa-onnx-offline-tts").path))
 print("Installer checks OK")
}
