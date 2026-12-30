import SwiftUI

/// What the voice can be told while it reads: over the slip at the foot of the room, for as long as it speaks.
struct VoiceBar: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let voice: ReadingVoice
    /// Goes back to the page being read; nil while it is in view.
    let comeBack: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            button("backward.end.fill", "Previous Sentence") { voice.step(-1) }
            Button(action: voice.toggle) {
                Image(systemName: voice.state == .paused ? "play.fill" : "pause.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(House.accent, in: Circle())
                    .contentShape(Circle())
            }
            .help(voice.state == .paused ? String(localized: "Go On Reading") : String(localized: "Pause"))
            .accessibilityLabel(voice.state == .paused ? String(localized: "Go On Reading") : String(localized: "Pause"))
            button("forward.end.fill", "Next Sentence") { voice.step(1) }
            Divider().frame(height: 18)
            speeds
            voices
            if let comeBack {
                Button("Back to the Voice", systemImage: "arrow.uturn.backward", action: comeBack)
                    .foregroundStyle(House.accent)
                    .transition(.opacity)
            }
            Divider().frame(height: 18)
            button("xmark", "Stop Reading", action: voice.stop)
        }
        .buttonStyle(.plain)
        .font(.callout.weight(.medium))
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
    }

    private var speeds: some View {
        @Bindable var desk = model.voices
        return Menu {
            Picker("Speed", selection: $desk.speed) {
                ForEach(SpokenSpeed.all, id: \.self) { Text(verbatim: SpokenSpeed.name($0)).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Text(verbatim: SpokenSpeed.name(desk.speed)).monospacedDigit()
        }
        .menuStyle(.button)
        .fixedSize()
        .help("Speed")
        .accessibilityLabel("Speed")
        .accessibilityValue(SpokenSpeed.name(desk.speed))
    }

    private var voices: some View {
        Menu {
            VoicePicker(code: voice.language).pickerStyle(.inline)
            Divider()
            Button("Voices in Settings…") {
                openWindow(id: "main")
                model.settingsPage = .language
            }
        } label: {
            Label {
                Text(verbatim: model.voices.voice(for: voice.language)?.label ?? VoicePicker.name(of: voice.language)).lineLimit(1)
            } icon: {
                Image(systemName: "person.wave.2")
            }
            .labelStyle(.titleAndIcon)
        }
        .menuStyle(.button)
        .fixedSize()
        .help("Voice")
        .accessibilityLabel("Voice")
    }

    private func button(_ symbol: String, _ name: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 22, height: 26).contentShape(Rectangle()) }
            .help(name)
            .accessibilityLabel(name)
    }
}

/// The voices of one language, to choose from.
struct VoicePicker: View {
    @Environment(LibraryModel.self) private var model
    let code: String

    var body: some View {
        let desk = model.voices
        Picker(selection: Binding { desk.voice(for: code)?.id } set: { desk.choose($0, for: code) }) {
            ForEach(desk.voices(for: code)) { Text(verbatim: $0.label).tag(Optional($0.id)) }
        } label: {
            Text(verbatim: Self.name(of: code))
        }
    }

    /// A language's name, in the language of the buttons.
    static func name(of code: String) -> String { AppLanguage.name(of: code) }
}

extension AppVoice {
    /// The languages spoken in several countries.
    static let manyLands: Set<String> = ["en", "fr", "es", "pt", "nl"]

    /// Its name, with the country where the language is spoken in several, and how good it is.
    var label: String {
        let country = language.split(separator: "-").last.map(String.init) ?? ""
        let place = Self.manyLands.contains(code) && country != code ? " (\(country))" : ""
        let called = isSiri ? "Siri · \(bareName)" : bareName
        switch quality {
        case .usual: return called + place + (isPiper ? " · Piper" : "")
        case .enhanced: return called + place + " · " + String(localized: "enhanced")
        case .premium: return called + place + " · " + String(localized: "premium")
        }
    }
}

/// The headphones at the foot of the room: they start the voice, or put it away.
struct VoiceFoot: View {
    let voice: ReadingVoice
    let start: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Divider().frame(height: 14)
            Button { if voice.isActive { voice.stop() } else { start() } } label: {
                Image(systemName: "headphones").foregroundStyle(voice.isActive ? House.accent : .primary)
                    .frame(width: 18, height: 16).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("r", modifiers: [.command, .option])
            .help(voice.isActive ? String(localized: "Stop Reading") : String(localized: "Read Aloud"))
            .accessibilityLabel(voice.isActive ? String(localized: "Stop Reading") : String(localized: "Read Aloud"))
        }
    }
}
