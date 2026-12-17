import Foundation

/// A file of "key=value" lines without sections, as the second game's settings.ini and the first game's pe_mods.ini.
/// An edit changes only the line asked for. Both games read a value to the end of its line, so no spaces are written.
struct FlatFile: Equatable {
    private var lines: [String]

    init(_ text: String) {
        lines = text.split(whereSeparator: \.isNewline).map(String.init)
    }

    init(at url: URL) {
        self.init((try? String(contentsOf: url, encoding: .utf8)) ?? "")
    }

    var text: String { lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n" }

    /// The last line wins, as in the games.
    func value(_ key: String) -> String? {
        lines.last { $0.hasPrefix(key + "=") }.map { String($0.dropFirst(key.count + 1)) }
    }

    mutating func set(_ key: String, to value: String) {
        let line = "\(key)=\(value)"
        if let index = lines.firstIndex(where: { $0.hasPrefix(key + "=") }) {
            lines[index] = line
            lines = lines.enumerated().filter { $0.offset <= index || !$0.element.hasPrefix(key + "=") }.map(\.element)
        } else {
            lines.append(line)
        }
    }

    func write(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url, options: .atomic)
    }
}
