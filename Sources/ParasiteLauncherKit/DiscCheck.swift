import Foundation

/// Reads a PlayStation disc image in place and says which game, disc and release it is, with the rules the ports use
/// themselves: files on the disc, never a hash, so any good dump works.
public enum DiscCheck {
    public enum Format: String, Codable, Sendable {
        /// A .cue file with its .bin beside it.
        case cue
        /// A raw MODE2/2352 .bin.
        case bin
        /// 2048-byte sectors. Only the first game's port reads it.
        case iso
        /// A compressed image. Only the first game's port reads it; the second's is unpacked first (UnpackedDisc).
        case chd
    }

    public struct Disc: Equatable, Sendable {
        public var url: URL
        public var game: Game
        /// 1 or 2.
        public var number: Int
        public var region: Region
        public var format: Format

        public init(url: URL, game: Game, number: Int, region: Region, format: Format) {
            self.url = url
            self.game = game
            self.number = number
            self.region = region
            self.format = format
        }
    }

    public enum Problem: Error, Equatable, Sendable {
        case unreadable
        /// A .zip, .7z or .rar: the ports read the disc while playing, so it has to be unpacked.
        case archive
        case badCue
        /// The .cue names a .bin that isn't there.
        case binMissing(String)
        /// An .iso with 2048-byte sectors, for the second game, whose port needs the raw sectors.
        case notRaw
        case notPlayStation
        case otherGame
        case unsupportedRegion(Game)
        /// A CHD whose first track isn't raw sectors, such as one made from an .iso.
        case chdNotRaw
        /// Unpacking a CHD needs this many bytes.
        case noSpace(Int64)
        case cannotWrite
    }

    public static func check(_ url: URL) throws(Problem) -> Disc {
        switch url.pathExtension.lowercased() {
        case "zip", "7z", "rar":
            throw .archive
        case "cue":
            let sheet = try CueSheet(url)
            guard FileManager.default.fileExists(atPath: sheet.image.path) else { throw .binMissing(sheet.image.lastPathComponent) }
            return try identify(DiscVolume(sheet.image, offset: sheet.offset), chosen: url, format: .cue)
        default:
            guard let handle = try? FileHandle(forReadingFrom: url) else { throw .unreadable }
            let magic = try? handle.read(upToCount: 8)
            try? handle.close()
            if magic == CHDImage.magic { return try identify(DiscVolume(chd: CHDImage(url)), chosen: url, format: .chd) }
            return try identify(DiscVolume(url, offset: 0), chosen: url, format: .bin)
        }
    }

    private static func identify(_ volume: DiscVolume, chosen: URL, format: Format) throws(Problem) -> Disc {
        let format = volume.isRaw ? format : .iso

        // Parasite Eve II: a marker file and the executable, both in the root folder.
        for (number, marker, program) in [(1, "PE_DISK.01", "SLUS_010.42"), (2, "PE_DISK.02", "SLUS_010.55")]
        where volume.file(marker) != nil {
            guard volume.file(program) != nil else { throw .unsupportedRegion(.parasiteEve2) }
            guard volume.isRaw else { throw .notRaw }
            return Disc(url: chosen, game: .parasiteEve2, number: number, region: .northAmerica, format: format)
        }

        // Parasite Eve: a marker per disc and the archive that holds the game.
        for (number, marker) in [(1, "FMV1/PEDISC01.IDF"), (2, "FMV2/PEDISC02.IDF")]
        where volume.file(marker) != nil && volume.file("PE.IMG") != nil {
            let system = volume.file("SYSTEM.CNF").flatMap { volume.read($0, limit: 1024) } ?? Data()
            let boot = String(decoding: system, as: UTF8.self).uppercased()
            let japanese = boot.contains("SLPS_012.30") || boot.contains("SLPS_012.31")
            return Disc(url: chosen, game: .parasiteEve, number: number, region: japanese ? .japan : .northAmerica, format: format)
        }
        throw volume.file("SYSTEM.CNF") == nil ? .notPlayStation : .otherGame
    }
}

/// The parts of a .cue file that matter: the first track's .bin and where its data starts.
struct CueSheet {
    var image: URL
    var offset: UInt64

    init(_ url: URL) throws(DiscCheck.Problem) {
        guard let data = try? Data(contentsOf: url), data.count < 65_536 else { throw .unreadable }
        // Latin-1 reads any byte, for a name an old tool wrote in another encoding.
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        var name: String?
        var isData = false
        var start: UInt64?
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "\u{FEFF}")))
            let upper = line.uppercased()
            if upper.hasPrefix("FILE "), name == nil {
                let rest = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if rest.hasPrefix("\"") {
                    name = rest.dropFirst().prefix { $0 != "\"" }.description
                } else {
                    name = rest.prefix { !$0.isWhitespace }.description
                }
            } else if upper.hasPrefix("TRACK ") {
                if start != nil { break }
                isData = upper.contains("MODE2/2352")
            } else if upper.hasPrefix("INDEX 01"), start == nil {
                let parts = upper.dropFirst(8).trimmingCharacters(in: .whitespaces).split(separator: ":").compactMap { UInt64($0) }
                guard parts.count == 3, parts[0] < 100, parts[1] < 60, parts[2] < 75 else { throw .badCue }
                start = ((parts[0] * 60 + parts[1]) * 75 + parts[2]) * DiscVolume.sectorSize
            }
        }
        guard let name, !name.isEmpty, isData, let start else { throw .badCue }
        image = name.hasPrefix("/") ? URL(fileURLWithPath: name) : url.deletingLastPathComponent().appending(path: name)
        offset = start
    }
}

