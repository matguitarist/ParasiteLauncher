import Foundation

/// The second game's port can't read CHD, so its discs are unpacked once to a .bin and .cue in the launcher's data:
/// `<Data>/Discs/pe2-1/Disc 1.cue`. The player's CHD is only read.
public enum UnpackedDisc {
    static func folder(_ game: Game, _ number: Int, in root: URL) -> URL {
        root.appending(path: "\(game.rawValue)-\(number)", directoryHint: .isDirectory)
    }

    /// The .cue to play from, when both files are there. The .bin gets its name only once it's whole.
    public static func cue(_ game: Game, _ number: Int, in root: URL) -> URL? {
        let folder = folder(game, number, in: root)
        let cue = folder.appending(path: "Disc \(number).cue")
        let files = [cue, folder.appending(path: "Disc \(number).bin")]
        return files.allSatisfy { FileManager.default.fileExists(atPath: $0.path) } ? cue : nil
    }

    /// Takes a while: never on the main thread. `progress` goes from 0 to 1. A failure leaves an earlier copy as it was.
    public static func unpack(_ chd: URL, _ game: Game, _ number: Int, in root: URL, progress: (Double) -> Void = { _ in }) throws(DiscCheck.Problem) {
        let image = try CHDImage(chd)
        let fm = FileManager.default
        let folder = folder(game, number, in: root)
        do { try fm.createDirectory(at: folder, withIntermediateDirectories: true) } catch { throw .cannotWrite }
        if let free = freeSpace(folder), free < Int64(image.size) { throw .noSpace(Int64(image.size)) }

        let partial = folder.appending(path: "unpacking.part")
        defer { try? fm.removeItem(at: partial) }
        guard fm.createFile(atPath: partial.path, contents: nil), let output = try? FileHandle(forWritingTo: partial) else { throw .cannotWrite }
        defer { try? output.close() }
        let step = 512 * Int(DiscVolume.sectorSize)
        var done: UInt64 = 0
        while done < image.size {
            guard let data = image.read(done, min(step, Int(image.size - done))) else { throw .unreadable }
            do { try output.write(contentsOf: data) } catch { throw .cannotWrite }
            done += UInt64(data.count)
            progress(Double(done) / Double(image.size))
        }

        let bin = folder.appending(path: "Disc \(number).bin")
        let cue = "FILE \"\(bin.lastPathComponent)\" BINARY\n  TRACK 01 MODE2/2352\n    INDEX 01 00:00:00\n"
        do {
            try output.synchronize()
            if fm.fileExists(atPath: bin.path) { try fm.removeItem(at: bin) }
            try fm.moveItem(at: partial, to: bin)
            try Data(cue.utf8).write(to: folder.appending(path: "Disc \(number).cue"), options: .atomic)
        } catch { throw .cannotWrite }
    }

    public static func remove(_ game: Game, _ number: Int, in root: URL) {
        try? FileManager.default.removeItem(at: folder(game, number, in: root))
    }

    /// The larger of the two figures: the first counts what macOS can clear, but is 0 on some external disks.
    private static func freeSpace(_ folder: URL) -> Int64? {
        let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        return [values?.volumeAvailableCapacityForImportantUsage, values?.volumeAvailableCapacity.map(Int64.init)].compactMap(\.self).max()
    }
}
