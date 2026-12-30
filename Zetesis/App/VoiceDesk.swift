import AVFoundation
import Observation

/// Reading aloud, as the person has set it: whether it is offered, the voices of the Mac and how fast they read.
@MainActor @Observable
final class VoiceDesk {
    private static let offKey = "readAloudIsOff", speedKey = "readAloudSpeed", chosenKey = "readAloudVoices"
    /// macOS tells of one change several times.
    private static let settle: Duration = .milliseconds(500)
    /// macOS opens its page of voices for this; elsewhere in System Settings if it moves.
    static let systemVoices = URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?SpokenContent")

    var isOn = !UserDefaults.standard.bool(forKey: VoiceDesk.offKey) {
        didSet { UserDefaults.standard.set(!isOn, forKey: Self.offKey) }
    }
    var speed = UserDefaults.standard.object(forKey: VoiceDesk.speedKey) as? Double ?? SpokenSpeed.usual {
        didSet { UserDefaults.standard.set(speed, forKey: Self.speedKey) }
    }
    /// The voice chosen for a language; the languages not in it take the best voice there is.
    private(set) var chosen = UserDefaults.standard.dictionary(forKey: VoiceDesk.chosenKey) as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(chosen, forKey: Self.chosenKey) }
    }
    private var installed = InstalledVoices()
    @ObservationIgnored private var looking: Task<Void, Never>?
    /// The language whose sample is being said.
    private(set) var sampled: String?
    @ObservationIgnored private lazy var sampler = Mouth { [weak self] event in
        guard case .finished = event else { return }
        self?.sampled = nil
    }

    init() {
        // macOS waits for whoever hears this, and the list of voices waits for macOS: nothing is asked here, and
        // nobody is kept waiting (no queue), or both would wait for ever.
        NotificationCenter.default.addObserver(forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: nil) { [weak self] _ in
            Task { @MainActor in self?.look() }
        }
        look()
    }

    /// Lists the voices again: one may have been downloaded meanwhile. Several requests together are one.
    func look() {
        looking?.cancel()
        looking = Task {
            if !installed.shelf.isEmpty { try? await Task.sleep(for: Self.settle) }
            guard !Task.isCancelled else { return }
            let found = await InstalledVoices.list()
            if !Task.isCancelled, found.shelf != installed.shelf || found.usual != installed.usual { installed = found }
        }
    }

    /// The voices are known: they are listed once, soon after the app opens.
    func ready() async {
        while installed.shelf.isEmpty, let looking {
            await looking.value
            if looking == self.looking { return }
        }
    }

    func voices(for code: String) -> [AppVoice] { installed.shelf.filter { $0.code == code } }

    func voice(for code: String) -> AppVoice? {
        AppVoice.pick(for: code, from: installed.shelf, chosen: chosen[code], usual: installed.usual[code])
    }

    /// The Mac's own voice behind one of the list.
    func instrument(of voice: AppVoice?) -> AVSpeechSynthesisVoice? { voice.flatMap { installed.instruments[$0.id] } }

    /// Nil goes back to the best voice there is.
    func choose(_ id: String?, for code: String) {
        chosen = id.map { chosen.merging([code: $0]) { _, new in new } } ?? chosen.filter { $0.key != code }
    }

    func sample(_ text: String, in code: String) {
        let isStopping = sampled == code
        stopSample()
        guard !isStopping, let voice = voice(for: code) else { return }
        ReadingVoice.hush()
        sampled = code
        sampler.say(text, as: instrument(of: voice), speed: speed)
    }

    func stopSample() {
        sampler.stop()
        sampled = nil
    }
}

/// The voices of the Mac, as they were when last listed. Asking macOS for any of this can take long, or for ever
/// while it changes them, so it is asked on a queue of its own and never on the main thread.
private struct InstalledVoices: @unchecked Sendable {
    // Unchecked for these: they are only made on the queue, and only read after.
    var instruments: [String: AVSpeechSynthesisVoice] = [:]
    var shelf: [AppVoice] = []
    /// The voice macOS itself uses for a language.
    var usual: [String: String] = [:]

    private static let queue = DispatchQueue(label: "com.tsevis.zetesis.voices", qos: .userInitiated)

    static func list() async -> InstalledVoices {
        await withCheckedContinuation { answer in queue.async { answer.resume(returning: now()) } }
    }

    private static func now() -> InstalledVoices {
        let all = AVSpeechSynthesisVoice.speechVoices()
        let shelf = AppVoice.shelf(all.map {
            AppVoice(id: $0.identifier, name: $0.name, language: $0.language, quality: AppVoice.Quality(rawValue: $0.quality.rawValue) ?? .usual)
        })
        let usual = Set(shelf.map(\.code)).reduce(into: [:]) { $0[$1] = AVSpeechSynthesisVoice(language: $1)?.identifier }
        return InstalledVoices(instruments: Dictionary(all.map { ($0.identifier, $0) }) { first, _ in first }, shelf: shelf, usual: usual)
    }
}

/// The Mac's voice, one saying at a time: a new one takes the place of the last, whose end is then no news.
@MainActor
final class Mouth: NSObject, AVSpeechSynthesizerDelegate {
    enum Event: Sendable {
        case word(NSRange)
        case finished
    }

    private let synthesizer = AVSpeechSynthesizer()
    private var saying: AVSpeechUtterance?
    private let heard: (Event) -> Void

    init(heard: @escaping (Event) -> Void) {
        self.heard = heard
        super.init()
        synthesizer.delegate = self
    }

    func say(_ text: String, as voice: AVSpeechSynthesisVoice?, speed: Double) {
        stop()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = SpokenSpeed.rate(speed)
        saying = utterance
        synthesizer.speak(utterance)
    }

    func stop() {
        saying = nil
        if synthesizer.isSpeaking || synthesizer.isPaused { synthesizer.stopSpeaking(at: .immediate) }
    }

    func pause() { synthesizer.pauseSpeaking(at: .immediate) }
    func resume() { synthesizer.continueSpeaking() }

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
