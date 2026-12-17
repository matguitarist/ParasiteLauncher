import AppKit
import ParasiteLauncherKit
import SwiftData

/// What the drop zone of a game shows. Discs already added are in the database, not here.
enum DiscState: Equatable {
    case idle
    case checking(String)
    /// A CHD being unpacked, from 0 to 1.
    case unpacking(String, Double)
    case failed(String, file: String)

    var isBusy: Bool {
        switch self {
        case .checking, .unpacking: true
        case .idle, .failed: false
        }
    }
}

extension AppModel {
    var discs: [DiscSource] {
        (try? context.fetch(FetchDescriptor<DiscSource>(sortBy: [SortDescriptor(\.number)]))) ?? []
    }

    func discs(of game: Game) -> [DiscSource] { discs.filter { $0.game == game } }

    /// A game's discs by number, as GameLaunch wants them.
    func discFiles(of game: Game) -> [Int: URL] {
        Dictionary(discs(of: game).map { ($0.number, $0.playURL) }, uniquingKeysWith: { first, _ in first })
    }

    func discState(_ game: Game) -> DiscState { discStates[game] ?? .idle }

    /// Opens the game's page on its drop zone, with the file chooser.
    func chooseDiscs(for game: Game) {
        sidebar = SidebarItem(game)
        choosingDiscs = game
        showChooser = true
    }

    /// Checks each file and keeps the discs it finds. A disc of the other game goes to that game.
    func addDiscs(_ urls: [URL], for page: Game) async {
        guard !isCheckingDiscs else { return }
        for url in urls {
            discStates[page] = .checking(url.lastPathComponent)
            let result = await Task.detached(priority: .userInitiated) { () -> Result<DiscCheck.Disc, DiscCheck.Problem> in
                do throws(DiscCheck.Problem) { return .success(try DiscCheck.check(url)) } catch { return .failure(error) }
            }.value
            switch result {
            case .success(let disc):
                if let refusal = refusal(disc) {
                    log.post(.warning, "Disc refused: \(url.path): \(refusal)", source: "Discs")
                    discStates[page] = .failed(refusal, file: url.lastPathComponent)
                    return
                }
                if disc.format == .chd, !disc.game.readsCHD {
                    guard await unpack(url, disc.game, disc.number, page: page) else { return }
                }
                keep(disc)
            case .failure(let problem):
                log.post(.warning, "Disc refused: \(url.path): \(problem)", source: "Discs")
                discStates[page] = .failed(problem.message, file: url.lastPathComponent)
                return
            }
        }
        discStates[page] = .idle
    }

    /// Why a disc can't go with the one already there.
    private func refusal(_ disc: DiscCheck.Disc) -> String? {
        guard let other = discs(of: disc.game).first(where: { $0.number != disc.number && $0.path != disc.url.path }),
              let region = other.region, region != disc.region else { return nil }
        return String(localized: "Disc \(other.number) is from another region. Both discs must be from the same release; remove it in Settings first.")
    }

    /// Saves a checked disc in its slot.
    private func keep(_ disc: DiscCheck.Disc) {
        for old in discs(of: disc.game) where old.number == disc.number || old.path == disc.url.path { context.delete(old) }
        let source = DiscSource(disc)
        context.insert(source)
        try? context.save()
        if !source.needsUnpacking { UnpackedDisc.remove(disc.game, disc.number, in: DataFolder.discs) }
        log.post(.info, "\(disc.game.name) Disc \(disc.number) added (\(disc.format.rawValue), \(disc.region.rawValue)): \(disc.url.path)", source: "Discs")
        if sidebar?.game != nil, currentGame != disc.game {
            sidebar = SidebarItem(disc.game)
            choosingDiscs = disc.game
        }
    }

    /// Unpacks a CHD for the game that can't read one, with its progress in `page`'s drop zone. False when it failed.
    private func unpack(_ chd: URL, _ game: Game, _ number: Int, page: Game) async -> Bool {
        let name = chd.lastPathComponent
        discStates[page] = .unpacking(name, 0)
        let root = DataFolder.discs
        let (steps, continuation) = AsyncStream.makeStream(of: Int.self, bufferingPolicy: .bufferingNewest(1))
        let work = Task.detached(priority: .userInitiated) { () -> DiscCheck.Problem? in
            defer { continuation.finish() }
            var last = 0
            do throws(DiscCheck.Problem) {
                try UnpackedDisc.unpack(chd, game, number, in: root) { done in
                    let percent = Int(done * 100)
                    if percent != last { last = percent; continuation.yield(percent) }
                }
                return nil
            } catch { return error }
        }
        for await percent in steps { discStates[page] = .unpacking(name, Double(percent) / 100) }
        if let problem = await work.value {
            log.post(.error, "Unpacking \(chd.path) failed: \(problem)", source: "Discs")
            discStates[page] = .failed(problem.message, file: name)
            return false
        }
        log.post(.info, "Unpacked \(chd.path) for \(game.name) Disc \(number)", source: "Discs")
        return true
    }

    /// Before playing: unpacks again a copy that's gone. False when it couldn't, with the reason on the game's drop zone.
    func restoreUnpackedDiscs(of game: Game) async -> Bool {
        for disc in discs(of: game) where disc.needsUnpacking && disc.playURL == disc.url && !disc.isMissing {
            choosingDiscs = game
            guard await unpack(disc.url, game, disc.number, page: game) else { return false }
            discStates[game] = .idle
            choosingDiscs = nil
        }
        return true
    }

    func removeDisc(_ disc: DiscSource) {
        log.post(.info, "\(disc.game.name) Disc \(disc.number) removed from the launcher", source: "Discs")
        UnpackedDisc.remove(disc.game, disc.number, in: DataFolder.discs)
        context.delete(disc)
        try? context.save()
    }

    var isCheckingDiscs: Bool { discStates.values.contains(where: \.isBusy) }
}

extension Region {
    var name: String {
        switch self {
        case .northAmerica: String(localized: "North America")
        case .japan: String(localized: "Japan")
        }
    }
}

extension DiscCheck.Problem {
    @MainActor var message: String {
        switch self {
        case .unreadable: String(localized: "Unable to read this file. It may be damaged.")
        case .archive: String(localized: "Unpack this archive first, then choose the disc image inside it.")
        case .badCue: String(localized: "This CUE file doesn't describe a PlayStation disc.")
        case .binMissing(let name): String(localized: "This CUE file needs “\(name)” beside it.")
        case .notRaw: String(localized: "This port can't read ISO images. Use a CUE file with its BIN.")
        case .notPlayStation: String(localized: "This isn't a PlayStation disc image.")
        case .otherGame: String(localized: "This is a PlayStation disc, but not Parasite Eve or Parasite Eve II.")
        case .unsupportedRegion(let game): String(localized: "\(game.name) needs the North American release.")
        case .chdNotRaw: String(localized: "This CHD can't be used. Make it again from the CUE file and its BIN.")
        case .noSpace(let needed): String(localized: "Not enough space to unpack this disc: it needs \(needed.formatted(.byteCount(style: .file).locale(.app))).")
        case .cannotWrite: String(localized: "Unable to save the unpacked disc in the data folder.")
        }
    }
}
