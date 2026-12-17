import Foundation

/// The two games, and everything that differs between their native ports by khasinski. Adding a game means adding a case
/// here; nothing else in the launcher names a repository, an environment variable or a settings file.
public enum Game: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case parasiteEve = "pe1"
    case parasiteEve2 = "pe2"

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .parasiteEve: "Parasite Eve"
        case .parasiteEve2: "Parasite Eve II"
        }
    }

    // MARK: The port's releases

    public static let owner = "khasinski"

    public var repo: String {
        switch self {
        case .parasiteEve: "parasite-eve-pc"
        case .parasiteEve2: "parasite-eve-ii-pc"
        }
    }

    public var page: URL { URL(string: "https://github.com/\(Self.owner)/\(repo)")! }

    /// A release's Mac zip is "<prefix>-<version>-macos-arm64.zip". The same release also has "<prefix>-Save-Editor-…"
    /// and "<prefix>-Translator-…" zips.
    public var assetPrefix: String {
        switch self {
        case .parasiteEve: "Parasite-Eve"
        case .parasiteEve2: "Parasite-Eve-II"
        }
    }

    public var appBundleName: String { "\(name).app" }
    public var executableName: String { name }

    // MARK: Discs

    /// The second game's port is built from the North American release only.
    public var regions: [Region] {
        switch self {
        case .parasiteEve: [.northAmerica, .japan]
        case .parasiteEve2: [.northAmerica]
        }
    }

    public var readsCHD: Bool { self == .parasiteEve }

    /// The first game starts from either disc and asks for the other; the second always starts from Disc 1.
    public func canPlay(discs: Set<Int>) -> Bool {
        switch self {
        case .parasiteEve: !discs.isEmpty
        case .parasiteEve2: discs.contains(1)
        }
    }

    // MARK: Files in a profile's data folder

    public var settingsFile: String {
        switch self {
        case .parasiteEve: "parasite-eve.toml"
        case .parasiteEve2: "settings.ini"
        }
    }

    /// The first game has mods and translations built in or added as files; the second has neither yet.
    public var hasMods: Bool { self == .parasiteEve }

    /// Names used to find box art, logos, fan art and manuals in a media folder.
    public var releaseNames: [String] {
        switch self {
        case .parasiteEve:
            ["Parasite Eve (USA) (Disc 1)", "Parasite Eve (USA)", "Parasite Eve (USA) (Disc 2)", "Parasite Eve (Japan) (Disc 1)", "Parasite Eve"]
        case .parasiteEve2:
            ["Parasite Eve II (USA) (Disc 1)", "Parasite Eve II (USA)", "Parasite Eve II (USA) (Disc 2)", "Parasite Eve II", "Parasite Eve 2"]
        }
    }
}

public enum Region: String, Codable, Sendable {
    case northAmerica = "usa"
    case japan
}
