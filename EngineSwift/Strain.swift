import Foundation

/// When the Mac is hot, short of memory or saving its battery, the work of hours waits.
struct Strain: Sendable {
    private static let critical: Int32 = 4
    private static let lookEvery = 60.0

    /// The Mac itself.
    static let ofMac = Strain {
        let info = ProcessInfo.processInfo
        return info.isLowPowerModeEnabled || [.serious, .critical].contains(info.thermalState) || memoryPressure >= critical
    }

    let isStrained: @Sendable () -> Bool
    var pause = lookEvery

    init(_ isStrained: @escaping @Sendable () -> Bool) { self.isStrained = isStrained }

    /// 1 is normal, 2 a warning, 4 critical.
    private static var memoryPressure: Int32 {
        var level: Int32 = 0, size = MemoryLayout<Int32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 ? level : 0
    }

    /// Returns when it is over, or when there is something else to do.
    func wait(_ journal: Journal, thenPhase phase: String, orUntil shouldStop: () -> Bool) {
        guard isStrained() else { return }
        journal.note("the Mac is hot, short of memory or saving power: the long work waits")
        say("@phase resting")
        while isStrained(), !shouldStop() { usleep(UInt32(pause * 1e6)) }
        journal.note("the long work goes on")
        say("@phase \(phase)")
    }
}
