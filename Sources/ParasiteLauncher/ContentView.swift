import AppKit
import AppShellUpdates
import AppTestKit
import LogKitUI
import ParasiteLauncherKit
import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: $model.sidebar) {
                Section("Games") {
                    ForEach(SidebarItem.games) { item in
                        Label {
                            Text(item.title)
                        } icon: {
                            if let box = item.game.flatMap({ model.gameArt[$0]?.box }) {
                                ArtImage(url: box, maxPixels: 64)
                                    .clipShape(.rect(cornerRadius: 3))  // grid: ok a 16 pt sidebar icon's own rounding
                            } else {
                                Image(systemName: item.symbol)
                            }
                        }
                        .tag(item)
                    }
                }
                Section {
                    ForEach(SidebarItem.others) { item in
                        Label(item.title, systemImage: item.symbol).tag(item)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210)
        } detail: {
            Group {
                switch model.sidebar ?? SidebarItem(model.currentGame) {
                case .parasiteEve: PlayPage(game: .parasiteEve)
                case .parasiteEve2: PlayPage(game: .parasiteEve2)
                case .profiles: ProfilesPage()
                case .mods: ModsPage()
                case .log: LogPage()
                }
            }
            .id(model.dataFolderMoves)
        }
        .noInitialFocus()
        .modifier(ProfileDialogs())
        .task {
            model.load()
            SeedData.addIfRequested(model: model)
            SelfTest.runIfRequested(model: model)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
    }
}

enum SidebarItem: String, CaseIterable, Identifiable {
    case parasiteEve = "pe1"
    case parasiteEve2 = "pe2"
    case profiles, mods, log

    var id: String { rawValue }

    init(_ game: Game) {
        self = game == .parasiteEve2 ? .parasiteEve2 : .parasiteEve
    }

    var game: Game? {
        switch self {
        case .parasiteEve: .parasiteEve
        case .parasiteEve2: .parasiteEve2
        case .profiles, .mods, .log: nil
        }
    }

    static var games: [SidebarItem] { allCases.filter { $0.game != nil } }
    static var others: [SidebarItem] { allCases.filter { $0.game == nil } }

    var title: String {
        switch self {
        case .parasiteEve: Game.parasiteEve.name
        case .parasiteEve2: Game.parasiteEve2.name
        case .profiles: String(localized: "Profiles")
        case .mods: String(localized: "Mods")
        case .log: String(localized: "Log")
        }
    }

    var symbol: String {
        switch self {
        case .parasiteEve, .parasiteEve2: "play.fill"
        case .profiles: "square.stack"
        case .mods: "puzzlepiece.extension"
        case .log: "doc.text.magnifyingglass"
        }
    }
}

struct PlayPage: View {
    @Environment(AppModel.self) private var model
    let game: Game
    @Query private var profiles: [Profile]

    var body: some View {
        Group {
            if let install = model.install, install.game == game {
                InstallPage(state: install)
            } else if model.choosingDiscs != game, profiles.contains(where: { $0.gameRaw == game.rawValue }), let profile = model.currentProfile(of: game) {
                ProfileSummary(profile: profile)
            } else {
                WelcomePage(game: game)
            }
        }
        .background {
            if let backdrop = model.gameArt[game]?.backdrop { ArtBackdrop(url: backdrop) }
        }
        .navigationTitle(game.name)
    }
}

