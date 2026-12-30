import Foundation
import Observation

/// What the voice reads from: the pages of a book, in order.
struct SpokenBook {
    let count: Int
    /// The text of a page, from 1; nil where it cannot be read.
    let text: @MainActor (Int) async -> String?
}

/// What the voice is saying, as ranges of the pages' own text.
struct SpokenLight: Equatable {
    let sentence: [Int: NSRange]
    var word: [Int: NSRange] = [:]

    /// What of it stands on one page.
    struct Part: Equatable {
        let sentence: NSRange?
        let word: NSRange?
    }

    func part(on page: Int) -> Part { Part(sentence: sentence[page], word: word[page]) }
}

/// Reads one reader window's book aloud, a sentence at a time, from page to page.
@MainActor @Observable
final class ReadingVoice {
    enum State { case idle, loading, speaking, paused }

    /// Pages without a word that are passed over before it says there is nothing to read.
    private static let patience = 20
    /// The one that speaks: two books are not read at once.
    @ObservationIgnored private static weak var speaking: ReadingVoice?

    private(set) var state = State.idle
    /// The page the voice is on.
    private(set) var page: Int?
    private(set) var light: SpokenLight?
    /// The language of the sentence being said.
    private(set) var language = SpokenLanguage.usual
    /// The last start came upon pages with no text.
    private(set) var foundNothing = false
    /// Told when the voice goes to another page: from which, and to which.
    @ObservationIgnored var onPage: ((Int?, Int) -> Void)?

    @ObservationIgnored private var book: SpokenBook?
    @ObservationIgnored private var desk: VoiceDesk?
    @ObservationIgnored private var sentences: [SpokenSentence] = []
    @ObservationIgnored private var index = 0
    @ObservationIgnored private var carried: SpokenSentence?
    @ObservationIgnored private var loaded = 0
    @ObservationIgnored private var pageLanguage: String?
    @ObservationIgnored private var loading: Task<Void, Never>?
    /// The voice or the speed was changed during a pause: the sentence is said again from its beginning.
    @ObservationIgnored private var isStale = false
    /// The sentence came to its end just as the pause was asked for.
    @ObservationIgnored private var isOver = false
    @ObservationIgnored private lazy var mouth = Mouth { [weak self] in self?.hear($0) }

    var isActive: Bool { state != .idle }

    /// Another sound is about to be heard.
    static func hush() { speaking?.pause() }

    /// Reads on from a place in the book: the sentence that stands there is the first.
    func start(_ book: SpokenBook, at place: SpokenPlace, with desk: VoiceDesk) {
        stop()
        (self.book, self.desk) = (book, desk)
        load(place.page, from: place.offset)
    }

    func toggle() {
        switch state {
        case .speaking: pause()
        case .paused: resume()
        case .idle, .loading: break
        }
    }

    func pause() {
        guard state == .speaking else { return }
        mouth.pause()
        state = .paused
    }

    private func resume() {
        takeTurn()
        if isOver { return step(1) }
        guard !isStale else { return say() }
        mouth.resume()
        state = .speaking
    }

    func stop() {
        loading?.cancel()
        mouth.stop()
        (state, page, light, sentences, carried, isStale, isOver, foundNothing) = (.idle, nil, nil, [], nil, false, false, false)
        if Self.speaking === self { Self.speaking = nil }
    }

    func forgetNothing() { foundNothing = false }

    /// The sentence before or after.
    func step(_ direction: Int) {
        guard state == .speaking || state == .paused else { return }
        if sentences.indices.contains(index + direction) {
            index += direction
            say()
        } else if direction > 0 {
            load(loaded + 1)
        } else if loaded > 1 {
            carried = nil
            load(loaded - 1, atEnd: true)
        } else {
            say()
        }
    }

    /// Another voice or speed has been chosen.
    func again() {
        switch state {
        case .speaking: say()
        case .paused: isStale = true
        case .idle, .loading: break
        }
    }

    // MARK: - Pages

    private func load(_ first: Int, from offset: Int = 0, atEnd: Bool = false) {
        guard let book else { return }
        mouth.stop()
        state = .loading
        loading?.cancel()
        loading = Task {
            await desk?.ready()
            var page = first, empty = 0
            while (1...max(book.count, 1)).contains(page), empty < Self.patience {
                let isRead = await read(page, of: book, from: page == first ? offset : 0)
                guard !Task.isCancelled else { return }
                if isRead {
                    index = atEnd ? sentences.count - 1 : 0
                    return say()
                }
                empty += 1
                page += atEnd ? -1 : 1
            }
            let isNothing = light == nil
            stop()
            foundNothing = isNothing
        }
    }

    /// Reads a page's sentences; false where none begins on it.
    private func read(_ page: Int, of book: SpokenBook, from offset: Int) async -> Bool {
        let text = await book.text(page) ?? ""
        var neighbours: [String] = []
        for near in [page - 2, page - 1, page + 1, page + 2] where (1...book.count).contains(near) {
            neighbours.append(await book.text(near) ?? "")
        }
        guard !Task.isCancelled else { return false }
        let reading = SpokenPage.read(text, page: page, neighbours: neighbours, carried: carried, isLast: page == book.count)
        (loaded, carried) = (page, reading.carried)
        pageLanguage = SpokenLanguage.ofPage(text) ?? pageLanguage
        sentences = reading.sentences.filter { sentence in
            sentence.places.last.map { $0.page != page || $0.offset >= offset } ?? false
        }
        return !sentences.isEmpty
    }

    // MARK: - Speech

    private func say() {
        guard sentences.indices.contains(index) else { return }
        let sentence = sentences[index]
        takeTurn()
        (isStale, isOver) = (false, false)
        language = SpokenLanguage.of(sentence.text, onPageIn: pageLanguage)
        light = SpokenLight(sentence: sentence.ranges(of: sentence.all))
        move(to: sentence.places.first?.page)
        state = .speaking
        mouth.say(sentence.text, as: instrument(for: language), speed: desk?.speed ?? SpokenSpeed.usual)
        guard sentences.indices.contains(index + 1) else { return }
        let next = sentences[index + 1].text
        mouth.prepare(next, as: instrument(for: SpokenLanguage.of(next, onPageIn: pageLanguage)), speed: desk?.speed ?? SpokenSpeed.usual)
    }

    private func instrument(for code: String) -> Instrument { desk.map { $0.instrument(of: $0.voice(for: code)) } ?? .mac(nil) }

    private func takeTurn() {
        if Self.speaking !== self { Self.hush() }
        Self.speaking = self
        desk?.stopSample()
    }

    private func hear(_ event: Mouth.Event) {
        if state == .paused, case .finished = event { isOver = true }
        guard state == .speaking, sentences.indices.contains(index) else { return }
        switch event {
        case .word(let range):
            let word = sentences[index].ranges(of: range)
            light?.word = word
            move(to: word.keys.max())
        case .finished:
            step(1)
        }
    }

    private func move(to next: Int?) {
        guard let next, next != page else { return }
        let last = page
        page = next
        onPage?(last, next)
    }
}