/// Read-only access to the ISO 9660 files of a MODE2/2352 or 2048-byte image. Every size and position comes from the image, so
/// each is checked before it's used.
final class DiscVolume {
    static let sectorSize: UInt64 = 2352
    private static let userSize = 2048

    let isRaw: Bool
    /// The bytes from one sector to the next, and where the data starts in each.
    private let stride: UInt64
    private let dataOffset: UInt64

    struct Entry: Equatable {
        var sector: UInt32
        var size: UInt32
        var isDirectory: Bool
    }

    /// Bytes of the image, nil past its end. A FileHandle closes with the closure that holds it.
    private let bytes: (UInt64, Int) -> Data?
    private let offset: UInt64
    private var root = Entry(sector: 0, size: 0, isDirectory: true)

    convenience init(_ image: URL, offset: UInt64) throws(DiscCheck.Problem) {
        guard let handle = try? FileHandle(forReadingFrom: image) else { throw .unreadable }
        try self.init(offset: offset) { position, count in
            guard (try? handle.seek(toOffset: position)) != nil else { return nil }
            return try? handle.read(upToCount: count)
        }
    }

    convenience init(chd: CHDImage) throws(DiscCheck.Problem) {
        try self.init(offset: 0) { chd.read($0, $1) }
    }

    private init(offset: UInt64, bytes: @escaping (UInt64, Int) -> Data?) throws(DiscCheck.Problem) {
        self.bytes = bytes
        self.offset = offset
        func hasVolume(at position: UInt64) -> Bool {
            bytes(position, 6) == Data([1]) + Data("CD001".utf8)
        }
        isRaw = hasVolume(at: offset + 16 * Self.sectorSize + 24)
        guard isRaw || hasVolume(at: 16 * 2048) else { throw .notPlayStation }
        stride = isRaw ? Self.sectorSize : 2048
        dataOffset = isRaw ? 24 : 0
        guard let descriptor = sector(16) else { throw .notPlayStation }
        guard let (_, root, _) = Self.record(in: descriptor, at: 156), root.isDirectory else { throw .notPlayStation }
        self.root = root
    }

    /// The file at "FOLDER/NAME.EXT", compared without case and without the ";1" version.
    func file(_ path: String) -> Entry? {
        var current = root
        for part in path.split(separator: "/") {
            guard current.isDirectory, let next = child(String(part), of: current) else { return nil }
            current = next
        }
        return current.isDirectory ? nil : current
    }

    func read(_ entry: Entry, limit: Int) -> Data? {
        var data = Data()
        let size = min(Int(entry.size), limit)
        var number = entry.sector
        while data.count < size {
            guard let next = sector(number) else { return nil }
            data.append(next.prefix(size - data.count))
            number += 1
        }
        return data
    }

    private func sector(_ number: UInt32) -> Data? {
        guard let data = bytes(offset + UInt64(number) * stride + dataOffset, Self.userSize), data.count == Self.userSize else { return nil }
        return data
    }

    private func child(_ name: String, of folder: Entry) -> Entry? {
        // A folder of these games is a few sectors; a damaged size must not walk the whole disc.
        let sectors = min((folder.size + 2047) / 2048, 64)
        for index in 0..<sectors {
            guard let data = sector(folder.sector &+ index) else { return nil }
            var position = 0
            while let (found, entry, length) = Self.record(in: data, at: position) {
                if found.caseInsensitiveCompare(name) == .orderedSame { return entry }
                position += length
            }
        }
        return nil
    }

    /// One directory record: its name without the version, where the file is, and the record's length.
    private static func record(in data: Data, at position: Int) -> (String, Entry, Int)? {
        guard position + 33 < data.count else { return nil }
        let length = Int(data[position])
        let nameLength = Int(data[position + 32])
        guard length >= 34, position + length <= data.count, nameLength > 0, 33 + nameLength <= length else { return nil }
        func little(_ at: Int) -> UInt32 {
            (0..<4).reduce(0) { $0 | UInt32(data[position + at + $1]) << (8 * UInt32($1)) }
        }
        let name = String(decoding: data[(position + 33)..<(position + 33 + nameLength)], as: UTF8.self)
        let entry = Entry(sector: little(2), size: little(10), isDirectory: data[position + 25] & 2 != 0)
        return (name.split(separator: ";").first.map(String.init) ?? name, entry, length)
    }
}
