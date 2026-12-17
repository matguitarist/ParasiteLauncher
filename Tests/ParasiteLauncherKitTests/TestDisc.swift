import Foundation

/// A folder of its own for one test, removed with it.
final class TestFolder {
    let url = FileManager.default.temporaryDirectory.appending(path: "ParasiteLauncherTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    init() throws { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: url) }

    @discardableResult
    func write(_ text: String, to name: String) throws -> URL {
        let file = url.appending(path: name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        return file
    }
}

/// Makes a tiny ISO 9660 image with the files a disc is recognized by. No game data.
enum TestDisc {
    static let pe1Disc1 = ["SYSTEM.CNF": "BOOT = cdrom:\\SLUS_006.62;1", "PE.IMG": "x", "FMV1/PEDISC01.IDF": "x"]
    static let pe1Disc2 = ["SYSTEM.CNF": "BOOT = cdrom:\\SLUS_006.68;1", "PE.IMG": "x", "FMV2/PEDISC02.IDF": "x"]
    static let pe1Japan2 = ["SYSTEM.CNF": "BOOT = cdrom:\\SLPS_012.31;1", "PE.IMG": "x", "FMV2/PEDISC02.IDF": "x"]
    static let pe2Disc1 = ["SYSTEM.CNF": "BOOT = cdrom:\\SLUS_010.42;1", "PE_DISK.01": "x", "SLUS_010.42": "x"]
    static let pe2Disc2 = ["SYSTEM.CNF": "BOOT = cdrom:\\SLUS_010.55;1", "PE_DISK.02": "x", "SLUS_010.55": "x"]
    static let pe2Europe = ["SYSTEM.CNF": "BOOT = cdrom:\\SLES_025.58;1", "PE_DISK.01": "x", "SLES_025.58": "x"]

    static func sectors(_ files: [String: String]) -> [Data] {
        var sectors = [Data](repeating: Data(count: 2048), count: 24)
        var next = 24
        func add(_ content: Data) -> (UInt32, UInt32) {
            sectors.append(content + Data(count: 2048 - content.count))
            next += 1
            return (UInt32(next - 1), UInt32(content.count))
        }
        func record(_ name: [UInt8], _ sector: UInt32, _ size: UInt32, folder: Bool) -> Data {
            var data = Data(count: 33) + Data(name)
            if data.count % 2 == 1 { data.append(0) }
            data[0] = UInt8(data.count)
            for i in 0..<4 {
                data[2 + i] = UInt8(truncatingIfNeeded: sector >> (8 * UInt32(i)))
                data[10 + i] = UInt8(truncatingIfNeeded: size >> (8 * UInt32(i)))
            }
            data[25] = folder ? 2 : 0
            data[32] = UInt8(name.count)
            return data
        }
        var root = record([0], 18, 2048, folder: true) + record([1], 18, 2048, folder: true)
        for folder in Set(files.keys.filter { $0.contains("/") }.map { String($0.split(separator: "/")[0]) }) {
            var listing = Data()
            for (path, text) in files where path.hasPrefix(folder + "/") {
                let (sector, size) = add(Data(text.utf8))
                listing += record(Array((path.split(separator: "/")[1] + ";1").utf8), sector, size, folder: false)
            }
            let (sector, _) = add(listing)
            root += record(Array(folder.utf8), sector, 2048, folder: true)
        }
        for (path, text) in files where !path.contains("/") {
            let (sector, size) = add(Data(text.utf8))
            root += record(Array((path + ";1").utf8), sector, size, folder: false)
        }
        sectors[18] = root + Data(count: 2048 - root.count)
        var descriptor = Data([1]) + Data("CD001".utf8) + Data([1]) + Data(count: 2041)
        descriptor.replaceSubrange(156..<190, with: record([0], 18, 2048, folder: true))
        sectors[16] = descriptor
        return sectors
    }

    static func raw(_ files: [String: String]) -> Data {
        sectors(files).reduce(into: Data()) { $0 += Data(count: 24) + $1 + Data(count: 280) }
    }

    static func iso(_ files: [String: String]) -> Data {
        sectors(files).reduce(into: Data()) { $0 += $1 }
    }

    static func cue(bin: String, index: String = "00:00:00") -> String {
        "FILE \"\(bin)\" BINARY\r\n  TRACK 01 MODE2/2352\r\n    INDEX 01 \(index)\r\n"
    }
}
