import LauncherKitUI
import ParasiteLauncherKit
import SwiftData
import SwiftUI

/// The settings of one profile, read from and written to the game's own file.
struct ProfileSettings<Content: View>: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Profile.installedAt, order: .reverse) private var profiles: [Profile]
    @State private var settings = GameSettings()
    @State private var loaded: UUID?
    @State private var failure: String?
    @ViewBuilder let content: (Game, Binding<GameSettings>) -> Content

    var body: some View {
        if let profile = model.currentProfile ?? profiles.first {
            let isPlaying = model.isPlaying(profile)
            ProfileSettingsSection(profiles: profiles, current: profile, isPlaying: isPlaying,
                                   title: { $0.name == $0.game.name ? $0.name : "\($0.name) (\($0.game.name))" }) {
                model.select($0)
            }
            .onAppear { load(profile) }
            .onChange(of: profile.uuid) { load(profile) }
            // The game can have changed its own file while it ran.
            .onChange(of: isPlaying) { load(profile) }
            .onChange(of: settings) { save(profile) }
            content(profile.game, $settings)
                .disabled(isPlaying)
            SettingsErrorSection(failure)
        } else {
            Section {
                Text("Install a game first: its settings show here.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func load(_ profile: Profile) {
        failure = nil
        settings = GameSettings.load(profile.game, profile: profile.folder)
        loaded = profile.uuid
    }

    private func save(_ profile: Profile) {
        guard loaded == profile.uuid, !model.isPlaying(profile) else { return }
        do {
            try settings.save(profile.game, profile: profile.folder)
            failure = nil
        } catch {
            model.log.post(.error, "Unable to save the settings of \(profile.name): \(error)", source: "Settings")
            failure = String(localized: "Unable to save these settings.")
        }
    }
}

struct DisplaySettingsView: View {
    var body: some View {
        ProfileSettings { game, $settings in
            Section {
                Picker("Picture detail", selection: $settings.detail) {
                    ForEach(details(settings), id: \.self) { detail in
                        Text(detail == 1 ? String(localized: "1× (original)") : "\(detail)×").tag(detail)
                    }
                }
                Toggle("Widescreen (16:9)", isOn: $settings.widescreen)
                    .onChange(of: settings.widescreen) { _, wide in
                        // The second game raises it by itself; show what it will use.
                        if wide, game == .parasiteEve2, settings.detail < 2 { settings.detail = 2 }
                    }
                if game == .parasiteEve {
                    Toggle("Full screen", isOn: $settings.fullscreen)
                    Toggle(isOn: $settings.smoothMotion) {
                        Text("Smoother motion")
                        Text("Draws extra frames between the game's own.")
                    }
                    Picker("V-Sync", selection: $settings.vsync) {
                        Text("Automatic").tag(GameSettings.VSync.automatic)
                        Text("On").tag(GameSettings.VSync.on)
                        Text("Off").tag(GameSettings.VSync.off)
                    }
                }
            } header: {
                Text("Picture")
            }
            Section {
                Toggle(isOn: $settings.geometryCorrection) {
                    Text("Steady 3D models")
                    Text("Removes the wobble of PlayStation polygons and textures.")
                }
                Toggle("Antialiasing", isOn: $settings.antialiasing)
                Toggle("Smooth model textures", isOn: $settings.modelFiltering)
                Toggle("Smooth lighting", isOn: $settings.dynamicLighting)
                Toggle(isOn: $settings.hdBackgrounds) {
                    Text("HD backgrounds")
                    Text("Download them once in the game: press Esc, then Mods. Every profile of the game uses the same copy. Needs 2× detail or more.")
                }
            } header: {
                Text("Enhancements")
            }
        }
    }

    /// The usual steps, and the file's own value when it's another one.
    private func details(_ settings: GameSettings) -> [Int] {
        Set(GameSettings.details + [settings.detail]).sorted()
    }
}

/// Settings › Sound: the profile's volume, in the game's own file.
struct SoundSettingsView: View {
    var body: some View {
        ProfileSettings { _, $settings in
            Section("Sound") {
                VolumeRow(value: $settings.volume)
            }
        }
    }
}

struct GameplaySettingsView: View {
    var body: some View {
        ProfileSettings { game, $settings in
            Section {
                switch game {
                case .parasiteEve:
                    Picker("Fast-forward speed", selection: $settings.fastForward) {
                        ForEach(2...4, id: \.self) { Text(verbatim: "\($0)×").tag($0) }
                    }
                    Picker("Fast-forward button", selection: $settings.fastForwardToggles) {
                        Text("Hold").tag(false)
                        Text("Press once").tag(true)
                    }
                case .parasiteEve2:
                    Picker("Movement", selection: $settings.screenRelativeMovement) {
                        Text("Original").tag(false)
                        Text("Follows the camera").tag(true)
                    }
                }
            } header: {
                Text("Controls")
            } footer: {
                switch game {
                case .parasiteEve: Text("Choose the fast-forward button in the Controls tab.")
                case .parasiteEve2: Text("Set keys and buttons in the game: press Esc, then Controls.")
                }
            }
        }
    }
}
