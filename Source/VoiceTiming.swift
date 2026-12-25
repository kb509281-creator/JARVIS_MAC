import Foundation
import AVFoundation

// The audio tap stores only monotonic timestamps, never a recording.
// A command is committed only after both speech and transcription are quiet.
final class SpeechSilenceGate: @unchecked Sendable {
    private let lock=NSLock()
    private var lastVoice:TimeInterval=0,lastText:TimeInterval=0
    private var noiseSamples:[Float]=[]
    // End-of-utterance adapts to completion cues while preserving a pause
    // for unfinished clauses. A fresh audio or transcript event resets the clock.
    static func delay(_ phrase:String,final:Bool)->TimeInterval {
        let t=phrase.trimmingCharacters(in:.whitespacesAndNewlines)
        let words=normalized(t).split(separator:" ").map(String.init)
        guard let last=words.last else{return 1.1}
        let unfinished:Set<String>=["и","а","но","или","что","чтобы","когда","если","потому","например","короче","значит","в","на","для","с","по","у","из","к","от","про","не","мне","тебе","открой","закрой","найди","отправь","поставь","э","эм","ну"]
        if unfinished.contains(last) || t.hasSuffix(",") || t.hasSuffix("…") || t.hasSuffix("...") || t.hasSuffix(":"){return 3.0}
        if final{return 0.85}
        if t.hasSuffix("?") || t.hasSuffix("!") || t.hasSuffix("."){return 1.05}
        if words.count<=2{return 1.3}
        return words.count>=12 ? 1.7 : 1.45
    }
    func reset(_ now:TimeInterval=ProcessInfo.processInfo.systemUptime) {
        lock.lock();lastVoice=now;lastText=now;noiseSamples.removeAll(keepingCapacity:true);lock.unlock()
    }
    func voice(_ now:TimeInterval=ProcessInfo.processInfo.systemUptime) {
        lock.lock();lastVoice=now;lock.unlock()
    }
    func text(_ now:TimeInterval=ProcessInfo.processInfo.systemUptime) {
        lock.lock();lastText=now;lock.unlock()
    }
    func ready(_ now:TimeInterval=ProcessInfo.processInfo.systemUptime,phrase:String="",final:Bool=false)->Bool {
        lock.lock();defer{lock.unlock()}
        return now-max(lastVoice,lastText)>=Self.delay(phrase,final:final)
    }
    func inspect(_ buffer:AVAudioPCMBuffer) {
        guard let channel=buffer.floatChannelData?[0],buffer.frameLength>0 else{return}
        let n=Int(buffer.frameLength)
        var energy:Float=0;var count:Float=0
        for i in stride(from:0,to:n,by:4){let v=channel[i];energy += v*v;count += 1}
        // Conservative floor, approximately -45 dBFS. Transcription changes also extend the hold.
        guard count>0 else{return}
        let level=energy/count
        lock.lock();defer{lock.unlock()}
        noiseSamples.append(level)
        if noiseSamples.count>48{noiseSamples.removeFirst()}
        let floor=noiseSamples.min() ?? 0
        if level>max(0.000032,floor*5){lastVoice=ProcessInfo.processInfo.systemUptime}
    }
}
func likelyEcho(_ heard:String,_ lastResponse:String)->Bool {
    let a=normalized(heard),b=normalized(lastResponse)
    return a.count>=18 && a.split(separator:" ").count>=4 && b.contains(a)
}
func conciseAnswer(_ response:String,_ question:String)->String {
    var text=response.trimmingCharacters(in:.whitespacesAndNewlines)
    let q=question.trimmingCharacters(in:.whitespacesAndNewlines)
    guard !q.isEmpty else{return text}
    if normalized(text)==normalized(q){return "Не смог дать полезный ответ. Уточни вопрос."}
    if q.count>=12,let range=text.range(of:q,options:[.anchored,.caseInsensitive]) {
        text=String(text[range.upperBound...].drop(while:{" .?!:—-\n\t".contains($0)})).trimmingCharacters(in:.whitespacesAndNewlines)
    }
    return text.isEmpty ? "Не смог дать полезный ответ. Уточни вопрос." : text
}
func testVoiceTiming(){
    let gate=SpeechSilenceGate();gate.reset(0);gate.voice(1);gate.text(1.2)
    precondition(!gate.ready(1.9,phrase:"Джарвис, как дела?",final:true))
    precondition(gate.ready(2.1,phrase:"Джарвис, как дела?",final:true))
    precondition(!gate.ready(3.9,phrase:"Джарвис открой и",final:true))
    precondition(gate.ready(4.21,phrase:"Джарвис открой и",final:true))
    gate.voice(4.15);precondition(!gate.ready(4.8,phrase:"Джарвис открой Safari",final:true))
    precondition(gate.ready(5.1,phrase:"Джарвис открой Safari",final:true))
    precondition(SpeechSilenceGate.delay("а потом когда",final:false)>SpeechSilenceGate.delay("Как дела?",final:true))
    precondition(likelyEcho("Проверю эту информацию для тебя","Проверю эту информацию для тебя, подожди."))
    precondition(!likelyEcho("Да","Да, конечно."))
    precondition(conciseAnswer("Почему небо голубое? Из-за рассеяния света.","почему небо голубое")=="Из-за рассеяния света.")
    print("PASS adaptive speech/transcript end-of-utterance gate and echo/answer filtering")
}
