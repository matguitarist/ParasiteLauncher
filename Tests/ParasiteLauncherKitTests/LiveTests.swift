import Foundation
@testable import ParasiteLauncherKit
import Testing

/// PE_LIVE=1 swift test …: the ports' real releases, looked up, downloaded and unpacked. The games are never started.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["PE_LIVE"] == "1"), .serialized)
struct LiveTests {
    @Test(arguments: Game.allCases) func installsTheLatestRelease(game: Game) async throws {
        let folder = try TestFolder()
        let latest = try await UpdateCheck.fetch(game)
        #expect(latest.release.zipName.hasPrefix(game.assetPrefix) && latest.release.sha256.count == 64)
        #expect(!latest.notes.isEmpty)
        let zip = try await latest.release.download(into: folder.url.appending(path: "Downloads"))
        let app = try await ProfileBuilder.unpackRelease(game, zip: zip, version: latest.version, into: folder.url.appending(path: "Releases"))
        #expect(ProfileBuilder.isRunnable(app, game))
        print("LIVE \(game.name) \(latest.version): \(latest.release.zipName)")
    }
}
