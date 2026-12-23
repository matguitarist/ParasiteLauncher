import AppKit
import AppShellUpdates
import AppTestKit
import ControllerKit
import DownloadKit
import FileKit
import LogKit
import LogKitUI
import ParasiteLauncherKit
import ProcessKit
import SwiftData
import SwiftUI

@main
struct ParasiteLauncherApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel(container: Store.makeContainer())

    init() {
        ThemeStore.configure(brand: AccentOption(id: "brand", name: "Ember", shades: .init(light: 0xFFB07A, base: 0xD9480F, deep: 0x9A3412)))
    }

    var body: some Scene {
        Window("Parasite Launcher", id: "main") {
            ContentView()
                .environment(model)
                .whatsNew(app: "Parasite Launcher", repository: "matguitarist/ParasiteLauncher")
                .themed()
                .overlay { if GridOverlay.enabled { GridOverlay() } }
                .frame(minWidth: 820, minHeight: 520)
                .modelContainer(model.container)
        }
        .defaultSize(width: 1000, height: 680)
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()
            ToolbarCommands()
            CommandGroup(replacing: .newItem) {
                Button("Choose Discs…") { model.chooseDiscs(for: model.currentGame) }
                    .keyboardShortcut("o")
                    .disabled(model.isCheckingDiscs || model.install != nil)
            }
            CommandMenu("Game") {
                Button("Play") { model.sidebar = SidebarItem(model.currentGame); Task { await model.play() } }
                    .keyboardShortcut("r")
                    .disabled(model.isPlaying || model.isCheckingDiscs || model.install != nil || model.currentProfile == nil)
                Button("Stop") { model.askToStop() }
                    .keyboardShortcut(".")
                    .disabled(!model.isPlaying)
                Divider()
                Button("Check for Game Updates") { Task { await model.checkForGameUpdates(force: true) } }
                    .disabled(model.checkingGameUpdates || model.install != nil)
            }
            CommandMenu("Profile") {
                let profile = model.currentProfile
                let off = profile == nil || model.renameTarget != nil || model.deleteTarget != nil
                Button("Rename…") { model.renameTarget = profile }
                    .disabled(off)
                Button("Duplicate") { if let profile { model.startDuplicate(profile) } }
                    .keyboardShortcut("d")
                    .disabled(off || model.duplicating || profile.map(model.isBusy) == true)
                Button("Show in Finder") { if let profile { model.reveal(profile) } }
                    .keyboardShortcut("r", modifiers: [.command, .option])
                    .disabled(off)
                Divider()
                Button("Back Up Saves") { if let profile { model.startBackup(profile) } }
                    .keyboardShortcut("b")
                    .disabled(off || model.backingUp || model.backupsFor != nil)
                Button("Saves…") { model.backupsFor = profile }
                    .keyboardShortcut("b", modifiers: [.command, .shift])
                    .disabled(off || model.backupsFor != nil)
                Divider()
                Button("Delete…") { model.deleteTarget = profile }
                    .keyboardShortcut(.delete)
                    .disabled(off || profile.map(model.isBusy) == true)
            }
            PageCommands(pages: SidebarItem.allCases, title: \.title) { model.sidebar = $0 }
            StandardCommands(
                app: "Parasite Launcher",
                repository: "matguitarist/ParasiteLauncher",
                updates: AppUpdates(isAvailable: AppUpdater.shared.isAvailable) { AppUpdater.shared.checkForUpdates() },
                about: { AboutCredits.show(versions: model.newestVersions) },
                log: .page { model.sidebar = .log },
                logShortcut: KeyboardShortcut("l", modifiers: [.command, .option])
            ) {
                ForEach(Game.allCases) { game in
                    Button("\(game.name) Port on GitHub") { NSWorkspace.shared.open(game.page) }
                }
            }
        }

        Settings {
            SettingsView()
                .environment(model)
                .themed()
                // Its own scene: without this, @Query in Settings finds nothing.
                .modelContainer(model.container)
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        _ = AppUpdater.shared
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@Observable
final class AppModel {
    var sidebar: SidebarItem? = .parasiteEve {
        didSet {
            guard let game = sidebar?.game else { return }
            currentGame = game
            if choosingDiscs != game { choosingDiscs = nil }
        }
    }
    /// The game of the last game page seen: what the menus, Mods and Settings act on.
    private(set) var currentGame = Game.parasiteEve
    var gameArt: [Game: GameArt] = [:]
    var showsArt = Store.isOverridden || UserDefaults.standard.object(forKey: AppModel.showsArtKey) as? Bool ?? true {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(showsArt, forKey: AppModel.showsArtKey) }
            refreshArt()
        }
    }
    var artFolder: URL? = Store.isOverridden ? nil : UserDefaults.standard.string(forKey: AppModel.artFolderKey).map { URL(fileURLWithPath: $0, isDirectory: true) } {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(artFolder?.path, forKey: AppModel.artFolderKey) }
            refreshArt()
        }
    }
    var settingsTab: SettingsTab = .general
    /// The connected controllers, for Settings › Controls.
    let controllers = ControllerMonitor.forApp(defaults: Store.isOverridden ? nil : .standard)
    var language = AppLanguage.current {
        didSet { language.apply() }
    }
    var checksForUpdates = AppUpdater.shared.automaticallyChecks {
        didSet { AppUpdater.shared.automaticallyChecks = checksForUpdates }
    }
    var autoBackupBeforePlay = Store.isOverridden ? false : UserDefaults.standard.bool(forKey: "autoBackupBeforePlay") {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(autoBackupBeforePlay, forKey: "autoBackupBeforePlay") }
        }
    }

    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let log = Store.log
    let logViewer: LogViewerModel

    var discStates: [Game: DiscState] = [:]
    var showChooser = false
    /// The game whose drop zone shows even though it has a profile.
    var choosingDiscs: Game?
    var selections: [Game: UUID] = [:]

    var profiles: [Profile] {
        (try? context.fetch(FetchDescriptor<Profile>(sortBy: [SortDescriptor(\.installedAt, order: .reverse)]))) ?? []
    }

    func profiles(of game: Game) -> [Profile] { profiles.filter { $0.game == game } }

    /// The port version of each game's newest profile.
    var newestVersions: [Game: String] {
        Dictionary(Game.allCases.compactMap { game in profiles(of: game).first.map { (game, $0.gameVersion) } }, uniquingKeysWith: { first, _ in first })
    }

    var currentProfile: Profile? { currentProfile(of: currentGame) }

    func currentProfile(of game: Game) -> Profile? {
        let all = profiles(of: game)
        return all.first { $0.uuid == selections[game] } ?? all.first
    }

    /// Makes a profile its game's current one, and its game the current game. The page on screen stays.
    func select(_ profile: Profile) {
        selections[profile.game] = profile.uuid
        currentGame = profile.game
    }

    /// Selects a profile and opens its game's page.
    func show(_ profile: Profile) {
        select(profile)
        sidebar = SidebarItem(profile.game)
    }

    var running: GameRunner? { didSet { playStartedAt = running?.startedAt } }
    var playStartedAt: Date?
    var startingGame = false
    var playFailure: PlayFailure?
    var confirmStop = false
    var lastGameFailure: GameFailure?
    var logSheet: LogSheetItem?
    var reportError: String?

    var install: InstallState?
    var installTask: Task<Void, Never>?

    var latestReleases: [Game: UpdateCheck.Latest] = [:]
    var checkingGameUpdates = false
    var gameUpdateError: String?

    var dataMove: (done: Int64, total: Int64)?
    var dataMoveError: String?
    var dataFolderMoves = 0

    var renameTarget: Profile?
    var deleteTarget: Profile?
    var duplicating = false
    var profileMessage: ProfileMessage?
    var backupsFor: Profile?
    /// The profile whose Save Editor was just opened, when the editor has to be shown the card folder.
    var saveEditorHint: UUID?
    var saveEditorError: String?
    var backingUp = false
    var backupMessage: String?
    var backupError: String?

    init(container: ModelContainer) {
        self.container = container
        logViewer = LogViewerModel(store: Store.log)
    }

    func moveDataFolder(into parent: URL) async {
        guard !isPlaying, !isCheckingDiscs, install == nil, dataMove == nil else { return }
        dataMoveError = nil
        dataMove = (0, 0)
        let source = DataFolder.url
        let keeping = DataFolder.keeping(for: source)
        let result = await Task.detached(priority: .userInitiated) { () -> Result<URL, FolderMove.Failure> in
            let scoped = parent.startAccessingSecurityScopedResource()
            defer { if scoped { parent.stopAccessingSecurityScopedResource() } }
            return Result { () throws(FolderMove.Failure) in
                try FolderMove.move(source, into: parent, keeping: keeping) { done, total in
                    Task { @MainActor in self.dataMove = (done, total) }
                }
            }
        }.value
        switch result {
        case .success(let moved):
            log.post(.info, "Moved the data folder from \(source.path) to \(moved.path)", source: "Data")
            DataFolder.setLocation(moved)
            dataFolderMoves += 1
        case .failure(let failure):
            log.post(.error, "Unable to move the data folder to \(parent.path): \(failure)", source: "Data")
            dataMoveError = failure.message
        }
        dataMove = nil
    }

    func load() {
        let count = (try? context.fetchCount(FetchDescriptor<Profile>())) ?? 0
        log.post(.info, "Opened the database (\(count) profiles)", source: "App")
        refreshArt()
        for game in Game.allCases { latestReleases[game] = UpdateCheck.read(from: DataFolder.updateCache(game)) }
        if DataFolder.isMissing {
            log.post(.warning, "The data folder's disk isn't connected: \(DataFolder.url.path)", source: "Data")
        }
        if !Store.isOverridden, !profiles.isEmpty {
            Task { await checkForGameUpdates(force: false) }
        }
    }
}

