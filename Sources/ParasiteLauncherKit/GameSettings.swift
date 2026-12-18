import Foundation
import LauncherKit

/// The settings the launcher shows, read from and written to each port's own file. Only what the player changes here is
/// written; every other line stays, and the game stays free to change its own file.
public struct GameSettings: Equatable, Sendable {
    public enum VSync: Int, CaseIterable, Identifiable, Sendable {
        case automatic, on, off
        public var id: Int { rawValue }
    }

    public static let details = [1, 2, 4, 6, 8]

    // The defaults are the games' own, for a key their file doesn't have yet.
    /// Times the PlayStation's own resolution.
    public var detail = 1
    public var widescreen = false
    public var geometryCorrection = true
    public var antialiasing = false
    public var modelFiltering = false
    public var dynamicLighting = false
    public var volume = 100
    public var hdBackgrounds = true

    // Parasite Eve only.
    public var fullscreen = false
    public var smoothMotion = false
    public var vsync = VSync.automatic
    public var fastForward = 2
    public var fastForwardToggles = false
    /// Its controller buttons, PadBinding values.
    public var pads = GameSettings.defaultPads

    // Parasite Eve II only.
    public var screenRelativeMovement = false

    public init() {}

    /// One setting in a port's file.
    struct Field: Sendable {
        var section: String
        var key: String
        var get: @Sendable (GameSettings) -> String
        /// Leaves the setting as it is when the text isn't a value it can have.
        var set: @Sendable (inout GameSettings, String) -> Void
    }

    static func fields(_ game: Game) -> [Field] {
        func flag(_ section: String, _ key: String, _ path: WritableKeyPath<GameSettings, Bool> & Sendable) -> Field {
            let words = game == .parasiteEve ? ("true", "false") : ("1", "0")
            return Field(section: section, key: key, get: { $0[keyPath: path] ? words.0 : words.1 }, set: { settings, text in
                switch text {
                case "true", "1": settings[keyPath: path] = true
                case "false", "0": settings[keyPath: path] = false
                default: break
                }
            })
        }
        func number(_ section: String, _ key: String, _ range: ClosedRange<Int>, _ path: WritableKeyPath<GameSettings, Int> & Sendable) -> Field {
            Field(section: section, key: key, get: { String($0[keyPath: path]) }, set: { settings, text in
                if let value = Int(text), range.contains(value) { settings[keyPath: path] = value }
            })
        }
        switch game {
        case .parasiteEve:
            return [
                number("graphics", "internal_resolution", 1...8, \.detail),
                flag("graphics", "fullscreen", \.fullscreen),
                flag("graphics", "widescreen", \.widescreen),
                flag("graphics", "frame_interpolation", \.smoothMotion),
                flag("graphics", "geometry_correction", \.geometryCorrection),
                flag("graphics", "antialiasing", \.antialiasing),
                flag("graphics", "model_filtering", \.modelFiltering),
                flag("graphics", "dynamic_lighting", \.dynamicLighting),
                Field(section: "graphics", key: "vsync", get: { String($0.vsync.rawValue) }, set: { settings, text in
                    if let value = Int(text).flatMap(VSync.init) { settings.vsync = value }
                }),
                number("audio", "volume", 0...100, \.volume),
                number("game", "speed", 2...4, \.fastForward),
                flag("game", "speed_toggle", \.fastForwardToggles),
                flag("mods", "hd_backgrounds", \.hdBackgrounds),
            ] + padFields()
        case .parasiteEve2:
            return [
                number("", "scale", 1...8, \.detail),
                flag("", "widescreen", \.widescreen),
                flag("", "geometry", \.geometryCorrection),
                flag("", "aa", \.antialiasing),
                flag("", "filter", \.modelFiltering),
                flag("", "light", \.dynamicLighting),
                number("", "volume", 0...100, \.volume),
                flag("", "hd_backgrounds", \.hdBackgrounds),
                flag("", "screen_relative_movement", \.screenRelativeMovement),
            ]
        }
    }

    static func file(_ game: Game, profile: URL) -> URL {
        ProfileBuilder.data(in: profile).appending(path: game.settingsFile)
    }

    public static func load(_ game: Game, profile: URL) -> GameSettings {
        let url = file(game, profile: profile)
        var settings = defaults(game)
        switch game {
        case .parasiteEve:
            let ini = IniFile.read(url)
            for field in fields(game) { ini.value(field.key, in: field.section).map { field.set(&settings, $0) } }
        case .parasiteEve2:
            let flat = FlatFile(at: url)
            for field in fields(game) { flat.value(field.key).map { field.set(&settings, $0) } }
        }
        return settings
    }

    public static func defaults(_ game: Game) -> GameSettings {
        var settings = GameSettings()
        // The second game's runtime starts with it off; the first game turns it on itself.
        if game == .parasiteEve2 { settings.geometryCorrection = false }
        return settings
    }

    /// Writes the settings that differ from the file's.
    public func save(_ game: Game, profile: URL) throws {
        let before = Self.load(game, profile: profile)
        let changed = Self.fields(game).filter { $0.get(self) != $0.get(before) }
        guard !changed.isEmpty else { return }
        try ProfileBuilder.prepare(game, profile: profile)
        let url = Self.file(game, profile: profile)
        switch game {
        case .parasiteEve:
            var ini = IniFile.read(url)
            for field in changed { ini.set(field.key, to: field.get(self), in: field.section) }
            try ini.write(to: url, unlessSameAs: nil)
        case .parasiteEve2:
            var flat = FlatFile(at: url)
            for field in changed { flat.set(field.key, to: field.get(self)) }
            try flat.write(to: url)
        }
    }
}

/// The first game's built-in mods: one switch, off until the player turns it on, read when the game starts.
public enum BuiltInMods {
    private static let key = "Manage mods/All mods"

    static func file(profile: URL) -> URL {
        ProfileBuilder.data(in: profile).appending(path: "pe_mods.ini")
    }

    public static func isOn(profile: URL) -> Bool {
        FlatFile(at: file(profile: profile)).value(key) == "1"
    }

    public static func set(_ on: Bool, profile: URL) throws {
        var flat = FlatFile(at: file(profile: profile))
        flat.set(key, to: on ? "1" : "0")
        try flat.write(to: file(profile: profile))
    }
}
