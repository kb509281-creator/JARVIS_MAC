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
    precondition(sourceRequest("открой мне пожалуйста исходники твоей программы"))
    precondition(sourceRequest("открыть свои файлы где находится все про тебя"))
    print("PASS learned command validation, persistence round-trip, reserved phrases and source intent")
}
