import Foundation
@testable import ParasiteLauncherKit
import Testing

struct OldReleasesTests {
    let folder: TestFolder
    init() throws { folder = try TestFolder() }

    @Test func onlyVersionsNoProfileUses() throws {
        for path in ["pe1/0.17.2/x", "pe1/0.17.3/x", "pe1/0.9.0/x", "pe1/.unpack-1/x", "pe2/0.4.0/x"] {
            try folder.write("x", to: path)
        }
        let unused = OldReleases.unused(in: folder.url, inUse: [.parasiteEve: ["0.17.3"], .parasiteEve2: ["0.4.0"]])
        #expect(unused.map(\.version) == ["0.9.0", "0.17.2"], "oldest first, the one in use and the unpack in progress stay")
        try OldReleases.remove(unused)
        #expect(!FileManager.default.fileExists(atPath: folder.url.appending(path: "pe1/0.17.2").path))
        #expect(FileManager.default.fileExists(atPath: folder.url.appending(path: "pe1/0.17.3/x").path))
        #expect(OldReleases.unused(in: folder.url, inUse: [.parasiteEve: ["0.17.3"], .parasiteEve2: ["0.4.0"]]).isEmpty)
    }
}
