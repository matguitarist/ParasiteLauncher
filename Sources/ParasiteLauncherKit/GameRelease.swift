import DownloadKit
import Foundation
import LauncherKit

/// One release of a port: its Apple silicon zip and the checksum GitHub or the release's SHA256SUMS gives for it.
public struct GameRelease: Equatable, Sendable, Codable {
    public var game: Game
    public var version: String
    public var zipName: String
    public var zipURL: URL
    public var size: Int
    public var sha256: String
    public var published: Date?

    public init(game: Game, version: String, zipName: String, zipURL: URL, size: Int, sha256: String, published: Date? = nil) {
        self.game = game
        self.version = version
        self.zipName = zipName
        self.zipURL = zipURL
        self.size = size
        self.sha256 = sha256
        self.published = published
    }

    public enum Failure: Error, Equatable, Sendable {
        case offline
        case github(Int)
        case badResponse
        case noMacBuild
        case noChecksum
        case damaged
    }

    static func options(_ session: URLSession, retry: RetryPolicy = .none) -> DownloadOptions {
        DownloadOptions(session: session, userAgent: "ParasiteLauncher", retry: retry)
    }

    public static func latest(_ game: Game, session: URLSession = .shared) async throws(Failure) -> GameRelease {
        let options = options(session)
        do {
            let response = try await GitHubRelease.latest(owner: Game.owner, repo: game.repo, token: nil, options: options)
            guard let asset = macAsset(of: game, in: response.assets.map(\.name)).flatMap(response.asset(named:)) else { throw Failure.noMacBuild }
            guard let hash = try await response.checksum(for: asset, options: options) else { throw Failure.noChecksum }
            return GameRelease(game: game, version: response.version, zipName: asset.name, zipURL: asset.url,
                               size: Int(asset.size), sha256: hash, published: response.published)
        } catch let failure as Failure {
            throw failure
        } catch {
            throw Failure(error)
        }
    }

    /// The game's own Mac zip among a release's files: a digit follows the prefix, so the Save Editor, the Translator
    /// and the other game never match.
    public static func macAsset(of game: Game, in names: [String]) -> String? {
        names.first { name in
            name.hasPrefix(game.assetPrefix + "-") && name.hasSuffix("-macos-arm64.zip")
                && name.dropFirst(game.assetPrefix.count + 1).first?.isNumber == true
        }
    }

    public func zipFile(in downloads: URL) -> URL {
        downloads.appending(path: "\(game.rawValue)/\(version)", directoryHint: .isDirectory).appending(path: zipName)
    }

    public func isDownloaded(in downloads: URL) -> Bool {
        !sha256.isEmpty && (try? SHA256Hex.ofFile(zipFile(in: downloads))) == sha256
    }

    public func download(into downloads: URL, session: URLSession = .shared,
                         progress: (@Sendable (Int, Int) -> Void)? = nil) async throws -> URL {
        let final = zipFile(in: downloads)
        let size = size
        do {
            try await Download.file(zipURL, to: final, sha256: sha256, options: Self.options(session, retry: .standard)) { step in
                progress?(Int(step.received), step.total.map(Int.init) ?? size)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled && Task.isCancelled {
            throw CancellationError()
        } catch {
            throw Failure(error)
        }
        return final
    }
}

extension GameRelease.Failure {
    init(_ error: any Error) {
        switch error {
        case let error as DownloadError where error.status != nil: self = .github(error.status ?? 0)
        case DownloadError.checksumMismatch: self = .damaged
        case DownloadError.badResponse, DownloadError.invalidChecksum, DownloadError.rangesNotSupported: self = .badResponse
        default: self = .offline
        }
    }
}

extension Game {
    public var upstream: UpstreamRepo { UpstreamRepo(owner: Self.owner, repo: repo) }
}
