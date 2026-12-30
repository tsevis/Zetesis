import Foundation

/// A voice of the Piper project that Zetesis can download: each is a file, free for any use, with the sum it must have.
struct PiperVoice: Identifiable, Equatable, Sendable {
    /// One of the two files of a voice.
    struct File: Equatable, Sendable {
        let name: String
        let address: URL
        let bytes: Int64
        let sha256: String
    }

    static let host = "huggingface.co"
    /// Hugging Face hands the large files out from its other addresses.
    static let hosts = [host, "hf.co"]
    static let model = "voice.onnx", setup = "voice.onnx.json"
    /// The voices as they were on one day, so that a file never changes under its sum.
    private static let edition = "b35e8d70c72a6e090b48d2886a80bce91d8a9593"
    private static let prefix = "piper."

    let name: String
    /// With its country: "en-GB".
    let language: String
    let licence: String
    /// Where the voice is among Piper's, and the size and sum of its two files.
    private let path: String
    private let bytes: Int64, sum: String
    private let setupBytes: Int64, setupSum: String

    var id: String { Self.prefix + folder }
    var code: String { SpokenLanguage.code(language) }
    /// Its folder on the Mac, in plain letters.
    var folder: String { language + "-" + name.lowercased().folding(options: .diacriticInsensitive, locale: nil) }
    var size: Int64 { bytes + setupBytes }
    /// As one of the voices to choose from. It is not taken before those of the Mac unless it is chosen.
    var asAppVoice: AppVoice { AppVoice(id: id, name: name, language: language, quality: .usual) }

    static func isOne(_ id: String) -> Bool { id.hasPrefix(prefix) }

    var files: [File] {
        [(Self.setup, ".json", setupBytes, setupSum), (Self.model, "", bytes, sum)].compactMap { name, ending, bytes, sum in
            var parts = URLComponents()
            (parts.scheme, parts.host, parts.path) = ("https", Self.host, "/rhasspy/piper-voices/resolve/\(Self.edition)/\(path).onnx\(ending)")
            return parts.url.map { File(name: name, address: $0, bytes: bytes, sha256: sum) }
        }
    }

    static func all(for code: String) -> [PiperVoice] { all.filter { $0.code == code } }