nonisolated enum Store {
    static var isOverridden: Bool { TestRun.isTestRun() }

    static var url: URL {
        if let test = TestRun.store() { return test }
        let dir = URL.applicationSupportDirectory.appending(path: "ParasiteLauncher", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "ParasiteLauncher.store")
    }

    static func makeContainer() -> ModelContainer {
        do {
            return try ModelContainer(for: Profile.self, DiscSource.self, configurations: ModelConfiguration(url: url))
        } catch {
            fatalError("Could not open the database at \(url.path): \(error)")
        }
    }

    static var logURL: URL {
        isOverridden ? url.deletingPathExtension().appendingPathExtension("log") : LogStore.defaultFileURL(app: "ParasiteLauncher")
    }

    @MainActor static let log = LogStore(fileURL: logURL)
}

nonisolated enum DataFolder {
    private static let key = "dataFolderPath"

    static var defaultURL: URL {
        if let test = TestRun.store() {
            return test.deletingPathExtension().appendingPathExtension("data")
        }
        return URL.applicationSupportDirectory.appending(path: "ParasiteLauncher", directoryHint: .isDirectory)
    }

    static var url: URL {
        if Store.isOverridden { return defaultURL }
        if let saved = UserDefaults.standard.string(forKey: key), !saved.isEmpty {
            return URL(fileURLWithPath: saved, isDirectory: true)
        }
        return defaultURL
    }

    static func setLocation(_ folder: URL) {
        if Store.isOverridden { return }
        UserDefaults.standard.set(folder.path, forKey: key)
    }

    static var isMissing: Bool {
        guard !Store.isOverridden, let saved = UserDefaults.standard.string(forKey: key), !saved.isEmpty else { return false }
        return !FileManager.default.fileExists(atPath: saved)
    }

    static func keeping(for source: URL) -> Set<String> {
        ["ParasiteLauncher.store", "ParasiteLauncher.store-shm", "ParasiteLauncher.store-wal"]
    }

    static var profiles: URL { url.appending(path: "Profiles", directoryHint: .isDirectory) }
    static var downloads: URL { url.appending(path: "Downloads", directoryHint: .isDirectory) }
    static var releases: URL { url.appending(path: "Releases", directoryHint: .isDirectory) }
    /// The second game's CHD discs, unpacked.
    static var discs: URL { url.appending(path: "Discs", directoryHint: .isDirectory) }
    static var keptSaves: URL { url.appending(path: "Kept Saves", directoryHint: .isDirectory) }
    /// Each game's HD background packs, shared by its profiles.
    static func hdPacks(_ game: Game) -> URL { url.appending(path: "HD Backgrounds/\(game.rawValue)", directoryHint: .isDirectory) }

    static func updateCache(_ game: Game) -> URL { url.appending(path: "latest-release-\(game.rawValue).json") }

    static func backups(for profileID: UUID) -> URL {
        url.appending(path: "Backups/\(profileID.uuidString)", directoryHint: .isDirectory)
    }

    static func size() -> Int64 {
        FolderMove.size(of: url, excluding: keeping(for: url))
    }
}
