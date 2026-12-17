import ArchiveKit
import Foundation
@testable import ParasiteLauncherKit
import ProcessKit
import Testing

struct CHDTests {
    let folder: TestFolder
    init() throws { folder = try TestFolder() }

    /// An uncompressed CHD version 5 around raw sectors, laid out as chdman does.
    static func chd(_ raw: Data, type: String = "MODE2_RAW", pregap: Int = 0, frames: Int? = nil) -> Data {
        let frameCount = raw.count / 2352, hunks = (frameCount + 7) / 8, hunkBytes = 8 * 2448
        func big(_ value: Int, _ count: Int) -> Data { Data((0..<count).reversed().map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }) }
        let text = Data("TRACK:1 TYPE:\(type) SUBTYPE:NONE FRAMES:\(frames ?? frameCount) PREGAP:\(pregap) PGTYPE:MODE1 PGSUB:RW POSTGAP:0\0".utf8)
        let metadata = 124 + hunks * 4
        var data = CHDImage.magic + big(124, 4) + big(5, 4) + Data(count: 16)
        data += big(hunks * hunkBytes, 8) + big(124, 8) + big(metadata, 8) + big(hunkBytes, 4) + big(2448, 4) + Data(count: 60)
        for hunk in 0..<hunks { data += big(hunk + 1, 4) }
        data += Data("CHT2".utf8) + big(1, 1) + big(text.count, 3) + big(0, 8) + text
        data += Data(count: hunkBytes - data.count)
        for frame in 0..<(hunks * 8) {
            data += frame < frameCount ? raw[(frame * 2352)..<((frame + 1) * 2352)] + Data(count: 96) : Data(count: 2448)
        }
        return data
    }

    func write(_ data: Data, _ name: String = "disc.chd") throws -> URL {
        let file = folder.url.appending(path: name)
        try data.write(to: file)
        return file
    }

    func problem(_ data: Data) throws -> DiscCheck.Problem? {
        let file = try write(data)
        do throws(DiscCheck.Problem) { _ = try DiscCheck.check(file); return nil } catch { return error }
    }

    @Test func recognizesEachDiscInsideItsCHD() throws {
        for (files, game, number, region) in [
            (TestDisc.pe1Disc1, Game.parasiteEve, 1, Region.northAmerica), (TestDisc.pe1Japan2, .parasiteEve, 2, .japan),
            (TestDisc.pe2Disc1, .parasiteEve2, 1, .northAmerica), (TestDisc.pe2Disc2, .parasiteEve2, 2, .northAmerica),
        ] {
            let url = try write(Self.chd(TestDisc.raw(files)))
            #expect(try DiscCheck.check(url) == DiscCheck.Disc(url: url, game: game, number: number, region: region, format: .chd))
        }
    }

    @Test func saysWhyACHDIsRefused() throws {
        let raw = TestDisc.raw(TestDisc.pe1Disc1)
        #expect(try problem(Self.chd(raw, type: "MODE1")) == .chdNotRaw)
        #expect(try problem(Self.chd(raw, pregap: 150)) == .chdNotRaw)
        #expect(try problem(Self.chd(raw, frames: 400_000)) == .unreadable)
        #expect(try problem(Self.chd(raw, frames: -1)) == .unreadable)
        #expect(try problem(CHDImage.magic + Data(count: 200)) == .unreadable)
        #expect(try problem(Self.chd(raw).prefix(30_000)) != nil)
        #expect(try problem(Self.chd(TestDisc.raw(["SYSTEM.CNF": "BOOT = cdrom:\\SLUS_000.01;1"]))) == .otherGame)
    }

    @Test func unpacksToTheSameBin() throws {
        let raw = TestDisc.raw(TestDisc.pe2Disc2), root = folder.url.appending(path: "Discs")
        let chd = try write(Self.chd(raw))
        #expect(UnpackedDisc.cue(.parasiteEve2, 2, in: root) == nil)
        var last = 0.0
        try UnpackedDisc.unpack(chd, .parasiteEve2, 2, in: root) { last = $0 }
        let cue = try #require(UnpackedDisc.cue(.parasiteEve2, 2, in: root))
        #expect(last == 1)
        #expect(try Data(contentsOf: root.appending(path: "pe2-2/Disc 2.bin")) == raw)
        let disc = try DiscCheck.check(cue)
        #expect(disc.game == .parasiteEve2 && disc.number == 2 && disc.format == .cue)

        // A damaged CHD leaves the copy that was there, and nothing half-written.
        let bad = try write(Self.chd(raw).prefix(60_000), "bad.chd")
        #expect(throws: DiscCheck.Problem.self) { try UnpackedDisc.unpack(bad, .parasiteEve2, 2, in: root) }
        #expect(try Data(contentsOf: root.appending(path: "pe2-2/Disc 2.bin")) == raw)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "pe2-2").path).count == 2)
        UnpackedDisc.remove(.parasiteEve2, 2, in: root)
        #expect(UnpackedDisc.cue(.parasiteEve2, 2, in: root) == nil)
    }

    /// Damaged headers, maps and metadata must never crash the check.
    @Test func survivesDamagedCHDs() throws {
        let good = Self.chd(TestDisc.raw(TestDisc.pe1Disc1))
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            var data = good
            for _ in 0..<4 { data[Int.random(in: 16..<260, using: &generator)] = UInt8.random(in: 0...255, using: &generator) }
            _ = try problem(data)
        }
    }

    /// The real chdman (`brew install rom-tools`), with each way it compresses a CD.
    @Test(.enabled(if: CHD.findCHDMan() != nil, "chdman isn't installed"), arguments: ["cdlz", "cdzl", "cdfl", "cdzs", "cdlz,cdzl,cdfl"])
    func readsWhatChdmanMakes(codec: String) async throws {
        var raw = TestDisc.raw(TestDisc.pe2Disc1)
        // Something to compress past the files: 2000 sectors of a slow pattern.
        raw += Data((0..<(2000 * 2352)).map { UInt8(truncatingIfNeeded: $0 / 7 ^ $0 / 2352) })
        _ = try write(raw, "disc.bin")
        let cue = try folder.write(TestDisc.cue(bin: "disc.bin"), to: "disc.cue")
        let chd = folder.url.appending(path: "disc.chd"), chdman = try #require(CHD.findCHDMan())
        try await Shell.run(chdman.path, ["createcd", "-i", cue.path, "-o", chd.path, "-c", codec]).check()
        #expect(CHD.header(chd)?.codecs == codec.split(separator: ",").map(String.init))
        #expect(try DiscCheck.check(chd).number == 1)
        try UnpackedDisc.unpack(chd, .parasiteEve2, 1, in: folder.url)
        #expect(try Data(contentsOf: folder.url.appending(path: "pe2-1/Disc 1.bin")) == raw)
    }
}
