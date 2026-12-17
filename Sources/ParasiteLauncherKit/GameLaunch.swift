import Foundation

/// How each port is started. The only file that knows their arguments and environment variables, which are the ones the
/// ports publish for launchers (recomplauncher.json) and document in their READMEs.
public enum GameLaunch {
    public struct Prepared: Equatable, Sendable {
        public var executable: URL
        public var arguments: [String]
        public var environment: [String: String]
        public var workingDirectory: URL
    }

    public enum Problem: Error, Equatable, Sendable {
        case missingExecutable
        case noDisc
        /// A disc was chosen, but its file isn't there now: moved, or on a disk that isn't connected.
        case discMissing(Int, String)
        case profileNotReady
    }

    public static func prepare(_ game: Game, appBundle: URL, profile: URL, discs: [Int: URL]) throws(Problem) -> Prepared {
        let fm = FileManager.default
        let executable = appBundle.appending(path: "Contents/MacOS/\(game.executableName)")
        guard fm.isExecutableFile(atPath: executable.path) else { throw .missingExecutable }
        guard game.canPlay(discs: Set(discs.keys)) else { throw .noDisc }
        for (number, url) in discs.sorted(by: { $0.key < $1.key }) where !fm.isReadableFile(atPath: url.path) {
            throw .discMissing(number, url.lastPathComponent)
        }
        do { try ProfileBuilder.prepare(game, profile: profile) } catch { throw .profileNotReady }

        let data = ProfileBuilder.data(in: profile).path
        var arguments: [String] = []
        var environment: [String: String]
        switch game {
        case .parasiteEve:
            if let disc = discs[1] { arguments += ["--disc", disc.path] }
            if let disc = discs[2] { arguments += ["--disc2", disc.path] }
            // The first moves settings, cards, mods and packs; the second also moves crash logs.
            environment = ["PE_CONFIG_HOME": data, "RECOMPLAUNCHER_DATA": data]
        case .parasiteEve2:
            if let disc = discs[1] { arguments += ["--disc", disc.path] }
            // An empty value means no Disc 2, so one left in the player's shell never gets in.
            environment = ["PE2_CONFIG_DIR": data, "PE2_MEMORY_CARD_DIR": data + "/memory-cards", "PE2_DISC2": discs[2]?.path ?? ""]
        }
        return Prepared(executable: executable, arguments: arguments, environment: environment, workingDirectory: profile)
    }
}
