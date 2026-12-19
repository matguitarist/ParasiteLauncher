import DownloadKit
import Foundation
@_exported import LauncherKit

/// Whether a newer release of one game exists.
/// GitHub is asked at most once a day, and the answer is kept in a small file so the Play page can say so offline.
public enum UpdateCheck {
    /// The newest release when GitHub was last asked, with the notes of recent releases, newest first.
    public typealias Latest = LatestRelease<GameRelease>

    public static func isDue(lastCheck: Date?, now: Date = .now) -> Bool {
        UpdateSchedule.isDue(lastCheck: lastCheck, now: now)
    }

    /// Asks GitHub for the latest release (with its checksum, as an install would) and recent notes.
    public static func fetch(_ game: Game, session: URLSession = .shared, now: Date = .now) async throws(GameRelease.Failure) -> Latest {
        let release = try await GameRelease.latest(game, session: session)
        let notes = (try? await GameRelease.recentNotes(game, session: session)) ?? []
        return Latest(release: release, notes: notes, checkedAt: now)
    }

    public static func read(from file: URL) -> Latest? {
        UpdateSchedule.readCache(Latest.self, from: file)
    }

    public static func write(_ latest: Latest, to file: URL) throws {
        try UpdateSchedule.writeCache(latest, to: file)
    }
}

extension GameRelease: VersionedRelease {}

extension GameRelease {
    /// The notes of the last 10 published releases, newest first (one API call).
    static func recentNotes(_ game: Game, session: URLSession = .shared) async throws(Failure) -> [VersionChanges] {
        do {
            return VersionChanges.notes(from: try await GitHubRelease.all(owner: Game.owner, repo: game.repo, limit: 10, token: nil, options: options(session)))
        } catch {
            throw Failure(error)
        }
    }
}
