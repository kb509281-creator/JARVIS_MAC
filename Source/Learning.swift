import Foundation

func sourceRequest(_ s: String) -> Bool {
    let words = s.split(separator: " ")
    guard let first = words.first, ["открой","открыть","покажи","показать"].contains(String(first)) else { return false }
    let source = words.contains { $0.hasPrefix("исходник") || $0.hasPrefix("исходн") || $0.hasPrefix("файлы") || $0.hasPrefix("папк") || $0 == "код" }
    let own = words.contains { ["твои","твоей","твою","твой","свои","свою","свой","собственные","джарвиса","джарвис","jarvis"].contains(String($0)) }
    return source && own
}