struct ScrollsWhenTall: ViewModifier {
    func body(content: Content) -> some View {
        GeometryReader { proxy in
            ScrollView {
                content.frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

struct UpdateBanner: View {
    @Environment(AppModel.self) private var model
    let profile: Profile
    let latest: UpdateCheck.Latest

    var body: some View {
        HStack(spacing: Space.md) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.title2)
                .foregroundStyle(Palette.accentText)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("\(profile.game.name) \(latest.version) is available")
                    .font(.headline)
                Text("Saves, settings and mods stay.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Space.lg)
            Button("What's New") { model.showReleaseNotes = true }
                .buttonStyle(.borderless)
            Button("Update") { model.startInstall(profile.game, updating: profile) }
                .disabled(model.install != nil)
                .help("Update this profile to version \(latest.version)")
        }
        .padding(Space.lg)
        .frame(maxWidth: 560)
        .cardBackground(Radius.banner)
    }
}

struct GameReleaseNotesSheet: View {
    let game: Game
    let notes: [UpdateCheck.Notes]

    var body: some View {
        WhatsNewSheet(
            title: String(localized: "What's New in \(game.name)"),
            versions: notes.map(\.versionChanges),
            repo: game.upstream,
            accentText: Palette.accentText
        )
    }
}

struct ProfileSummary: View {
    @Environment(AppModel.self) private var model
    let profile: Profile
    @Query private var discs: [DiscSource]

    var body: some View {
        @Bindable var model = model
        let game = profile.game
        let missing = [1, 2].filter { !discs.filter { $0.gameRaw == profile.gameRaw }.map(\.number).contains($0) }
        VStack(spacing: Space.xxl) {
            VStack(spacing: Space.sm) {
                if let logo = model.gameArt[game]?.logo {
                    ArtImage(url: logo, maxPixels: 900)
                        .frame(maxWidth: 360, maxHeight: 120)
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                        .accessibilityLabel(game.name)
                    if profile.name != game.name {
                        Text(profile.name)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                    }
                } else {
                    Text(profile.name)
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                }
                Text("Version \(profile.gameVersion), native port by \(Credits.portAuthor)")
                    .foregroundStyle(.secondary)
            }
            if let latest = model.latestReleases[game], model.hasUpdate(for: profile), !model.isPlaying {
                UpdateBanner(profile: profile, latest: latest)
            }
            playControls
            VStack(spacing: Space.sm) {
                if !missing.isEmpty, !model.isPlaying(profile), model.playFailure?.error.needsDisc != true {
                    HStack(spacing: Space.sm) {
                        Text(missing.count == 2 ? String(localized: "No disc added yet.") : String(localized: "Disc \(missing[0]) isn't added yet. The story needs both."))
                            .foregroundStyle(.secondary)
                        Button("Choose Discs…") { model.chooseDiscs(for: game) }
                            .buttonStyle(.borderless)
                    }
                    .font(.callout)
                }
                Text(PlayStats.summary(lastPlayed: profile.lastPlayedAt, playTime: profile.playTime))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if let failure = model.lastGameFailure, failure.profile == profile.uuid, !model.isPlaying {
                    FailureBanner(failure: failure)
                }
                if let failure = model.playFailure, failure.profile == profile.uuid, !model.isPlaying {
                    Label(failure.error.message, systemImage: "exclamationmark.triangle.fill")
                        .symbolRenderingMode(.multicolor)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 460)
                    if failure.error.needsDisc {
                        Button("Choose Discs…") { model.chooseDiscs(for: game) }
                    } else if failure.error == .gameMissing {
                        Button("Install Again") { model.startInstall(game, updating: profile) }
                    }
                }
                if model.saveEditorHint == profile.uuid {
                    Label("In the Save Editor, choose Open directory…, press ⇧⌘G, then paste: the location of this profile's memory card is copied.", systemImage: "doc.on.clipboard")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 460)
                } else if let error = model.saveEditorError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .symbolRenderingMode(.multicolor)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 460)
                }
                HStack(spacing: Space.lg) {
                    Button("Saves…") { model.backupsFor = profile }
                    if model.hasSaveEditor(profile) {
                        Button("Save Editor") { Task { await model.openSaveEditor(profile) } }
                            .help("Edit this profile's saves with the port's Save Editor. Your saves are backed up first; quit the editor before playing.")
                            .disabled(model.isPlaying(profile))
                    }
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([profile.folder]) }
                    if let manual = model.gameArt[game]?.manual {
                        Button("Manual") { NSWorkspace.shared.open(manual) }
                            .help("Open the game's manual from your media folder")
                    }
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(Space.section)
        .modifier(ScrollsWhenTall())
        .confirmationDialog("Stop the game?", isPresented: $model.confirmStop) {
            Button("Stop", role: .destructive) { model.stopGame() }
            Button("Keep Playing", role: .cancel) {}
        } message: {
            Text("Progress since your last save is lost.")
        }
        .sheet(item: $model.logSheet) { item in
            GameLogSheet(log: item.log, profileName: item.profileName, parser: GameReport.parser)
        }
        .sheet(isPresented: $model.showReleaseNotes) {
            if let latest = model.latestReleases[game] {
                GameReleaseNotesSheet(game: game, notes: latest.notes(since: profile.gameVersion))
            }
        }
    }

    @ViewBuilder var playControls: some View {
        if let startedAt = model.playStartedAt, model.isPlaying(profile) {
            VStack(spacing: Space.sm) {
                HStack(spacing: Space.md) {
                    Button("Playing…", systemImage: "gamecontroller.fill") {}
                        .buttonStyle(.borderedProminent)
                        .controlSize(.extraLarge)
                        .disabled(true)
                    Button("Stop") { model.confirmStop = true }
                        .controlSize(.extraLarge)
                        .help("Stop the game (⌘.)")
                }
                TimelineView(.periodic(from: startedAt, by: 1)) { context in
                    Text(PlayStats.clock(context.date.timeIntervalSince(startedAt)))
                        .font(.title3.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(Text("Playing for \(PlayStats.playTime(context.date.timeIntervalSince(startedAt)))"))
                }
            }
        } else {
            Button("Play", systemImage: "play.fill") { Task { await model.play() } }
                .buttonStyle(.borderedProminent)
                .controlSize(.extraLarge)
                .keyboardShortcut(.defaultAction)
                .disabled(model.isPlaying || model.isCheckingDiscs || model.install != nil)
                .help(model.isPlaying ? String(localized: "Another game is running") : String(localized: "Start \(profile.game.name) (⌘R)"))
        }
    }
}

struct FailureBanner: View {
    @Environment(AppModel.self) private var model
    let failure: GameFailure

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Label {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("The game stopped unexpectedly")
                        .font(.headline)
                    Text("It quit with code \(failure.status).")
                        .foregroundStyle(.secondary)
                    if let error = model.reportError {
                        Text(error).foregroundStyle(.orange)
                    }
                }
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
            HStack(spacing: Space.md) {
                Button("Show Log") { model.showGameLog() }
                    .help("Read what the game wrote before it stopped")
                Button("Report a Problem") { Task { await model.reportProblem() } }
                    .help("Save the log and settings to a zip on your Desktop, without game files")
            }
            .padding(.leading, Space.xxl)
        }
        .padding(Space.lg)
        .frame(width: 480, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(.separator, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}

enum PlayStats {
    static func summary(lastPlayed: Date?, playTime: Double) -> String {
        guard let lastPlayed else { return String(localized: "Never played") }
        let when = lastPlayed.formatted(.relative(presentation: .named).locale(.app))
        return String(localized: "Last played \(when) · \(Self.playTime(playTime)) in total")
    }

    static func lastPlayed(_ date: Date?) -> String {
        date.map { $0.formatted(.relative(presentation: .named).locale(.app)) } ?? String(localized: "Never")
    }

    static func playTime(_ seconds: Double) -> String {
        seconds < 60 ? String(localized: "less than a minute")
            : Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(.app))
    }

    static func clock(_ seconds: Double) -> String {
        Duration.seconds(max(0, seconds)).formatted(.time(pattern: .hourMinuteSecond))
    }
}

struct LogPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        LogViewer(model: model.logViewer, options: LogViewerOptions(
            emptyTitle: String(localized: "No Activity Yet"),
            emptyMessage: String(localized: "What Parasite Launcher does is written here: installs, updates, and each time the game starts or stops.")
        ))
        .navigationTitle("Log")
    }
}
