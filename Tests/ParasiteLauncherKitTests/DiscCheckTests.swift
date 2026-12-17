import Foundation
import ParasiteLauncherKit
import Testing

struct DiscCheckTests {
    let folder: TestFolder
    init() throws { folder = try TestFolder() }

    func image(_ data: Data, _ name: String = "disc.bin") throws -> URL {
        let file = folder.url.appending(path: name)
        try data.write(to: file)
        return file
    }

    @Test func recognizesEachDisc() throws {
        for (files, game, number, region) in [
            (TestDisc.pe1Disc1, Game.parasiteEve, 1, Region.northAmerica), (TestDisc.pe1Disc2, .parasiteEve, 2, .northAmerica),
            (TestDisc.pe1Japan2, .parasiteEve, 2, .japan),
            (TestDisc.pe2Disc1, .parasiteEve2, 1, .northAmerica), (TestDisc.pe2Disc2, .parasiteEve2, 2, .northAmerica),
        ] {
            let url = try image(TestDisc.raw(files))
            #expect(try DiscCheck.check(url) == DiscCheck.Disc(url: url, game: game, number: number, region: region, format: .bin))
        }
    }

    @Test func readsACueWithItsBin() throws {
        _ = try image(TestDisc.raw(TestDisc.pe2Disc1), "Parasite Eve II (Disc 1).bin")
        let cue = try folder.write("\u{FEFF}" + TestDisc.cue(bin: "Parasite Eve II (Disc 1).bin"), to: "pe2.cue")
        let disc = try DiscCheck.check(cue)
        #expect(disc.url == cue && disc.format == .cue && disc.number == 1)
    }

    @Test func cueProblems() throws {
        let missing = try folder.write(TestDisc.cue(bin: "gone.bin"), to: "a.cue")
        #expect(throws: DiscCheck.Problem.binMissing("gone.bin")) { try DiscCheck.check(missing) }
        let audio = try folder.write("FILE \"x.bin\" BINARY\nTRACK 01 AUDIO\nINDEX 01 00:00:00\n", to: "b.cue")
        #expect(throws: DiscCheck.Problem.badCue) { try DiscCheck.check(audio) }
    }

    @Test func isoOnlyForTheFirstGame() throws {
        let first = try image(TestDisc.iso(TestDisc.pe1Disc1), "pe1.iso")
        #expect(try DiscCheck.check(first).format == .iso)
        let second = try image(TestDisc.iso(TestDisc.pe2Disc1), "pe2.iso")
        #expect(throws: DiscCheck.Problem.notRaw) { try DiscCheck.check(second) }
    }

    @Test func refusesEverythingElse() throws {
        func problem(_ url: URL) -> DiscCheck.Problem? {
            do throws(DiscCheck.Problem) { _ = try DiscCheck.check(url); return nil } catch { return error }
        }
        #expect(problem(try image(TestDisc.raw(TestDisc.pe2Europe))) == .unsupportedRegion(.parasiteEve2))
        #expect(problem(try image(TestDisc.raw(["SYSTEM.CNF": "BOOT = cdrom:\\SLUS_000.01;1"]))) == .otherGame)
        #expect(problem(try image(Data(count: 100))) == .notPlayStation)
        #expect(problem(try image(Data())) == .notPlayStation)
        #expect(problem(folder.url.appending(path: "none.bin")) == .unreadable)
        #expect(problem(try image(Data(), "game.7z")) == .archive)
    }

    /// Sizes and positions in a damaged image must never crash the check.
    @Test func survivesDamagedImages() throws {
        let good = TestDisc.raw(TestDisc.pe1Disc1)
        var generator = SystemRandomNumberGenerator()
        let descriptor = 16 * 2352 + 24 + 156, root = 18 * 2352 + 24
        for _ in 0..<300 {
            var data = good
            for _ in 0..<6 {
                let start = Bool.random() ? descriptor : root
                data[start + Int.random(in: 0..<200, using: &generator)] = UInt8.random(in: 0...255, using: &generator)
            }
            let url = try image(data)
            _ = try? DiscCheck.check(url)
        }
        let cut = try image(good.prefix(19 * 2352))
        _ = try? DiscCheck.check(cut)
    }
}
