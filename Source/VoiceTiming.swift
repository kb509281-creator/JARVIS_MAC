import Foundation
import AVFoundation

// The audio tap stores only monotonic timestamps, never a recording.
// A command is committed only after both speech and transcription are quiet.
final class SpeechSilenceGate: @unchecked Sendable {
    private let lock=NSLock()
    private var lastVoice:TimeInterval=0,lastText:TimeInterval=0
    private var noiseSamples:[Float]=[]
    static let pause:TimeInterval=2.0
    func reset(_ now:TimeInterval=ProcessInfo.processInfo.systemUptime) {
        lock.lock();lastVoice=now;lastText=now;noiseSamples.removeAll(keepingCapacity:true);lock.unlock()
    }
    func voice(_ now:TimeInterval=ProcessInfo.processInfo.systemUptime) {
        lock.lock();lastVoice=now;lock.unlock()
    }
    func text(_ now:TimeInterval=ProcessInfo.processInfo.systemUptime) {
        lock.lock();lastText=now;lock.unlock()
    }
    func ready(_ now:TimeInterval=ProcessInfo.processInfo.systemUptime)->Bool {
        lock.lock();defer{lock.unlock()}
        return now-max(lastVoice,lastText)>=Self.pause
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
    precondition(!gate.ready(3.19));precondition(gate.ready(3.21))
    gate.voice(3);precondition(!gate.ready(4.99));precondition(gate.ready(5.01))
    precondition(likelyEcho("Проверю эту информацию для тебя","Проверю эту информацию для тебя, подожди."))
    precondition(!likelyEcho("Да","Да, конечно."))
    precondition(conciseAnswer("Почему небо голубое? Из-за рассеяния света.","почему небо голубое")=="Из-за рассеяния света.")
    print("PASS two-second speech/transcript quiet gate and echo/answer filtering")
}
