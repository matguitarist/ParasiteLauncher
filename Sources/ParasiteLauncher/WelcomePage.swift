import ParasiteLauncherKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct WelcomePage: View {
    @Environment(AppModel.self) private var model
    let game: Game
    @Query(sort: \DiscSource.number) private var allDiscs: [DiscSource]

    private var discs: [DiscSource] { allDiscs.filter { $0.gameRaw == game.rawValue } }
    private var canInstall: Bool { game.canPlay(discs: Set(discs.map(\.number))) }
    private var hasProfile: Bool { model.currentProfile(of: game) != nil }

    var body: some View {
        @Bindable var model = model
        LauncherWelcome(title: String(localized: "Play \(game.name) on This Mac"),
                        subtitle: subtitle,
                        subtitleWidth: 480,
                        announcement: title,
                        back: hasProfile && !canInstall ? { model.choosingDiscs = nil } : nil) {
            RomDropZone(verdict: verdict, isChecking: isChecking, title: title, detail: detail, detailHelp: discs.map(\.name).joined(separator: "\n"),
                        accessibilityLabel: String(localized: "Choose your disc images"),
                        accent: Palette.accent, cornerRadius: Radius.card, padding: Space.xxl,
                        choose: { model.showChooser = true }, drop: { url in Task { await model.addDiscs([url], for: game) } },
                        decorate: { AnyView($0.gridProbe("drop-content", area: "drop-zone")) })
                .gridArea("drop-zone", inset: Space.xxl)
        } footer: {
            footer
        }
        .fileImporter(isPresented: $model.showChooser, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { Task { await model.addDiscs(urls, for: game) } }
        }
    }

    @ViewBuilder private var footer: some View {
        VStack(spacing: Space.md) {
            HStack(spacing: Space.md) {
                if discs.count < 2 || isFailed {
                    chooseButton
                }
                if canInstall {
                    if hasProfile {
                        let done = Button("Done") { model.choosingDiscs = nil }.disabled(isChecking)
                        if isFailed { done } else { done.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction) }
                    } else if !isFailed {
                        Button("Install \(game.name)") { model.startInstall(game) }
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                            .disabled(model.install != nil || model.isPlaying || isChecking)
                    }
                }
            }
            .controlSize(.large)
            Text(hint)
                .font(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 460)
        }
    }

    @ViewBuilder private var chooseButton: some View {
        let button = Button("Choose Discs…") { model.showChooser = true }.disabled(isChecking)
        if canInstall, !isFailed { button } else { button.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction) }
    }

    private var subtitle: String {
        switch game {
        case .parasiteEve: String(localized: "A native port by \(Credits.portAuthor), still in beta, that plays from your own disc images.")
        case .parasiteEve2: String(localized: "A native port by \(Credits.portAuthor), still in early development, that plays from your own disc images.")
        }
    }

    /// What's still useful to know, given the discs so far.
    private var hint: String {
        let numbers = Set(discs.map(\.number))
        if !canInstall, numbers.contains(2) { return String(localized: "This port starts from Disc 1.") }
        if discs.contains(where: \.needsUnpacking), numbers.count == 2 {
            return String(localized: "Your CHD images stay where they are. This game can't read CHD, so the launcher keeps an unpacked copy.")
        }
        if numbers.count == 1 { return String(localized: "You can start now and add the other disc later. The story needs both.") }
        if numbers.count == 2 { return String(localized: "The images stay where they are: the game reads them while you play.") }
        return switch game {
        case .parasiteEve: String(localized: "Both discs, North American or Japanese: CUE with its BIN, or CHD.")
        case .parasiteEve2: String(localized: "Both North American discs: CUE with its BIN, or CHD.")
        }
    }

    private var isFailed: Bool {
        if case .failed = model.discState(game) { true } else { false }
    }

    private var isChecking: Bool { model.discState(game).isBusy }

    private var verdict: RomVerdict? {
        switch model.discState(game) {
        case .failed: .wrongGame
        case .checking, .unpacking: nil
        case .idle: discs.isEmpty ? nil : .match
        }
    }

    private var title: String {
        switch model.discState(game) {
        case .checking: return String(localized: "Checking your disc…")
        case .unpacking: return String(localized: "Unpacking your disc…")
        case .failed(let message, _): return message
        case .idle:
            if discs.isEmpty { return String(localized: "Drop your disc images here, or choose them.") }
            return discs.count == 2 ? String(localized: "Both discs are ready") : String(localized: "Disc \(discs[0].number) is ready")
        }
    }

    private var detail: String? {
        switch model.discState(game) {
        case .checking(let name), .failed(_, let name): name
        case .unpacking(let name, let done): "\(name) · \(done.formatted(.percent.precision(.fractionLength(0)).locale(.app)))"
        // One line only: the names of both are in its help and in Settings.
        case .idle: discs.count == 2 ? discs.lazy.compactMap(\.region).first?.name : discs.first?.name
        }
    }
}
