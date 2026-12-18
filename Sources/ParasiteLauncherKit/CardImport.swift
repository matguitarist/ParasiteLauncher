import Foundation

/// Saves brought in from an emulator. The first port imports them itself (`--card import`: never over a save, and
/// undoable); the second has no import, so its saves are copied here into its card folder by the same rules.
public enum CardImport {
    public struct Save: Equatable, Sendable {
        /// The card's name for it, 20 characters at most.
        public var name: String
        public var data: Data
    }

    public struct Outcome: Equatable, Sendable {
        public var imported: [String] = []
        /// Already on the card, under the same name.
        public var alreadyThere: [String] = []
        /// The card's 15 blocks are in use.
        public var noRoom: [String] = []
    }

    public enum Failure: Error, Equatable, Sendable {
        case unreadable
        /// Not a memory card, an .mcs or a save file.
        case notACard
        /// A card, but without a save of this game.
        case noSaves
        case cannotWrite
    }

    static let blockBytes = 0x2000
    static let cardBytes = 0x20000
    static let gmeHeader = 0x0F40
    static let frameBytes = 0x80
    static let secondGameCode = "BASLUS-01042"
    /// The letters a card's slots go by (the second port's `_gMcFileNameSuffixAlphabet`, first fifteen).
    static let slotLetters = Array("ABCDEFGHIJKLMNO")

    /// The first port's own import, on a profile.
    public static func firstGameArguments(file: URL) -> [String] { ["--card", "import", file.path, "--to", "1"] }

    /// Every save in a card image (.mcd, .mcr, .srm, .gme), an .mcs, or a save file named as on a card.
    public static func saves(in data: Data, fileName: String) -> [Save]? {
        let bytes = [UInt8](data)
        if bytes.count == cardBytes, bytes.starts(with: Array("MC".utf8)) { return cardSaves(bytes) }
        if bytes.count == gmeHeader + cardBytes, Array(bytes[gmeHeader..<gmeHeader + 2]) == Array("MC".utf8) {
            return cardSaves(Array(bytes[gmeHeader...]))
        }
        if bytes.count > frameBytes, (bytes.count - frameBytes) % blockBytes == 0, bytes[0] == 0x51 {
            return [Save(name: name(in: bytes, at: 0x0A), data: Data(bytes[frameBytes...]))]
        }
        if bytes.count % blockBytes == 0, !bytes.isEmpty, bytes.starts(with: Array("SC".utf8)), fileName.count <= 20 {
            return [Save(name: fileName.replacingOccurrences(of: "!", with: ":"), data: data)]
        }
        return nil
    }

    private static func cardSaves(_ card: [UInt8]) -> [Save] {
        var saves: [Save] = []
        for slot in 1...15 {
            let frame = slot * frameBytes
            guard card[frame] == 0x51 else { continue }  // the first block of a save
            var data = Data(), block = slot, seen = Set<Int>()
            while (1...15).contains(block), seen.insert(block).inserted {
                data.append(contentsOf: card[block * blockBytes..<(block + 1) * blockBytes])
                let next = Int(card[block * frameBytes + 8]) | Int(card[block * frameBytes + 9]) << 8
                block = next == 0xFFFF ? 0 : next + 1
            }
            saves.append(Save(name: name(in: card, at: frame + 0x0A), data: data))
        }
        return saves
    }

    private static func name(in bytes: [UInt8], at offset: Int) -> String {
        let field = bytes[offset..<min(offset + 20, bytes.count)].prefix { $0 != 0 }
        return String(decoding: field, as: UTF8.self)
    }

    /// The second game's saves: one block each, named for the North American release.
    public static func secondGameSaves(_ saves: [Save]) -> [Save] {
        saves.filter { $0.name.hasPrefix(secondGameCode) && $0.name.count == 20 && $0.data.count == blockBytes && $0.data.starts(with: Array("SC".utf8)) }
    }

    /// Copies the second game's saves from `file` into a card folder. Never over a save; a save whose slot letter is
    /// taken gets a free one, as the game would give it.
    public static func importSecondGame(from file: URL, into card: URL) throws(Failure) -> Outcome {
        guard let data = try? Data(contentsOf: file) else { throw .unreadable }
        guard let all = saves(in: data, fileName: file.lastPathComponent) else { throw .notACard }
        let found = secondGameSaves(all)
        guard !found.isEmpty else { throw .noSaves }
        let fm = FileManager.default
        do { try fm.createDirectory(at: card, withIntermediateDirectories: true) } catch { throw .cannotWrite }
        // On disk ':' is '!', which the game never uses (memory_card.c).
        var names = Set(((try? fm.contentsOfDirectory(atPath: card.path)) ?? []).filter { !$0.hasPrefix(".") }.map { $0.replacingOccurrences(of: "!", with: ":") })
        var outcome = Outcome()
        for save in found {
            guard !names.contains(save.name) else {
                outcome.alreadyThere.append(save.name)
                continue
            }
            let used = Set(names.compactMap { letter(of: $0) })
            guard names.count < 15, let free = slotLetters.first(where: { !used.contains($0) }) else {
                outcome.noRoom.append(save.name)
                continue
            }
            var name = save.name
            if let own = letter(of: name), used.contains(own) {
                name = secondGameCode + String(free) + name.dropFirst(secondGameCode.count + 1)
            }
            do {
                try save.data.write(to: card.appending(path: name.replacingOccurrences(of: ":", with: "!")), options: .atomic)
            } catch {
                throw .cannotWrite
            }
            names.insert(name)
            outcome.imported.append(name)
        }
        return outcome
    }

    static func letter(of name: String) -> Character? {
        guard name.hasPrefix(secondGameCode), name.count > secondGameCode.count else { return nil }
        let letter = name[name.index(name.startIndex, offsetBy: secondGameCode.count)]
        return slotLetters.contains(letter) ? letter : nil
    }
}
