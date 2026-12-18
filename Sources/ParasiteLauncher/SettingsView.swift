import AppKit
import AppShellUpdates
import ControllerKit
import FileKit
import ParasiteLauncherKit
import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.settingsTab) {
            ForEach(SettingsTab.allCases) { tab in
                page(tab)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
        .noInitialFocus()
    }

    @ViewBuilder
    private func page(_ tab: SettingsTab) -> some View {
        Form {
            switch tab {
            case .general: GeneralSettings()
            case .display: DisplaySettingsView()
            case .sound: SoundSettingsView()
            case .gameplay: GameplaySettingsView()
            case .controls: ControlsSettingsView()
            case .appearance: AppearanceSettings()
            case .updates:
                UpdateSettings()
                OldVersionsSection()
            }
        }
        .formStyle(.grouped)
        .fitsContent()
        .frame(width: 540)
    }
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, display, sound, gameplay, controls, appearance, updates

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .display: String(localized: "Display")
        case .sound: String(localized: "Sound")
        case .gameplay: String(localized: "Gameplay")
        case .controls: String(localized: "Controls")
        case .appearance: String(localized: "Appearance")
        case .updates: String(localized: "Updates")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .display: "display"
        case .sound: "speaker.wave.2"
        case .gameplay: "sparkles"
        case .controls: "gamecontroller"
        case .appearance: "paintpalette"
        case .updates: "arrow.triangle.2.circlepath"
        }
    }
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section("Language") {
            Picker("Language", selection: $model.language) {
                Text("System (\(AppLanguage.systemName))").tag(AppLanguage.system)
                ForEach(AppLanguage.available, id: \.self) { language in
                    Text(verbatim: language.name).tag(language)
                }
            }
            if model.language != AppLanguage.atLaunch {
                HStack {
                    Text("The new language applies after a restart.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Restart Now") { AppLanguage.relaunch() }
                }
            }
        }
        ForEach(Game.allCases) { DiscSettingsSection(game: $0) }
        Section {
            Toggle("Back up saves automatically before playing", isOn: $model.autoBackupBeforePlay)
        } header: {
            Text("Saves")
        } footer: {
            Text("Saves are always backed up before a game is updated.")
        }
        GameArtSection()
        DataFolderSection()
        AboutSection()
    }
}

/// Each game's discs, and where their files are.
struct DiscSettingsSection: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \DiscSource.number) private var discs: [DiscSource]
    let game: Game

    var body: some View {
        Section {
            ForEach([1, 2], id: \.self) { number in
                let disc = discs.first { $0.gameRaw == game.rawValue && $0.number == number }
                LabeledContent {
                    if let disc {
                        HStack {
                            if disc.isMissing {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .symbolRenderingMode(.multicolor)
                                    .accessibilityLabel(Text("Missing"))
                            }
                            Text(verbatim: disc.name)
                                .truncationMode(.middle)
                                .lineLimit(1)
                                .help(disc.url.path)
                            Button("Remove", systemImage: "xmark.circle.fill") { model.removeDisc(disc) }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                                .help("Forget this disc. The file stays.")
                                .disabled(model.isPlaying || model.isCheckingDiscs)
                        }
                    } else {
                        Text("Not added").foregroundStyle(.secondary)
                    }
                } label: {
                    Text("Disc \(number)")
                    if let region = disc?.region, game.regions.count > 1 { Text(region.name) }
                }
            }
            HStack {
                Spacer()
                Button("Choose Discs…") { model.chooseDiscs(for: game) }
                    .disabled(model.isPlaying || model.install != nil || model.isCheckingDiscs)
            }
        } header: {
            Text(game.name)
        }
    }
}

struct DataFolderSection: View {
    @Environment(AppModel.self) private var model
    @State private var choosing = false
    @State private var size: Int64?

    var body: some View {
        let folder = DataFolder.url
        Section {
            LabeledContent("Location") {
                Text(verbatim: folder.path(percentEncoded: false).replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                    .truncationMode(.middle)
                    .lineLimit(1)
                    .textSelection(.enabled)
                    .help(folder.path(percentEncoded: false))
            }
            LabeledContent("Size") {
                Text(size.map { $0.formatted(.byteCount(style: .file).locale(.app)) } ?? String(localized: "Calculating…"))
            }
            if let move = model.dataMove {
                ProgressView(value: Double(move.done), total: Double(max(move.total, 1))) {
                    Text("Moving the data folder…")
                }
            }
            if DataFolder.isMissing {
                Label("The disk with the data folder isn't connected. Connect it, then reopen Parasite Launcher.", systemImage: "externaldrive.badge.exclamationmark")
                    .symbolRenderingMode(.multicolor)
            }
            if let error = model.dataMoveError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
            HStack {
                Spacer()
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                    .help("Show the data folder in Finder")
                    .disabled(DataFolder.isMissing)
                Button("Move…") { choosing = true }
                    .help("Move profiles, saves and logs to another folder, such as an external drive")
                    .disabled(model.isPlaying || model.isCheckingDiscs || model.install != nil || model.dataMove != nil || DataFolder.isMissing)
            }
        } header: {
            Text("Data Folder")
        } footer: {
            Text(footer)
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            guard case .success(let parent) = result else { return }
            Task {
                await model.moveDataFolder(into: parent)
                await measure()
            }
        }
        .task { await measure() }
    }

    private var footer: String {
        if model.isPlaying { return String(localized: "Quit the game to move the data folder.") }
        if model.install != nil { return String(localized: "Wait for the install to finish to move the data folder.") }
        return String(localized: "The games, and profiles with their saves, mods and logs. Moving copies them, checks the copy, then deletes the old folder.")
    }

    private func measure() async {
        size = await Task.detached(priority: .utility) { DataFolder.size() }.value
    }
}

struct AboutSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            LabeledContent("Parasite Launcher", value: UpdateSettings.version)
            ForEach(Game.allCases) { game in
                LabeledContent {
                    Text(model.newestVersions[game].map { String(localized: "Version \($0)") } ?? String(localized: "Not installed yet"))
                } label: {
                    Link(game.name, destination: game.page)
                    Text("Native port by \(Credits.portAuthor)")
                }
            }
            LabeledContent("Built on") {
                HStack(spacing: Space.md) {
                    Link("PsyZ", destination: Credits.psyz)
                    Link("PE Decomp", destination: Credits.decomp1)
                    Link("PE2 Decomp", destination: Credits.decomp2)
                }
            }
            LabeledContent("Button icons") {
                Link(ControllerIcons.creditName, destination: ControllerIcons.creditURL)
            }
        } header: {
            Text("About")
        } footer: {
            Text("Parasite Launcher ships no game files. Unofficial: not affiliated with Square Enix or the ports' authors.")
        }
    }
}

