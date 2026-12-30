import AVFoundation

/// What says a sentence: a voice of the Mac, or one of Piper's with the Mac's to take its place if it fails.
enum Instrument {
    case mac(AVSpeechSynthesisVoice?)
    case piper(URL, instead: AVSpeechSynthesisVoice?)
}

/// The voice, one saying at a time: a new one takes the place of the last, whose end is then no news.
@MainActor
final class Mouth: NSObject, AVSpeechSynthesizerDelegate {
    enum Event: Sendable {
        case word(NSRange)
        case finished
    }

    private let synthesizer = AVSpeechSynthesizer()
    private lazy var piper = PiperMouth { [weak self] in self?.heard($0) }
    private var saying: AVSpeechUtterance?
    /// What is said when the pause ends, where Piper failed during it.
    private var waiting: (() -> Void)?
    private let heard: (Event) -> Void

    init(heard: @escaping (Event) -> Void) {
        self.heard = heard
        super.init()
        synthesizer.delegate = self
    }

    func say(_ text: String, as instrument: Instrument, speed: Double) {
        stop()
        switch instrument {
        case .mac(let voice): say(text, by: voice, speed: speed)
        case .piper(let model, let instead):
            piper.say(PiperMouth.Saying(text: text, model: model, speed: speed)) { [weak self] isPaused in
                let say = { [weak self] in _ = self?.say(text, by: instead, speed: speed) }
                if isPaused { self?.waiting = say } else { say() }
            }
        }
    }

    /// The sentence that comes next, so that it is ready in time. The Mac's voices need no such thing.
    func prepare(_ text: String, as instrument: Instrument, speed: Double) {
        if case .piper(let model, _) = instrument { piper.prepare(PiperMouth.Saying(text: text, model: model, speed: speed)) }
    }

    private func say(_ text: String, by voice: AVSpeechSynthesisVoice?, speed: Double) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = SpokenSpeed.rate(speed)
        saying = utterance
        synthesizer.speak(utterance)
    }

    func stop() {
        piper.stop()
        (saying, waiting) = (nil, nil)
        if synthesizer.isSpeaking || synthesizer.isPaused { synthesizer.stopSpeaking(at: .immediate) }
    }

    func pause() {
        if piper.isActive { piper.pause() } else { synthesizer.pauseSpeaking(at: .immediate) }
    }

    func resume() {
        if let waiting {
            self.waiting = nil
            waiting()
        } else if piper.isActive {
            piper.resume()
        } else {
            synthesizer.continueSpeaking()
        }
    }

    private func hear(_ event: Event, of id: ObjectIdentifier) {
        guard let saying, ObjectIdentifier(saying) == id else { return }
        if case .finished = event { self.saying = nil }
        heard(event)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange, utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.hear(.word(range), of: id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.hear(.finished, of: id) }
    }
}
