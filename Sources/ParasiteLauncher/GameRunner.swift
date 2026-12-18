import AppKit
import ParasiteLauncherKit
import ProcessKit
import SwiftData

@MainActor
final class GameRunner {
    let profileID: UUID
    let startedAt = Date.now
    let log: URL
    private let process: Shell.RunningCommand
    private(set) var stoppedByUser = false
    let profileFolder: URL
    private(set) var pid: Int32 = 0

    static func logFolder(for profile: Profile) -> URL {
        DataFolder.url.appending(path: "Logs/\(profile.uuid.uuidString)", directoryHint: .isDirectory)
    }

    enum StartError: Error, Equatable {
        case gameMissing, noDisc, discMissing(Int, String), couldNotStart(String)

        var message: String {
            switch self {
            case .gameMissing: String(localized: "The game's files are missing. Install them again: your saves stay.")
            case .noDisc: String(localized: "Choose the game's discs to play.")
            case .discMissing(let number, let name): String(localized: "Disc \(number) isn't where it was (\(name)). Connect its disk, or choose it again.")
            case .couldNotStart(let reason): String(localized: "Unable to start the game: \(reason)")
            }
        }

        var needsDisc: Bool {
            switch self {
            case .noDisc, .discMissing: true
            case .gameMissing, .couldNotStart: false
            }
        }

        init(_ problem: GameLaunch.Problem) {
            switch problem {
            case .missingExecutable: self = .gameMissing
            case .noDisc: self = .noDisc
            case .discMissing(let number, let name): self = .discMissing(number, name)
            case .profileNotReady: self = .couldNotStart(String(localized: "its folder can't be written."))
            }
        }
    }

    init(
        profile: Profile,
        discs: [Int: URL],
        onExit: @escaping @MainActor (Int32) -> Void
    ) throws(StartError) {
        let fm = FileManager.default
        let prep: GameLaunch.Prepared
        do {
            prep = try GameLaunch.prepare(profile.game, appBundle: profile.appBundle, profile: profile.folder, discs: discs)
        } catch {
            throw StartError(error)
        }

        let logs = Self.logFolder(for: profile)
        try? fm.createDirectory(at: logs, withIntermediateDirectories: true)
        Self.pruneLogs(in: logs, keep: 4)
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: "-")
        log = logs.appending(path: "\(stamp).log")
        fm.createFile(atPath: log.path, contents: nil)
        profileID = profile.uuid
        profileFolder = profile.folder

        let options = Shell.Options(directory: prep.workingDirectory, environment: prep.environment, stdout: .file(log), stderr: .merged)
        do {
            process = try Shell.start(prep.executable.path, prep.arguments, options: options) { output in
                let status = output.signal ?? output.status
                Task { @MainActor in onExit(status) }
            }
        } catch {
            throw .couldNotStart(error.localizedDescription)
        }
        pid = process.pid
    }

    var isRunning: Bool { process.isRunning }

    func stop() {
        stoppedByUser = true
        process.stop()
    }

    static func pruneLogs(in folder: URL, keep: Int) {
        let fm = FileManager.default
        let logs = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "log" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in logs.dropFirst(keep) { try? fm.removeItem(at: old) }
    }
}

extension AppModel {
    var isPlaying: Bool { playStartedAt != nil || startingGame }

    func play() async {
        guard !isPlaying, !isCheckingDiscs, install == nil, let profile = currentProfile else { return }
        let game = profile.game
        startingGame = true
        defer { startingGame = false }
        playFailure = nil
        lastGameFailure = nil
        saveEditorHint = nil
        saveEditorError = nil
        guard await restoreUnpackedDiscs(of: game) else { return }
        if autoBackupBeforePlay { await backUpQuietly(profile, label: "before play") }
        log.post(.info, "Starting \(profile.name) (\(game.repo) \(profile.gameVersion))", source: "Play")
        do {
            try HDPacks.link(profile: profile.folder, to: DataFolder.hdPacks(game))
            try HDPacks.prepareLaunch(game, profile: profile.folder)
        } catch {
            // The game still plays; it would download its own pack again.
            log.post(.warning, "Unable to share the HD backgrounds with \(profile.name): \(error.localizedDescription)", source: "Play")
        }
        do {
            running = try GameRunner(profile: profile, discs: discFiles(of: game)) { [weak self] status in
                self?.gameEnded(status: status)
            }
        } catch {
            log.post(.error, "\(error.message) (\(error))", source: "Play")
            playFailure = PlayFailure(profile: profile.uuid, error: error)
        }
    }

