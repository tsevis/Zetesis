import AVFoundation

/// Says sentences with Piper's voices: the sound of each is made whole and then played, and its words told in their time.
@MainActor
final class PiperMouth: NSObject, AVAudioPlayerDelegate {
    struct Saying: Hashable {
        let text: String
        let model: URL
        let speed: Double
    }

    /// One Piper for every window and for the samples in Settings.
    private static let engine = PiperEngine()
    private static let tick: Duration = .milliseconds(30)

    private(set) var isActive = false
    private var isPaused = false
    /// The sentence being said and the one after it.
    private var made: [(saying: Saying, speech: Task<PiperSpeech, Error>)] = []
    private var player: AVAudioPlayer?
    private var saying: Task<Void, Never>?
    private let heard: (Mouth.Event) -> Void

    init(heard: @escaping (Mouth.Event) -> Void) { self.heard = heard }

    func prepare(_ next: Saying) { _ = speech(of: next) }

    /// - Parameter failed: told if there is no sound, and whether it was paused meanwhile.
    func say(_ next: Saying, failed: @escaping (Bool) -> Void) {
        stop()
        isActive = true
        // Those passed over are not made.
        made.filter { $0.saying != next }.forEach { $0.speech.cancel() }
        made = made.filter { $0.saying == next }
        let speech = speech(of: next)
        saying = Task {
            do {
                let made = try await speech.value
                guard !Task.isCancelled else { return }
                let player = try AVAudioPlayer(data: made.sound)
                player.delegate = self
                self.player = player
                if !isPaused, !player.play() { throw CocoaError(.featureUnsupported) }
                await tell(made.words, of: player)
            } catch {
                guard !Task.isCancelled else { return }
                made = made.filter { $0.saying != next }
                let wasPaused = isPaused
                stop()
                failed(wasPaused)
            }
        }
    }

    func stop() {
        saying?.cancel()
        player?.stop()
        (saying, player, isActive, isPaused) = (nil, nil, false, false)
    }

    func pause() {
        isPaused = true
        player?.pause()
    }

    func resume() {
        isPaused = false
        player?.play()
    }

    private func speech(of saying: Saying) -> Task<PiperSpeech, Error> {
        if let ready = made.first(where: { $0.saying == saying }) { return ready.speech }
        let speech = Task { try await Self.engine.say(saying.text, with: saying.model, speed: saying.speed) }
        made.append((saying, speech))
        return speech
    }

    private func tell(_ words: [PiperSpeech.Word], of player: AVAudioPlayer) async {
        var next = 0
        while next < words.count, !Task.isCancelled {
            let now = player.currentTime
            if let last = words[next...].lastIndex(where: { $0.start <= now }) {
                heard(.word(words[last].range))
                next = last + 1
            }
            try? await Task.sleep(for: Self.tick)
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor in
            guard let mine = self.player, ObjectIdentifier(mine) == id else { return }
            stop()
            heard(.finished)
        }
    }
}
