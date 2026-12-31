import Foundation
import Testing
@testable import Zetesis

/// Which copy of AnaZetesis its button opens. macOS put a built copy first, and the button opened that one.
struct InstalledSiblingTests {
    private let folders = [URL(filePath: "/Applications", directoryHint: .isDirectory), URL(filePath: "/Users/me/Applications", directoryHint: .isDirectory)]
    private let built = URL(filePath: "/Users/me/Code/build/AnaZetesis.app", directoryHint: .isDirectory)

    @Test(arguments: ["/Applications/AnaZetesis.app", "/Applications/Library/AnaZetesis.app", "/Users/me/Applications/AnaZetesis.app"])
    func theInstalledCopyComesBeforeABuiltOne(path: String) {
        let installed = URL(filePath: path, directoryHint: .isDirectory)
        #expect(Sibling.installed(among: [built, installed], folders: folders) == installed)
    }

    @Test func aCopyElsewhereIsBetterThanNone() {
        #expect(Sibling.installed(among: [built], folders: folders) == built)
        #expect(Sibling.installed(among: [], folders: folders) == nil)
    }
}