    var runningProfile: Profile? {
        running.flatMap { running in profiles.first { $0.uuid == running.profileID } }
    }

    func isPlaying(_ profile: Profile) -> Bool { running?.profileID == profile.uuid }

    /// Stop can come from the menu while another game's page shows: the question belongs on the running game's.
    func askToStop() {
        if let profile = runningProfile { show(profile) }
        confirmStop = true
    }

    func stopGame() {
        if running != nil { log.post(.info, "Stop", source: "Play") }
        running?.stop()
    }

    private func gameEnded(status: Int32) {
        guard let game = running else { return }
        if let profile = profiles.first(where: { $0.uuid == game.profileID }) {
            profile.playTime += Date.now.timeIntervalSince(game.startedAt)
            profile.lastPlayedAt = .now
            try? context.save()
        }
        if GameReport.isFailure(status: status, stoppedByUser: game.stoppedByUser) {
            lastGameFailure = GameFailure(
                profile: game.profileID,
                log: game.log,
                status: status,
                pid: game.pid,
                profileFolder: game.profileFolder
            )
        }
        let seconds = Int(Date.now.timeIntervalSince(game.startedAt))
        log.post(
            status == 0 || game.stoppedByUser ? .info : .error,
            "The game ended after \(seconds) s with status \(status)\(game.stoppedByUser ? " (stopped)" : ""). Log: \(game.log.path)",
            source: "Play"
        )
        running = nil
    }
}

struct PlayFailure: Equatable {
    var profile: UUID
    var error: GameRunner.StartError
}

struct GameFailure: Equatable {
    var profile: UUID
    var log: URL
    var status: Int32
    var pid: Int32
    var profileFolder: URL
}

struct LogSheetItem: Identifiable, Equatable {
    var log: URL
    var profileName: String
    var id: URL { log }
}

extension AppModel {
    func showGameLog() {
        guard let failure = lastGameFailure else { return }
        let name = profiles.first { $0.uuid == failure.profile }?.name
        logSheet = LogSheetItem(log: failure.log, profileName: name ?? currentGame.name)
    }

    static var reportFolder: URL {
        Store.isOverridden ? DataFolder.url.appending(path: "Reports", directoryHint: .isDirectory) : URL.desktopDirectory
    }

    @discardableResult
    func reportProblem(reveal: Bool = true) async -> URL? {
        guard let failure = lastGameFailure else { return nil }
        guard let profile = profiles.first(where: { $0.uuid == failure.profile }) else { return nil }
        let game = profile.game
        let files = GameReport.files(game, profile: failure.profileFolder, sessionLog: failure.log)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let about = """
        Parasite Launcher \(version)
        \(game.name) \(profile.gameVersion) (\(game.repo))
        macOS \(ProcessInfo.processInfo.operatingSystemVersionString), arm64
        Exit code: \(failure.status)
        Date: \(Date.now.formatted(.iso8601))

        What happened, and roughly when:

        """
        let folder = Self.reportFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            let zip = try await GameReport.makeZip(game, files: files, about: about, in: folder)
            log.post(.info, "Saved a problem report with \(files.count) files: \(zip.path)", source: "Report")
            if reveal { NSWorkspace.shared.activateFileViewerSelecting([zip]) }
            reportError = nil
            return zip
        } catch {
            log.post(.error, "Report a Problem failed: \(error)", source: "Report")
            reportError = error == .nothingToReport
                ? String(localized: "The game left nothing to report.")
                : String(localized: "Unable to save the report. There may not be enough space on the disk.")
            return nil
        }
    }
}
