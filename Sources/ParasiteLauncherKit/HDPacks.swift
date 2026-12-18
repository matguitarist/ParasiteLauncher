import Foundation

/// The HD background packs, shared by every profile of a game. Each port downloads its pack in the game (Esc, then
/// Mods) into `<settings>/mods/upscale`, about 1.4 GB. That folder becomes a link to one folder for the game, so the
/// pack is downloaded once.
public enum HDPacks {
    /// Where a profile's port looks for its packs.
    public static func folder(in profile: URL) -> URL {
        ProfileBuilder.data(in: profile).appending(path: "mods/upscale", directoryHint: .isDirectory)
    }

    /// Links the profile's pack folder to `shared`. A profile that already has packs of its own gives them to the
    /// shared folder first: a pack folder's name holds its version and checksum, so one already there is the same pack.
    public static func link(profile: URL, to shared: URL) throws {
        let fm = FileManager.default
        let own = folder(in: profile)
        try fm.createDirectory(at: shared, withIntermediateDirectories: true)
        try fm.createDirectory(at: own.deletingLastPathComponent(), withIntermediateDirectories: true)
        let target = relativePath(from: own.deletingLastPathComponent(), to: shared)
        if let existing = try? fm.destinationOfSymbolicLink(atPath: own.path) {
            if existing == target { return }
            try fm.removeItem(at: own)
        } else if fm.fileExists(atPath: own.path) {
            for item in try fm.contentsOfDirectory(atPath: own.path) {
                let from = own.appending(path: item), to = shared.appending(path: item)
                if fm.fileExists(atPath: to.path) {
                    try fm.removeItem(at: from)
                } else {
                    try fm.moveItem(at: from, to: to)
                }
            }
            try fm.removeItem(at: own)
        }
        // Relative, so it still works once the data folder has moved.
        try fm.createSymbolicLink(atPath: own.path, withDestinationPath: target)
    }

    /// Before the second game starts: it keeps the pack as a full path and takes only one under its own profile's
    /// folder, so its pointer and its settings are moved to this profile. The first game keeps names that need nothing.
    public static func prepareLaunch(_ game: Game, profile: URL) throws {
        guard game == .parasiteEve2 else { return }
        let root = folder(in: profile)
        let pointer = root.appending(path: "active.json")
        if let data = try? Data(contentsOf: pointer),
           var json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let directory = json["directory"] as? String,
           let moved = relocated(directory, to: root), moved != directory {
            json["directory"] = moved
            let text = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys, .withoutEscapingSlashes])
            try text.write(to: pointer, options: .atomic)
        }
        let settings = GameSettings.file(game, profile: profile)
        var flat = FlatFile(at: settings)
        if let path = flat.value("hd_background_path"), let moved = relocated(path, to: root), moved != path {
            flat.set("hd_background_path", to: moved)
            try flat.write(to: settings)
        }
    }

    /// The same pack under `root`, for a path to a pack in any profile's mods/upscale; nil for anything else.
    static func relocated(_ path: String, to root: URL) -> String? {
        let url = URL(fileURLWithPath: path)
        let parent = url.deletingLastPathComponent().pathComponents.suffix(2)
        guard Array(parent) == ["mods", "upscale"], !url.lastPathComponent.isEmpty else { return nil }
        return root.appending(path: url.lastPathComponent).path
    }

    static func relativePath(from folder: URL, to destination: URL) -> String {
        let from = folder.standardizedFileURL.pathComponents, to = destination.standardizedFileURL.pathComponents
        var common = 0
        while common < min(from.count, to.count), from[common] == to[common] { common += 1 }
        return (Array(repeating: "..", count: from.count - common) + to[common...]).joined(separator: "/")
    }
}
