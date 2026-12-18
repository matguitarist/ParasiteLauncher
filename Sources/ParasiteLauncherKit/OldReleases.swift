import DownloadKit
import Foundation

/// Versions of the ports that no profile plays any more: each is a whole release, about 25 MB, kept in
/// `<Data>/Releases/<game>/<version>/` until removed.
public enum OldReleases {
    public struct Release: Hashable, Sendable {
        public var game: Game
        public var version: String
        public var folder: URL
    }

    /// Every version folder of each game that isn't in `inUse`, oldest first.
    public static func unused(in releases: URL, inUse: [Game: Set<String>]) -> [Release] {
        let fm = FileManager.default
        return Game.allCases.flatMap { game -> [Release] in
            let folder = releases.appending(path: game.rawValue, directoryHint: .isDirectory)
            let names = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
            return names
                .filter { name in
                    var isFolder: ObjCBool = false
                    // A dot folder is an unpack in progress.
                    return !name.hasPrefix(".") && !(inUse[game]?.contains(name) ?? false)
                        && fm.fileExists(atPath: folder.appending(path: name).path, isDirectory: &isFolder) && isFolder.boolValue
                }
                .sorted { ReleaseVersion.isNewer($1, than: $0) }
                .map { Release(game: game, version: $0, folder: folder.appending(path: $0, directoryHint: .isDirectory)) }
        }
    }

    public static func remove(_ releases: [Release]) throws {
        for release in releases { try FileManager.default.removeItem(at: release.folder) }
    }
}