enum AboutCredits {
    @MainActor static func credits(versions: [Game: String]) -> [AboutPanel.Credit] {
        let installed = Game.allCases.map { game in
            versions[game].map { "\(game.name) \($0)" } ?? String(localized: "\(game.name): not installed yet")
        }
        return [
            .text(installed.joined(separator: "\n")),
            .text(String(localized: "The native ports are by \(Credits.portAuthor), built on PsyZ and the games' decompilations.")),
            .links(Game.allCases.map { ($0.name, $0.page) } + [("PsyZ", Credits.psyz), (ControllerIcons.creditName, ControllerIcons.creditURL)]),
            .text(String(localized: "Parasite Launcher ships no game files. Unofficial: not affiliated with Square Enix or the ports' authors.")),
        ]
    }

    @MainActor static func make(versions: [Game: String]) -> NSAttributedString { AboutPanel.text(credits(versions: versions)) }

    @MainActor static func show(versions: [Game: String]) { AboutPanel.show(credits(versions: versions)) }
}

/// Port versions no profile plays any more, and the space they take.
struct OldVersionsSection: View {
    @Environment(AppModel.self) private var model
    @State private var unused: [OldReleases.Release] = []
    @State private var sizes: [URL: Int64] = [:]
    @State private var confirming = false
    @State private var failure: String?

    var body: some View {
        Section {
            if unused.isEmpty {
                Text("Every installed version is played by a profile.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(unused, id: \.self) { release in
                    LabeledContent {
                        Text(sizes[release.folder].map { $0.formatted(.byteCount(style: .file).locale(.app)) } ?? String(localized: "Calculating…"))
                    } label: {
                        Text(verbatim: "\(release.game.name) \(release.version)")
                    }
                }
                HStack {
                    Spacer()
                    Button("Remove Unused Versions…") { confirming = true }
                        .disabled(model.isPlaying || model.install != nil)
                }
            }
            if let failure {
                Label(failure, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
        } header: {
            Text("Older Versions")
        } footer: {
            Text("Versions that no profile plays. Removing them gives back their space; profiles and saves stay.")
        }
        .task(id: model.profiles.map(\.gameVersion)) { await refresh() }
        .confirmationDialog("Remove the unused versions?", isPresented: $confirming) {
            Button("Remove", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They can be downloaded again if a profile needs one.")
        }
    }

    private func refresh() async {
        var inUse = Dictionary(grouping: model.profiles, by: \.game).mapValues { Set($0.map(\.gameVersion)) }
        if let install = model.install, let version = install.version { inUse[install.game, default: []].insert(version) }
        let releases = DataFolder.releases
        let found = OldReleases.unused(in: releases, inUse: inUse)
        unused = found
        sizes = await Task.detached(priority: .utility) {
            Dictionary(uniqueKeysWithValues: found.map { ($0.folder, FolderMove.size(of: $0.folder, excluding: [])) })
        }.value
    }

    private func remove() {
        failure = nil
        do {
            try OldReleases.remove(unused)
            model.log.post(.info, "Removed unused versions: \(unused.map { "\($0.game.rawValue) \($0.version)" }.joined(separator: ", "))", source: "Updates")
        } catch {
            model.log.post(.error, "Unable to remove unused versions: \(error.localizedDescription)", source: "Updates")
            failure = String(localized: "Some versions couldn't be removed.")
        }
        Task { await refresh() }
    }
}

struct UpdateSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section("Automatic Updates") {
            Toggle(isOn: $model.checksForUpdates) {
                Text("Check for updates automatically")
                Text(updatesNote)
            }
            .disabled(!AppUpdater.shared.isAvailable)
            LabeledContent("Version \(Self.version)") {
                Button("Check Now") { AppUpdater.shared.checkForUpdates() }
                    .disabled(!AppUpdater.shared.isAvailable)
            }
        }
        Section("Games") {
            ForEach(Game.allCases) { game in
                LabeledContent(game.name) {
                    Text(model.latestReleases[game].map { String(localized: "Latest: \($0.version)") } ?? String(localized: "Not checked yet"))
                }
            }
            if let error = model.gameUpdateError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
            HStack {
                Spacer()
                Button("Check for Game Updates") {
                    Task { await model.checkForGameUpdates(force: true) }
                }
                .disabled(model.checkingGameUpdates || model.install != nil)
            }
        }
    }

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }

    private var updatesNote: String {
        guard AppUpdater.shared.isAvailable else { return String(localized: "Updates are off in this build.") }
        guard let last = AppUpdater.shared.lastCheck else { return String(localized: "Looks once a day for a new version on GitHub.") }
        return String(localized: "Looks once a day for a new version on GitHub. Last checked \(last.formatted(.relative(presentation: .named))).")
    }
}