    static let all: [PiperVoice] = [
        .init(name: "Rapunzelina", language: "el-GR", licence: "CC0", path: "el/el_GR/rapunzelina/medium/el_GR-rapunzelina-medium",
              bytes: 63_221_984, sum: "02d4d1ad78f26f6931672536b77034efdc55dbc827ce3cdbedec14fbf8d0288d",
              setupBytes: 6_119, setupSum: "b612d17c62dd01b48ccfa9b0b11ab147ec50eb3802dd4f76e6a6838900b018c1"),
        .init(name: "Kristin", language: "en-US", licence: "Public domain", path: "en/en_US/kristin/medium/en_US-kristin-medium",
              bytes: 63_531_379, sum: "5849957f929cbf720c258f8458692d6103fff2f0e3d3b19c8259474bb06a18d4",
              setupBytes: 4_968, setupSum: "5681426d4aead22195de70531eeeeddb46493cfaffc5764b2ea3db73428b651c"),
        .init(name: "Joe", language: "en-US", licence: "CC0", path: "en/en_US/joe/medium/en_US-joe-medium",
              bytes: 63_221_984, sum: "abf4b998e34045cbd00eaf050de2de620f81ded6eb8b85a24b022a1c2b3f08d2",
              setupBytes: 6_284, setupSum: "9b91a652090ffa8a49e36569afa9acc8ead2b3a22a950e8e6ca11914f3e85d56"),
        .init(name: "Cori", language: "en-GB", licence: "Public domain", path: "en/en_GB/cori/high/en_GB-cori-high",
              bytes: 114_219_352, sum: "470b4dd634c98f8a4850d7626ffc3dfc90774628eeef6605a6dd8f88f30a5903",
              setupBytes: 4_963, setupSum: "9e7fb5b5671612c22f3c81cbe46c1ae87b031a4632bcb509e499dad6f1e2adec"),
        .init(name: "Paola", language: "it-IT", licence: "CC0", path: "it/it_IT/paola/medium/it_IT-paola-medium",
              bytes: 63_221_984, sum: "f9b8658aa8c01f8280aa88488f6e7643a639b6225a81514c40440a01f6364a20",
              setupBytes: 6_114, setupSum: "10e46e8534dd2d4051f1534ba6542f189f854454acea44a6d45ff464a83260fa"),
        .init(name: "Kerstin", language: "de-DE", licence: "CC0", path: "de/de_DE/kerstin/medium/de_DE-kerstin-medium",
              bytes: 63_221_984, sum: "c56d70475fb99248a20e60dafbcd107475e60d7e01deec18ba65201d288d015d",
              setupBytes: 6_390, setupSum: "cf620f4fa16400f7e49d16b08fda3979d50f12d245870c0657e3b2e7ebf05081"),
        .init(name: "Thorsten", language: "de-DE", licence: "CC0", path: "de/de_DE/thorsten/medium/de_DE-thorsten-medium",
              bytes: 63_221_984, sum: "fd270eb3d1ebf91d763f8a0f949b1b1bebdfefaea18c3aaf8577dd34536e064f",
              setupBytes: 6_455, setupSum: "e5bb7410dcbbcc0be6f4544f6bc66612b315ab5cb3099ec44bb46d860bc7cca9"),
        .init(name: "Siwis", language: "fr-FR", licence: "CC BY 4.0", path: "fr/fr_FR/siwis/medium/fr_FR-siwis-medium",
              bytes: 63_221_984, sum: "b1d946fd68d0347155fa59bce0a018924abbef3c1561181db45ca463d83963ef",
              setupBytes: 6_369, setupSum: "3b3efdbcdcae930c40d8255527170ec5c87bf05e510b67f53d75fd028df40f43"),
        .init(name: "Gilles", language: "fr-FR", licence: "CC0", path: "fr/fr_FR/gilles/medium/fr_FR-gilles-medium",
              bytes: 63_221_984, sum: "a1708d16f17f16739921c50bec68178483f5e345d2b98109e3e7043843825cd5",
              setupBytes: 6_390, setupSum: "e52bc9064a48cea72e32c638b43e761b51160a915dd34be3e63057836e576e8b"),
        .init(name: "Davefx", language: "es-ES", licence: "CC0", path: "es/es_ES/davefx/medium/es_ES-davefx-medium",
              bytes: 63_221_984, sum: "d2c9224e122321aac3c33343957fff4d0f465226cb74c66b0f520ca3f8c0dd07",
              setupBytes: 6_175, setupSum: "7d82d069eccca0f87963bd23c33166fe1ef6d24a6b231543931bfe692397f256"),
        .init(name: "Ald", language: "es-MX", licence: "Unlicense", path: "es/es_MX/ald/medium/es_MX-ald-medium",
              bytes: 63_221_984, sum: "6ca4b9bc22b3fa19792c212822186fa0f34cb73c1bdced6be83e4038aa946e10",
              setupBytes: 6_173, setupSum: "94bd0137c7736b2b13ec5c04943e4a0a121b2793ad4bf20c64d625365839edc9"),
        .init(name: "Tugão", language: "pt-PT", licence: "CC0", path: "pt/pt_PT/tugão/medium/pt_PT-tugão-medium",
              bytes: 63_221_984, sum: "f90d87efaa88ba0d24018f7e74a0ea3feeddeb407bf46332322a3824e9451219",
              setupBytes: 6_280, setupSum: "511b014b3baeeb7dabc0c96b35ebdc1a039e9436f6912ec94cd85e6a7a6a533e"),
        .init(name: "Faber", language: "pt-BR", licence: "CC0", path: "pt/pt_BR/faber/medium/pt_BR-faber-medium",
              bytes: 63_221_984, sum: "75e913eb463db0b6ac7ddf68d3e4c9ac19ace36dc3b710a81039b448352b8ffc",
              setupBytes: 6_257, setupSum: "6b6801319e5a70aa4d75c63343515f55d1cd671ecd1ac511586bc16216812261"),
        .init(name: "Ronnie", language: "nl-NL", licence: "CC0", path: "nl/nl_NL/ronnie/medium/nl_NL-ronnie-medium",
              bytes: 63_221_984, sum: "c6b69203247c9ff9aaadf59ec51147fffb16bb2c2892eb92d5b75d2f9d096622",
              setupBytes: 6_291, setupSum: "bc75a8810d25fe8e12f44b70f5964913ab7ffbc253cf342d82ed8f112cc527b8"),
        .init(name: "Nathalie", language: "nl-BE", licence: "CC0", path: "nl/nl_BE/nathalie/medium/nl_BE-nathalie-medium",
              bytes: 63_221_984, sum: "2f12aea027806c24a0e9fb00080d2ee4cb0954604cc74e2fcdfe40b5d1015a09",
              setupBytes: 6_251, setupSum: "eb3acc456a61317d72c34a5ca97a047e60a6e7b8b31a9b9cb9318d5217374034"),
        .init(name: "Lada", language: "uk-UA", licence: "Apache 2.0", path: "uk/uk_UA/lada/medium/uk_UA-lada-medium",
              bytes: 63_221_984, sum: "12a880820fa1088643a46c8d483624ca7df7bdca945c3496f5f9fa4386c75317",
              setupBytes: 6_159, setupSum: "75fd595669f0777880f9a0d9d6548151ffe827e799fb67a069ce50af90a1993a"),
        .init(name: "Mykyta", language: "uk-UA", licence: "Apache 2.0", path: "uk/uk_UA/mykyta/high/uk_UA-mykyta-high",
              bytes: 114_204_024, sum: "081d253cd246d7d4d698c6dd147b74cad498dafd213527887a3a490519138243",
              setupBytes: 4_904, setupSum: "b5db6b4efb02d4a0e8f128253fd64e82dfa72d1105e9060b0c6fd9610eec6a4f"),
    ]
}
