import DownloadKit
import Foundation
import ParasiteLauncherKit
import SwiftData

/// An install or update in progress, shown on its game's page.
struct InstallState: Equatable {
    enum Phase: Equatable {
        case checking
        case downloading(done: Int, total: Int)
        case unpacking
        case failed(String)
    }

    var id = UUID()
    var game: Game
    /// The profile being updated, nil for a new one.
    var target: UUID?
    var version: String?
    var phase = Phase.checking
}

extension AppModel {
    /// Installs the game's newest release into a new profile, or into `target`.
    func startInstall(_ game: Game, updating target: Profile? = nil) {
        guard install == nil, !isPlaying, !discs(of: game).isEmpty || target != nil else { return }
        choosingDiscs = nil
        let state = InstallState(game: game, target: target?.uuid)
        install = state
        installTask = Task { await performInstall(state) }
    }

    func retryInstall() {
        guard let failed = install else { return }
        install = nil
        startInstall(failed.game, updating: failed.target.flatMap { id in profiles.first { $0.uuid == id } })
    }

    func cancelInstall() {
        guard let install else { return }
        installTask?.cancel()
        installTask = nil
        self.install = nil
        log.post(.info, "Cancelled the \(install.game.name) install", source: "Install")
    }

    /// Late progress of a cancelled install must not bring its page back.
    private func report(_ id: UUID, version: String? = nil, _ phase: InstallState.Phase) {
        guard install?.id == id else { return }
        if let version { install?.version = version }
        install?.phase = phase
    }

    private func performInstall(_ state: InstallState) async {
        let game = state.game
        do {
            let release = try await releaseToInstall(game)
            try Task.checkCancellation()

            let zip: URL
            if ProfileBuilder.isInstalled(game, version: release.version, in: DataFolder.releases) {
                zip = release.zipFile(in: DataFolder.downloads)
            } else if await Self.isDownloaded(release, in: DataFolder.downloads) {
                log.post(.info, "Using the downloaded \(release.zipName)", source: "Install")
                zip = release.zipFile(in: DataFolder.downloads)
            } else {
                report(state.id, version: release.version, .downloading(done: 0, total: release.size))
                log.post(.info, "Downloading \(release.zipName)", source: "Install")
                zip = try await release.download(into: DataFolder.downloads) { done, total in
                    Task { @MainActor in self.report(state.id, .downloading(done: done, total: total)) }
                }
            }
            try Task.checkCancellation()

            report(state.id, version: release.version, .unpacking)
            try await ProfileBuilder.unpackRelease(game, zip: zip, version: release.version, into: DataFolder.releases)
            try Task.checkCancellation()

            if let existing = profiles.first(where: { $0.uuid == state.target }) {
                await backUpQuietly(existing, label: "before update")
                existing.gameVersion = release.version
                try? context.save()
                selections[game] = existing.uuid
                log.post(.info, "Updated \(existing.name) to \(release.version)", source: "Install")
            } else {
                let taken = profiles.map(\.name)
                let name = taken.contains(game.name) ? ProfileName.copy(of: game.name, existing: taken, suffix: String(localized: "Copy")) : game.name
                let profile = Profile(name: name, game: game, gameVersion: release.version)
                try ProfileBuilder.prepare(game, profile: profile.folder)
                context.insert(profile)
                try? context.save()
                selections[game] = profile.uuid
                log.post(.info, "Installed \(game.repo) \(release.version) as \(profile.name)", source: "Install")
            }
            // The unpacked release is kept; its zip isn't needed again.
            try? FileManager.default.removeItem(at: zip)
            if install?.id == state.id { install = nil }
        } catch is CancellationError {
            if install?.id == state.id { install = nil }
        } catch {
            log.post(.error, "The \(game.name) install failed: \(error)", source: "Install")
            let message = switch error {
            case let failure as GameRelease.Failure: failure.message
            case let failure as ProfileBuilder.Failure: failure.message
            default: error.localizedDescription
            }
            report(state.id, .failed(message))
        }
    }

    /// The newest release: from the last check while it's recent, or when GitHub can't be reached.
    private func releaseToInstall(_ game: Game) async throws -> GameRelease {
        let known = latestReleases[game]
        if let known, !UpdateCheck.isDue(lastCheck: known.checkedAt) { return known.release }
        do {
            let latest = try await UpdateCheck.fetch(game)
            remember(latest, for: game)
            return latest.release
        } catch {
            guard let known else { throw error }
            return known.release
        }
    }

    private nonisolated static func isDownloaded(_ release: GameRelease, in downloads: URL) async -> Bool {
        await Task.detached(priority: .userInitiated) { release.isDownloaded(in: downloads) }.value
    }

    private func remember(_ latest: UpdateCheck.Latest, for game: Game) {
        latestReleases[game] = latest
        try? UpdateCheck.write(latest, to: DataFolder.updateCache(game))
    }

    /// Looks for new releases: of both games when asked, else of those that have a profile and weren't checked today.
    func checkForGameUpdates(force: Bool) async {
        guard !checkingGameUpdates else { return }
        checkingGameUpdates = true
        defer { checkingGameUpdates = false }
        gameUpdateError = nil
        for game in Game.allCases {
            if !force, profiles(of: game).isEmpty || !UpdateCheck.isDue(lastCheck: latestReleases[game]?.checkedAt) { continue }
            do {
                let latest = try await UpdateCheck.fetch(game)
                remember(latest, for: game)
                log.post(.info, "Latest \(game.repo) release on GitHub: \(latest.version)", source: "Updates")
            } catch {
                log.post(.warning, "Could not check \(game.repo) for updates: \(error)", source: "Updates")
                if force { gameUpdateError = error.message }
            }
        }
    }

    func hasUpdate(for profile: Profile) -> Bool {
        guard let latest = latestReleases[profile.game] else { return false }
        return ReleaseVersion.isNewer(latest.version, than: profile.gameVersion)
    }
}

extension GameRelease.Failure {
    @MainActor var message: String {
        switch self {
        case .offline: String(localized: "Unable to reach GitHub. Check your internet connection and try again.")
        case .github(let status): String(localized: "GitHub returned HTTP \(status). Try again in a few minutes.")
        case .badResponse: String(localized: "GitHub returned an unexpected response.")
        case .noMacBuild: String(localized: "The latest release doesn't include a Mac version.")
        case .noChecksum: String(localized: "The release is missing a SHA-256 checksum, so it can't be verified.")
        case .damaged: String(localized: "The download didn't match its checksum and was removed. Try again.")
        }
    }
}

extension ProfileBuilder.Failure {
    @MainActor var message: String {
        switch self {
        case .missingApp(let name): String(localized: "The download doesn't contain \(name).")
        case .badSignature: String(localized: "The game's signature isn't valid, so it wasn't installed.")
        case .installFailed(let detail): String(localized: "Unable to set up the profile: \(detail)")
        }
    }
}
