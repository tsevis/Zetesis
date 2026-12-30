import AppKit
import AVFoundation
import Observation

/// Reading aloud, as the person has set it: whether it is offered, the voices of the Mac and of Piper, and how fast they read.
@MainActor @Observable
final class VoiceDesk {
    private static let offKey = "readAloudIsOff", speedKey = "readAloudSpeed", chosenKey = "readAloudVoices"
    /// macOS tells of one change several times.
    private static let settle: Duration = .milliseconds(500)
    /// macOS opens its page of voices for this; elsewhere in System Settings if it moves.
    private static let systemVoices = URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?AX_FEATURE_SPOKENCONTENT")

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
    let piper = PiperShelf()
    @ObservationIgnored private var looking: Task<Void, Never>?
    /// The languages whose better voice the person has gone to download, and those where it has come.
    private(set) var awaited: Set<String> = []
    private(set) var arrived: Set<String> = []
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
        // Back from System Settings, perhaps with a voice.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in
            Task { @MainActor in if self?.awaited.isEmpty == false { self?.look() } }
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
            guard !Task.isCancelled, found.shelf != installed.shelf || found.usual != installed.usual else { return }
            let come = BetterVoice.arrived(from: installed.shelf, to: found.shelf, awaited: awaited)
            installed = found
            guard !come.isEmpty else { return }
            // It was downloaded to be used, whatever was chosen before it.
            chosen = chosen.filter { !come.contains($0.key) }
            awaited.subtract(come)
            arrived.formUnion(come)
        }
    }

    func better(for code: String) -> BetterVoice? { BetterVoice.forLanguage(code, having: installed.shelf) }

    /// Opens the page of System Settings where voices are downloaded, and waits for one of this language.
    func fetchBetter(for code: String) {
        awaited.insert(code)
        if let page = Self.systemVoices { NSWorkspace.shared.open(page) }
    }

    /// The voices are known: they are listed once, soon after the app opens.
    func ready() async {
        while installed.shelf.isEmpty, let looking {
            await looking.value
            if looking == self.looking { return }
        }
    }

    /// The voices of the Mac, and then those of Piper.
    private var shelf: [AppVoice] { installed.shelf + piper.here.map(\.asAppVoice) }

    func voices(for code: String) -> [AppVoice] { shelf.filter { $0.code == code } }

    func voice(for code: String) -> AppVoice? {
        AppVoice.pick(for: code, from: shelf, chosen: chosen[code], usual: installed.usual[code])
    }

    /// What says the words for one of the list.
    func instrument(of voice: AppVoice?) -> Instrument {
        guard let voice else { return .mac(nil) }
        guard let model = piper.model(of: voice.id) else { return .mac(installed.instruments[voice.id]) }
        let instead = AppVoice.pick(for: voice.code, from: installed.shelf, chosen: nil, usual: installed.usual[voice.code])
        return .piper(model, instead: instead.flatMap { installed.instruments[$0.id] })
    }

    /// Downloads a voice of Piper's. It was asked for to be used, so it then reads its language.
    func fetch(_ voice: PiperVoice) {
        piper.fetch(voice) { [weak self] in self?.choose(voice.id, for: voice.code) }
    }

    func remove(_ voice: PiperVoice) {
        if sampled == voice.code { stopSample() }
        if chosen[voice.code] == voice.id { choose(nil, for: voice.code) }
        piper.remove(voice)
    }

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
