import Foundation

/// How each port's Save Editor is opened on a profile. Both ship beside the game, in the same release.
public struct SaveEditorLaunch: Equatable, Sendable {
    public var app: URL
    public var arguments: [String]
    public var environment: [String: String]
    /// The profile's first memory card.
    public var cards: URL
    /// The first game's editor opens `cards` by itself; the second's has to be shown the folder.
    public var opensCards: Bool

    public static func editor(_ game: Game, gameApp: URL) -> URL {
        gameApp.deletingLastPathComponent().appending(path: game.saveEditorBundleName, directoryHint: .isDirectory)
    }

    /// Whether this release has one: older ones may not.
    public static func isAvailable(_ game: Game, gameApp: URL) -> Bool {
        Bundle(url: editor(game, gameApp: gameApp))?.executableURL.map { FileManager.default.isExecutableFile(atPath: $0.path) } ?? false
    }

    public static func cards(_ game: Game, profile: URL) -> URL {
        let root = ProfileBuilder.data(in: profile).appending(path: "memory-cards", directoryHint: .isDirectory)
        // The first port's PsyZ cards are bu00 and bu10; the second port's memory_card.c makes card0 and card1.
        return root.appending(path: game == .parasiteEve ? "bu00" : "card0", directoryHint: .isDirectory)
    }

    public static func prepare(_ game: Game, gameApp: URL, profile: URL) throws(GameLaunch.Problem) -> SaveEditorLaunch {
        guard isAvailable(game, gameApp: gameApp) else { throw .missingExecutable }
        let cards = cards(game, profile: profile)
        do {
            try ProfileBuilder.prepare(game, profile: profile)
            try FileManager.default.createDirectory(at: cards, withIntermediateDirectories: true)
        } catch {
            throw .profileNotReady
        }
        let data = ProfileBuilder.data(in: profile).path
        switch game {
        case .parasiteEve:
            // Its settings folder also tells it the discs, for item pictures and names.
            return SaveEditorLaunch(app: editor(game, gameApp: gameApp), arguments: [cards.path],
                                    environment: ["PE_CONFIG_HOME": data, "RECOMPLAUNCHER_DATA": data], cards: cards, opensCards: true)
        case .parasiteEve2:
            return SaveEditorLaunch(app: editor(game, gameApp: gameApp), arguments: [],
                                    environment: ["PE2_CONFIG_DIR": data, "PE2_MEMORY_CARD_DIR": cards.deletingLastPathComponent().path],
                                    cards: cards, opensCards: false)
        }
    }
}

extension Game {
    public var saveEditorBundleName: String { "\(name) Save Editor.app" }
}
