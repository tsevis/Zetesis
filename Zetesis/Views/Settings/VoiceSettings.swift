import SwiftUI

/// Reading aloud: whether it is offered, how fast, and who reads each language.
struct VoiceSettings: View {
    @Environment(LibraryModel.self) private var model

    var body: some View {
        @Bindable var desk = model.voices
        GuideTitle(title: "Reading aloud", text: "Your books, read to you on your Mac. Nothing of them leaves it.")
            .padding(.top, 26)
        SettingsSwitch(icon: "headphones", title: "Read books aloud",
                       text: "Headphones at the foot of the reading room start the voice, at the page you are on or at the words you chose.",
                       isOn: $desk.isOn)
            .onDisappear { desk.stopSample() }
            .onAppear { desk.look() }
            .onChange(of: desk.isOn) { _, on in if !on { ReadingVoice.hush(); desk.stopSample() } }
        if desk.isOn {
            GuideRow(icon: "gauge.with.needle", title: Text("Speed"), text: Text("It can also be changed while the voice reads.")) {
                Picker("Speed", selection: $desk.speed) {
                    ForEach(SpokenSpeed.all, id: \.self) { Text(verbatim: SpokenSpeed.name($0)).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            GuideCard {
                VStack(spacing: 0) {
                    ForEach(AppLanguage.allCases) { language in
                        if language != AppLanguage.allCases.first { Divider() }
                        VoiceRow(language: language)
                    }
                }
            }
            Text("The language of each sentence is recognised by itself. Other languages take the best voice your Mac has for them.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Who reads a language, and a few words to hear them by.
private struct VoiceRow: View {
    @Environment(LibraryModel.self) private var model
    let language: AppLanguage
    @State private var showsMore = false

    var body: some View {
        let desk = model.voices, code = language.rawValue, isSampled = desk.sampled == code
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: VoicePicker.name(of: code)).font(.headline)
                state(of: code)
            }
            Spacer(minLength: 12)
            if desk.better(for: code) != nil || !desk.piper.voices(for: code).isEmpty {
                Button("More Voices…", systemImage: "arrow.down.circle") { showsMore = true }
                    .popover(isPresented: $showsMore, arrowEdge: .bottom) { MoreVoices(code: code) { showsMore = false } }
            }
            if !desk.voices(for: code).isEmpty {
                VoicePicker(code: code).labelsHidden().fixedSize()
                Button { desk.sample(language.sample, in: code) } label: {
                    Image(systemName: isSampled ? "stop.circle.fill" : "play.circle.fill").font(.title2)
                        .foregroundStyle(House.accent).contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .help(isSampled ? String(localized: "Stop") : String(localized: "Hear the voice"))
                .accessibilityLabel(isSampled ? String(localized: "Stop") : String(localized: "Hear the voice"))
            }
        }
        .padding(.vertical, 7)
    }

    /// How good the voice is that reads now, or that a better one is waited for or has come.
    @ViewBuilder private func state(of code: String) -> some View {
        let desk = model.voices
        Group {
            if desk.awaited.contains(code) {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini)
                    Text("Waiting for the new voice")
                }
            } else if desk.arrived.contains(code) {
                Label("The new voice is here", systemImage: "checkmark.circle.fill").foregroundStyle(House.accent)
            } else {
                let voice = desk.voice(for: code)
                switch voice?.quality {
                case .usual where voice?.isPiper == true: Text("Voice of Piper")
                case .usual: Text("Basic voice")
                case .enhanced: Text("Enhanced voice")
                case .premium: Text("Premium voice")
                case nil: Text("No voice on this Mac")
                }
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

private extension AppLanguage {
    /// The first words of Aristotle's Metaphysics.
    var sample: String {
        switch self {
        case .english: "All men by nature desire to know."
        case .greek: "Όλοι οι άνθρωποι από τη φύση τους επιθυμούν τη γνώση."
        case .italian: "Tutti gli uomini per natura desiderano sapere."
        case .german: "Alle Menschen streben von Natur aus nach Wissen."
        case .french: "Tous les hommes désirent naturellement savoir."
        case .spanish: "Todos los hombres desean por naturaleza saber."
        case .portuguese: "Todos os homens desejam, por natureza, saber."
        case .dutch: "Alle mensen streven van nature naar kennis."
        case .ukrainian: "Усі люди від природи прагнуть до знання."
        }
    }
}
