import Foundation
@testable import ParasiteLauncherKit
import Testing

struct HDPacksTests {
    let folder: TestFolder
    init() throws { folder = try TestFolder() }

    var shared: URL { folder.url.appending(path: "HD/pe2", directoryHint: .isDirectory) }
    func profile(_ name: String) -> URL { folder.url.appending(path: "Profiles/\(name)", directoryHint: .isDirectory) }

    @Test func profilesShareOneFolder() throws {
        let a = profile("a"), b = profile("b")
        try HDPacks.link(profile: a, to: shared)
        try HDPacks.link(profile: b, to: shared)
        try folder.write("pack", to: "HD/pe2/pack-1.0-abc/manifest.json")
        for p in [a, b] {
            let through = HDPacks.folder(in: p).appending(path: "pack-1.0-abc/manifest.json")
            #expect((try? String(contentsOf: through, encoding: .utf8)) == "pack")
        }
        let link = try FileManager.default.destinationOfSymbolicLink(atPath: HDPacks.folder(in: a).path)
        #expect(!link.hasPrefix("/"), "relative, so a moved data folder keeps it")
        try HDPacks.link(profile: a, to: shared)  // again: nothing changes
    }

    @Test func aProfilesOwnPacksMoveIn() throws {
        let a = profile("a"), b = profile("b")
        try folder.write("a", to: "Profiles/a/data/mods/upscale/pack-1.0-abc/manifest.json")
        try folder.write("{}", to: "Profiles/a/data/mods/upscale/active.json")
        try HDPacks.link(profile: a, to: shared)
        #expect(FileManager.default.fileExists(atPath: shared.appending(path: "pack-1.0-abc/manifest.json").path))

        // The same pack downloaded in another profile is dropped; a new one moves in.
        try folder.write("b", to: "Profiles/b/data/mods/upscale/pack-1.0-abc/manifest.json")
        try folder.write("b", to: "Profiles/b/data/mods/upscale/pack-1.1-def/manifest.json")
        try HDPacks.link(profile: b, to: shared)
        #expect((try String(contentsOf: shared.appending(path: "pack-1.0-abc/manifest.json"), encoding: .utf8)) == "a")
        #expect(FileManager.default.fileExists(atPath: shared.appending(path: "pack-1.1-def/manifest.json").path))
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: HDPacks.folder(in: b).path)) != nil)
    }

    @Test func theSecondGameIsPointedAtThisProfile() throws {
        let b = profile("b")
        try HDPacks.link(profile: b, to: shared)
        let old = profile("a").path + "/data/mods/upscale/pack-1.0-abc"
        try folder.write("{\"directory\":\"\(old)\",\"sha256\":\"abc\",\"version\":\"1.0\"}", to: "HD/pe2/active.json")
        try ProfileBuilder.prepare(.parasiteEve2, profile: b)
        let settings = GameSettings.file(.parasiteEve2, profile: b)
        try (((try? String(contentsOf: settings, encoding: .utf8)) ?? "") + "\nhd_background_path=\(old)\nhd_backgrounds=1\n").write(to: settings, atomically: true, encoding: .utf8)

        try HDPacks.prepareLaunch(.parasiteEve2, profile: b)
        let expected = HDPacks.folder(in: b).appending(path: "pack-1.0-abc").path
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: shared.appending(path: "active.json"))) as? [String: String]
        #expect(json?["directory"] == expected)
        #expect(json?["version"] == "1.0")
        #expect(FlatFile(at: settings).value("hd_background_path") == expected)
    }

    @Test func otherPathsStay() {
        let root = URL(fileURLWithPath: "/p/data/mods/upscale")
        #expect(HDPacks.relocated("/Users/me/Packs/pe2-hd", to: root) == nil, "a pack the player chose elsewhere")
        #expect(HDPacks.relocated("/old/data/mods/upscale/x", to: root) == "/p/data/mods/upscale/x")
    }
}
