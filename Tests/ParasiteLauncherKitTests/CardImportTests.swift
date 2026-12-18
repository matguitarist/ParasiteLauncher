import Foundation
@testable import ParasiteLauncherKit
import Testing

struct CardImportTests {
    let folder: TestFolder
    init() throws { folder = try TestFolder() }

    var card: URL { folder.url.appending(path: "card0", directoryHint: .isDirectory) }

    func save(_ fill: UInt8) -> Data {
        var data = Data(repeating: fill, count: 0x2000)
        data[0] = UInt8(ascii: "S"); data[1] = UInt8(ascii: "C")
        return data
    }

    /// A 128 KB card with these saves in its first slots, each one block.
    func cardImage(_ saves: [(String, Data)]) -> Data {
        var bytes = [UInt8](repeating: 0, count: 0x20000)
        bytes[0] = UInt8(ascii: "M"); bytes[1] = UInt8(ascii: "C")
        for (index, (name, data)) in saves.enumerated() {
            let slot = index + 1, frame = slot * 0x80
            bytes[frame] = 0x51
            bytes[frame + 4] = 0x00; bytes[frame + 5] = 0x20
            bytes[frame + 8] = 0xFF; bytes[frame + 9] = 0xFF
            for (offset, byte) in name.utf8.enumerated() { bytes[frame + 0x0A + offset] = byte }
            bytes.replaceSubrange(slot * 0x2000..<(slot + 1) * 0x2000, with: data)
        }
        return Data(bytes)
    }

    @Test func readsADuckStationCard() throws {
        let image = cardImage([("BASLUS-01042Aabcdefg", save(1)), ("BASLUS-00662P0000000", save(2)), ("BASLUS-01042B:bcdefg", save(3))])
        let file = folder.url.appending(path: "Parasite Eve II.mcd")
        try image.write(to: file)
        let outcome = try CardImport.importSecondGame(from: file, into: card)
        #expect(outcome.imported == ["BASLUS-01042Aabcdefg", "BASLUS-01042B:bcdefg"], "the first game's save stays out")
        #expect(try Data(contentsOf: card.appending(path: "BASLUS-01042B!bcdefg")) == save(3), "':' is '!' on disk")

        let again = try CardImport.importSecondGame(from: file, into: card)
        #expect(again.imported.isEmpty)
        #expect(again.alreadyThere.count == 2)
    }

    @Test func aTakenSlotLetterMoves() throws {
        try FileManager.default.createDirectory(at: card, withIntermediateDirectories: true)
        try save(9).write(to: card.appending(path: "BASLUS-01042Azzzzzzz"))
        let file = folder.url.appending(path: "BASLUS-01042Aabcdefg")
        try save(1).write(to: file)
        let outcome = try CardImport.importSecondGame(from: file, into: card)
        #expect(outcome.imported == ["BASLUS-01042Babcdefg"])
        #expect(try Data(contentsOf: card.appending(path: "BASLUS-01042Azzzzzzz")) == save(9), "never over a save")
    }

    @Test func otherFormats() throws {
        let image = cardImage([("BASLUS-01042Aabcdefg", save(1))])
        let gme = Data(repeating: 0, count: 0xF40) + image
        #expect(CardImport.saves(in: gme, fileName: "x.gme")?.first?.name == "BASLUS-01042Aabcdefg")
        var mcs = Data(repeating: 0, count: 0x80)
        mcs[0] = 0x51
        mcs.replaceSubrange(0x0A..<0x1E, with: Array("BASLUS-01042Cabcdefg".utf8))
        #expect(CardImport.saves(in: mcs + save(4), fileName: "x.mcs") == [CardImport.Save(name: "BASLUS-01042Cabcdefg", data: save(4))])
        #expect(CardImport.saves(in: Data("hello".utf8), fileName: "notes.txt") == nil)
    }

    @Test func refusals() throws {
        let text = folder.url.appending(path: "notes.txt")
        try Data("hello".utf8).write(to: text)
        #expect(throws: CardImport.Failure.notACard) { try CardImport.importSecondGame(from: text, into: card) }
        let other = folder.url.appending(path: "other.mcd")
        try cardImage([("BASLUS-00662P0000000", save(2))]).write(to: other)
        #expect(throws: CardImport.Failure.noSaves) { try CardImport.importSecondGame(from: other, into: card) }
    }

    @Test func aFullCard() throws {
        try FileManager.default.createDirectory(at: card, withIntermediateDirectories: true)
        for letter in "ABCDEFGHIJKLMNO" { try save(0).write(to: card.appending(path: "BASLUS-01042\(letter)0000000")) }
        let file = folder.url.appending(path: "BASLUS-01042Aabcdefg")
        try save(1).write(to: file)
        #expect(try CardImport.importSecondGame(from: file, into: card).noRoom == ["BASLUS-01042Aabcdefg"])
    }
}
