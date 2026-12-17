import Foundation

/// The first game's community translations: .pelang files in the profile's `lang` folder. The game asks which to use
/// the first time it finds one.
public enum LanguagePacks {
    public enum Failure: Error, Equatable, Sendable {
        case notAPack(String)
    }

    public static func folder(profile: URL) -> URL {
        ProfileBuilder.data(in: profile).appending(path: "lang", directoryHint: .isDirectory)
    }

    public static func list(profile: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder(profile: profile), includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
            .filter(isPack)
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// Copies a pack in. One with the same name is replaced only once the copy is whole.
    public static func add(_ source: URL, profile: URL) throws {
        guard isPack(source) else { throw Failure.notAPack(source.lastPathComponent) }
        let fm = FileManager.default
        let folder = folder(profile: profile)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appending(path: source.lastPathComponent)
        let incoming = folder.appending(path: ".\(UUID().uuidString).incoming")
        do {
            try fm.copyItem(at: source, to: incoming)
            if fm.fileExists(atPath: target.path) {
                _ = try fm.replaceItemAt(target, withItemAt: incoming)
            } else {
                try fm.moveItem(at: incoming, to: target)
            }
        } catch {
            try? fm.removeItem(at: incoming)
            throw error
        }
    }

    public static func remove(_ pack: URL) throws {
        try FileManager.default.trashItem(at: pack, resultingItemURL: nil)
    }

    private static func isPack(_ url: URL) -> Bool { url.pathExtension.lowercased() == "pelang" }
}
