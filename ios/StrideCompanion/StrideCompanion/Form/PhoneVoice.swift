//
//  PhoneVoice.swift
//  The phone saying a cue, when the treadmill won't: no Home Assistant voice,
//  coach turned off there, or no treadmill paired. Music ducks under it.
//

import AVFoundation

final class PhoneVoice: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()

    override init() {
        super.init()
        synth.delegate = self
    }

    /// Let the music come back up once the line is said.
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func say(_ line: String) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? session.setActive(true)
        let u = AVSpeechUtterance(string: line)
        u.voice = AVSpeechSynthesisVoice(language: Locale.current.language.languageCode.map { "\($0.identifier)-\(Locale.current.region?.identifier ?? "GB")" })
            ?? AVSpeechSynthesisVoice(language: "en-GB")
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05
        synth.speak(u)
    }

    func stop() {
        synth.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// A click at a step rate, for a minute after a cadence cue: put a foot down on each.
/// Played as media, so the silent switch doesn't hide it.
final class Metronome {
    private var task: Task<Void, Never>?
    private let player: AVAudioPlayer? = try? AVAudioPlayer(data: Metronome.click())

    func start(spm: Double, seconds: Double = 60) {
        stop()
        guard spm > 60, let player else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        player.prepareToPlay()
        let interval = Duration.seconds(60 / spm)
        task = Task {
            let clock = ContinuousClock()
            var next = clock.now
            let end = next + .seconds(seconds)
            while next < end, !Task.isCancelled {
                player.currentTime = 0
                player.play()
                next += interval
                try? await clock.sleep(until: next)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    /// 25 ms of a 1.8 kHz tone, falling away: a short, clear tick, as a WAV.
    private static func click() -> Data {
        let rate = 44_100, count = rate / 40
        var d = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let bytes = count * 2
        d.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36 + bytes)); d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); put(UInt32(bytes))
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            put(Int16(sin(2 * .pi * 1800 * t) * exp(-t * 180) * 28_000))
        }
        return d
    }
}
