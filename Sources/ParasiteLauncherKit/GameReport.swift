import Foundation
import LauncherKit

/// Problem reports and the game log, through LauncherKit's ProblemReport and GameLog.
public enum GameReport {
    /// The shared report rules, plus disc images, memory cards and quick saves.
    public static let report = ProblemReport(excluded: ProblemReport.standardExcluded.union(["cue", "chd", "img", "mcd", "pec"]))

    public static let parser = GameLog.Parser()

    public static func isFailure(status: Int32, stoppedByUser: Bool) -> Bool {
        ProblemReport.isFailure(status: status, stoppedByUser: stoppedByUser, crashFilesBefore: [], after: [])
    }

    /// The session log, the settings, and the port's newest crash reports.
    public static func files(_ game: Game, profile: URL, sessionLog: URL?) -> [URL] {
        let fm = FileManager.default
        let data = ProfileBuilder.data(in: profile)
        var files = [sessionLog, data.appending(path: game.settingsFile)].compactMap { $0 }
        let crashes: [URL]
        switch game {
        case .parasiteEve: crashes = contents(of: data.appending(path: "logs", directoryHint: .isDirectory))
        case .parasiteEve2: crashes = contents(of: data).filter { $0.lastPathComponent.hasPrefix("parasite-eve-ii-crash-") }
        }
        files += crashes
            .filter { ["log", "txt"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .prefix(3)
        return files.filter { fm.fileExists(atPath: $0.path) && report.mayInclude($0) }
    }

    private static func contents(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
    }

    public static func makeZip(_ game: Game, files: [URL], about: String, in folder: URL, date: Date = .now) async throws(ProblemReport.Failure) -> URL {
        try await report.makeZip(files: files, about: about, in: folder, game: game.name, date: date)
    }
}
