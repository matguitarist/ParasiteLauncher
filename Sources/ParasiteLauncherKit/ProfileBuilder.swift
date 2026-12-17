import ArchiveKit
import Foundation
import ProcessKit

/// Unpacks a port's release, and prepares a profile's folders.
public enum ProfileBuilder {
    public enum Failure: Error, Equatable, Sendable {
        case missingApp(String)
        /// The app's signature doesn't hold: changed after its author signed it, or damaged.
        case badSignature
        case installFailed(String)
    }

    /// Everything a game writes goes here, inside the profile.
    public static func data(in profile: URL) -> URL {
        profile.appending(path: "data", directoryHint: .isDirectory)
    }

    public static func appBundle(_ game: Game, version: String, in releases: URL) -> URL {
        releases.appending(path: "\(game.rawValue)/\(version)/\(game.appBundleName)", directoryHint: .isDirectory)
    }

    /// Unpacks the release whole (the app, its Save Editor and its `lang` folder stay side by side) into
    /// `<releases>/<game>/<version>/`, and returns the app. The zip is notarized, so the app is used exactly as signed.
    @discardableResult
    public static func unpackRelease(_ game: Game, zip: URL, version: String, into releases: URL,
                                     checkSignature: Bool = true) async throws -> URL {
        let fm = FileManager.default
        let app = appBundle(game, version: version, in: releases)
        if isRunnable(app, game) { return app }

        let target = app.deletingLastPathComponent()
        let parent = target.deletingLastPathComponent()
        let staging = parent.appending(path: ".stage-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? fm.removeItem(at: staging) }
        do {
            try fm.createDirectory(at: parent, withIntermediateDirectories: true)
            try await Zip.unpack(zip, into: staging, maxBytes: 2_000_000_000, maxEntries: 20_000)
            let content = Zip.contentFolder(staging)
            let staged = content.appending(path: game.appBundleName, directoryHint: .isDirectory)
            guard isRunnable(staged, game) else { throw Failure.missingApp(game.appBundleName) }
            if checkSignature {
                let check = try await Shell.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", staged.path],
                                                options: Shell.Options(stdout: .discard, stderr: .discard))
                guard check.succeeded else { throw Failure.badSignature }
            }
            // Only a folder without a runnable app gets here, so nothing that works is replaced.
            if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
            try fm.moveItem(at: content, to: target)
        } catch let error as CancellationError {
            throw error
        } catch let failure as Failure {
            throw failure
        } catch {
            throw Failure.installFailed("\(error)")
        }
        return app
    }

    /// Whether this release is already unpacked, for another profile or by an earlier install.
    public static func isInstalled(_ game: Game, version: String, in releases: URL) -> Bool {
        isRunnable(appBundle(game, version: version, in: releases), game)
    }

    static func isRunnable(_ app: URL, _ game: Game) -> Bool {
        FileManager.default.isExecutableFile(atPath: app.appending(path: "Contents/MacOS/\(game.executableName)").path)
    }

    /// Makes a profile's data folder and, the first time, its settings file. The first game opens its own setup wizard
    /// when that file is missing, and the wizard can move its storage out of the profile.
    public static func prepare(_ game: Game, profile: URL) throws(Failure) {
        let fm = FileManager.default
        let data = data(in: profile)
        do {
            try fm.createDirectory(at: data, withIntermediateDirectories: true)
            let settings = data.appending(path: game.settingsFile)
            if game == .parasiteEve, !fm.fileExists(atPath: settings.path) {
                // The game sends screenshots taken with its own key to a website unless this says no.
                try Data("[screenshots]\nauto_upload = false\n".utf8).write(to: settings, options: .atomic)
            }
        } catch {
            throw .installFailed(error.localizedDescription)
        }
    }
}
