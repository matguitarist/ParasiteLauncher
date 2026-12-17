import AppShellUpdates
import FileKit
import Foundation
import ParasiteLauncherKit
import SwiftData

@Model
final class Profile {
    var name: String
    var gameRaw: String
    var gameVersion: String
    var installedAt: Date = Date.now
    var lastPlayedAt: Date?
    var playTime: Double = 0
    var uuid: UUID = UUID()

    init(name: String, game: Game, gameVersion: String) {
        self.name = name
        gameRaw = game.rawValue
        self.gameVersion = gameVersion
    }

    var game: Game { Game(rawValue: gameRaw) ?? .parasiteEve }
    var folder: URL { DataFolder.profiles.appending(path: uuid.uuidString, directoryHint: .isDirectory) }
    var savesFolder: URL { game.saves.saves(game: folder) }
    var appBundle: URL { ProfileBuilder.appBundle(game, version: gameVersion, in: DataFolder.releases) }
}

/// One of the player's disc images, read where it is. The second game's CHD is played from an unpacked copy.
@Model
final class DiscSource {
    var gameRaw: String
    var number: Int
    var regionRaw: String?
    var formatRaw: String
    var path: String
    var bookmark: Data?

    init(_ disc: DiscCheck.Disc) {
        gameRaw = disc.game.rawValue
        number = disc.number
        regionRaw = disc.region.rawValue
        formatRaw = disc.format.rawValue
        path = disc.url.path
        bookmark = try? disc.url.bookmarkData(options: .minimalBookmark)
    }

    var game: Game { Game(rawValue: gameRaw) ?? .parasiteEve }
    var region: Region? { regionRaw.flatMap(Region.init) }

    /// Follows the file when it's moved or renamed on the same disk.
    var url: URL {
        if FileManager.default.fileExists(atPath: path) { return URL(fileURLWithPath: path) }
        var stale = false
        if let bookmark, let found = try? URL(resolvingBookmarkData: bookmark, options: .withoutMounting, bookmarkDataIsStale: &stale) { return found }
        return URL(fileURLWithPath: path)
    }

    var name: String { url.lastPathComponent }
    var needsUnpacking: Bool { formatRaw == DiscCheck.Format.chd.rawValue && !game.readsCHD }
    /// What the game gets: the unpacked copy when there is one, even if the CHD's disk isn't connected.
    var playURL: URL { (needsUnpacking ? UnpackedDisc.cue(game, number, in: DataFolder.discs) : nil) ?? url }
    var isMissing: Bool { !FileManager.default.fileExists(atPath: playURL.path) }
}

extension FolderMove.Failure {
    @MainActor var message: String {
        switch self {
        case .destinationExists(let name):
            String(localized: "That folder already has an item named “\(name)”. Choose another folder.")
        case .insideItself:
            String(localized: "Choose a folder outside the current data folder.")
        case .notEnoughSpace(let needed, let available):
            String(localized: "Not enough space: the data needs \(needed.formatted(.byteCount(style: .file).locale(.app))), the disk has \(available.formatted(.byteCount(style: .file).locale(.app))) free.")
        case .copyFailed:
            String(localized: "Unable to move the data. The old folder is unchanged.")
        case .verifyFailed(let path):
            String(localized: "The copy doesn't match the original (\(path)). The old folder is unchanged.")
        }
    }
}
