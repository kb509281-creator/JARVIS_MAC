import Foundation
import AVFoundation

// The original local Dmitri voice, with modest pitch and presence shaping.
// No actor recordings, no imitation model and no new voice downloads.
@MainActor final class VoicePlayback {
    static let pace:Float=0.95
    static let pitch:Float = -115
    private let engine=AVAudioEngine(), node=AVAudioPlayerNode(), tone=AVAudioUnitTimePitch(), eq=AVAudioUnitEQ(numberOfBands:3)
    private var done=false
    func play(_ url:URL) async throws {
        let file=try AVAudioFile(forReading:url)
        tone.rate=Self.pace;tone.pitch=Self.pitch;tone.overlap=8
        let bands=eq.bands
        bands[0].filterType = .highPass;bands[0].frequency=75;bands[0].bypass=false
        bands[1].filterType = .parametric;bands[1].frequency=190;bands[1].bandwidth=1.1;bands[1].gain=1.8;bands[1].bypass=false
        bands[2].filterType = .highShelf;bands[2].frequency=3700;bands[2].gain = -1.2;bands[2].bypass=false
        eq.globalGain = -1
        for n in [node,tone,eq]{engine.attach(n)}
        engine.connect(node,to:tone,format:file.processingFormat)
        engine.connect(tone,to:eq,format:file.processingFormat)
        engine.connect(eq,to:engine.mainMixerNode,format:file.processingFormat)
        try engine.start()
        done=false
        node.scheduleFile(file,at:nil,completionCallbackType:.dataPlayedBack){[weak self] _ in Task{@MainActor in self?.done=true}}
        node.play()
        defer{stop()}
        let seconds=Double(file.length)/file.processingFormat.sampleRate/Double(Self.pace)
        let deadline=Date().addingTimeInterval(seconds+3)
        while !done && !Task.isCancelled && Date()<deadline{
            try await Task.sleep(nanoseconds:50_000_000)
        }
    }
    func stop(){done=true;node.stop();engine.stop()}
}
