import SwiftUI

/// The voices a language can have besides those that are here: Apple's, which macOS lets only the person download, and Piper's.
struct MoreVoices: View {
    @Environment(LibraryModel.self) private var model
    let code: String
    let close: () -> Void

    var body: some View {
        let desk = model.voices, better = desk.better(for: code), voices = desk.piper.voices(for: code)
        VStack(alignment: .leading, spacing: 12) {
            if let better {
                AppleSteps(language: VoicePicker.name(of: code), voice: better) {
                    close()
                    desk.fetchBetter(for: code)
                }
            }
            if better != nil, !voices.isEmpty { Divider().padding(.vertical, 4) }
            if !voices.isEmpty {
                Text("Free voices from Piper").font(.system(size: 17, weight: .semibold, design: .serif))
                ForEach(voices) { PiperRow(voice: $0) }
                Text("They come from huggingface.co, and then read here without the internet. Apple’s better voices usually sound more natural.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(width: 380)
        .tint(House.accent)
    }
}

/// The steps to a better voice from Apple.
private struct AppleSteps: View {
    let language: String
    let voice: BetterVoice
    let open: () -> Void

    private var called: String {
        voice.name + " (" + (voice.quality == .premium ? String(localized: "premium") : String(localized: "enhanced")) + ")"
    }

    var body: some View {
        Text("A more natural voice, free from Apple").font(.system(size: 17, weight: .semibold, design: .serif))
        step(1, Text("In System Settings, go to Accessibility → Spoken Content."))
        step(2, Text("Open the list of voices beside System voice."))
        step(3, Text("Under \(language), download \(called)."))
        Text("Come back when it has downloaded: Zetesis finds it and reads with it by itself.")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Button("Open System Settings", action: open).buttonStyle(.borderedProminent).frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func step(_ number: Int, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(number, format: .number).font(.callout.bold()).monospacedDigit().foregroundStyle(.white)
                .frame(width: 22, height: 22).background(House.accent, in: Circle())
            text.fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One of Piper's voices: to download, on its way, or here.
private struct PiperRow: View {
    @Environment(LibraryModel.self) private var model
    let voice: PiperVoice

    var body: some View {
        let desk = model.voices, piper = desk.piper
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: voice.name + place).font(.headline)
                if let trouble = piper.troubles[voice.id] {
                    Text(verbatim: trouble).font(.callout).foregroundStyle(House.accent).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(verbatim: voice.size.formatted(.byteCount(style: .file)) + " · " + voice.licence).font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let part = piper.coming[voice.id] {
                ProgressView(value: part).frame(width: 90)
                Button("Cancel") { piper.stop(voice) }
            } else if piper.here.contains(voice) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(House.accent).accessibilityLabel("On this Mac")
                Button("Remove") { desk.remove(voice) }
            } else {
                Button("Download") { desk.fetch(voice) }
            }
        }
    }

    private var place: String {
        let country = voice.language.split(separator: "-").last.map(String.init) ?? ""
        return AppVoice.manyLands.contains(voice.code) ? " (\(country))" : ""
    }
}
