import Foundation

/// The kind of processor in this Mac.
enum Chip {
    static let isAppleSilicon: Bool = {
        var isOn: Int32 = 0, size = MemoryLayout<Int32>.size
        return sysctlbyname("hw.optional.arm64", &isOn, &size, nil, 0) == 0 && isOn == 1
    }()

    /// The program is made for the processor. One for Intel alone would need Rosetta, which a Mac may not have.
    static func runs(_ program: URL, onAppleSilicon isAppleSilicon: Bool = isAppleSilicon) -> Bool {
        let made = CFBundleCopyExecutableArchitecturesForURL(program as CFURL) as? [Int] ?? []
        return made.contains(Int(isAppleSilicon ? CPU_TYPE_ARM64 : CPU_TYPE_X86_64))
    }
}
