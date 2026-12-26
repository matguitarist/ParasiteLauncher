import AppKit
import AppTestKit
import ParasiteLauncherKit
import SwiftData

extension SelfTest {
    static func runIfRequested(model: AppModel) {
        run {
            let fm = FileManager.default
            let before = (try? model.context.fetchCount(FetchDescriptor<Profile>())) ?? -1
            check("the database opens empty", before == 0, "\(before) profiles")
            check("the database file is in /tmp", Store.isOverridden && Store.url.path.hasPrefix("/tmp/"))
            model.log.post(.info, "selftest marker", source: "SelfTest")
            check("log file created", fm.fileExists(atPath: Store.logURL.path))

            for game in Game.allCases {
                let profile = Profile(name: "Test \(game.rawValue)", game: game, gameVersion: "1.0")
                model.context.insert(profile)
                try? ProfileBuilder.prepare(game, profile: profile.folder)

                var settings = GameSettings.defaults(game)
                settings.detail = 4
                settings.widescreen = true
                settings.volume = 55
                try? settings.save(game, profile: profile.folder)
                check("\(game.rawValue) settings round-trip", GameSettings.load(game, profile: profile.folder) == settings)
                if game == .parasiteEve {
                    settings.assign(.top, to: .cross)
                    settings.assign(.l3, to: .speed)
                    try? settings.save(game, profile: profile.folder)
                    let pads = GameSettings.load(game, profile: profile.folder)
                    check("controller buttons saved, the old one traded", pads.pad(.cross) == 3 && pads.pad(.triangle) == 0 && pads.pad(.speed) == 7)
                }

                let card = ProfileBuilder.data(in: profile.folder).appending(path: "memory-cards/bu00/SAVE")
                let save = Data("save".utf8)
                try? fm.createDirectory(at: card.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? save.write(to: card)
                await model.backupSaves(for: profile)
                let zip = SaveBackup(game.saves).list(in: DataFolder.backups(for: profile.uuid)).first
                check("\(game.rawValue) save backup created", zip != nil, model.backupError ?? "")
                try? Data("other".utf8).write(to: card)
                if let zip { try? await SaveBackup(game.saves).restore(zip.url, into: profile.savesFolder) }
                check("\(game.rawValue) save backup restored", (try? Data(contentsOf: card)) == save)

                try? HDPacks.link(profile: profile.folder, to: DataFolder.hdPacks(game))
                check("\(game.rawValue) HD backgrounds shared from the data folder",
                      (try? fm.destinationOfSymbolicLink(atPath: HDPacks.folder(in: profile.folder).path)) != nil
                      && fm.fileExists(atPath: DataFolder.hdPacks(game).path))

                model.sidebar = SidebarItem(game)
                await model.play()
                check("\(game.rawValue) doesn't start without its files", model.running == nil && model.playFailure?.error == .gameMissing)

                if game == .parasiteEve2 {
                    // A DuckStation card with one save of the game in its first slot.
                    var card = [UInt8](repeating: 0, count: 0x20000)
                    card[0] = 0x4D; card[1] = 0x43; card[0x80] = 0x51; card[0x88] = 0xFF; card[0x89] = 0xFF
                    card.replaceSubrange(0x8A..<0x9E, with: Array("BASLUS-01042Aabcdefg".utf8))
                    card[0x2000] = 0x53; card[0x2001] = 0x43
                    let mcd = DataFolder.url.appending(path: "Parasite Eve II.mcd")
                    try? Data(card).write(to: mcd)
                    await model.importSaves(from: mcd, into: profile)
                    check("pe2 save imported from an emulator card",
                          fm.fileExists(atPath: SaveEditorLaunch.cards(game, profile: profile.folder).appending(path: "BASLUS-01042Aabcdefg").path),
                          model.backupMessage ?? model.backupError ?? "")
                }

                let copy = await model.duplicate(profile)
                check("\(game.rawValue) profile duplicated for the same game", copy?.game == game)
                model.delete(profile, keepSaves: true)
                check("\(game.rawValue) profile deleted, saves kept", !fm.fileExists(atPath: profile.folder.path)
                    && ((try? fm.contentsOfDirectory(atPath: DataFolder.keptSaves.path)) ?? []).contains { $0.hasPrefix("Test \(game.rawValue)") })
            }

            let text = DataFolder.url.appending(path: "notes.bin")
            try? Data(repeating: 0, count: 4096).write(to: text)
            await model.addDiscs([text], for: .parasiteEve)
            let refused = if case .failed = model.discState(.parasiteEve) { true } else { false }
            check("a file that isn't a disc is refused", refused && model.discs.isEmpty)

            await checkRealDiscs(model)
            await checkSidebar(model: model)
        }
    }

    /// PE_DISCS="/path/one.cue:/path/two.cue" also checks the player's own images, read in place.
    private static func checkRealDiscs(_ model: AppModel) async {
        guard let list = ProcessInfo.processInfo.environment["PE_DISCS"], !list.isEmpty else {
            skip("real disc images: set PE_DISCS to check them")
            return
        }
        let urls = list.split(separator: ":").map { URL(fileURLWithPath: String($0)) }
        for url in urls {
            do {
                let disc = try DiscCheck.check(url)
                // Through the app too: a CHD of the second game is unpacked into the test store.
                await model.addDiscs([url], for: disc.game)
                let played = model.discFiles(of: disc.game)[disc.number]
                let same = played.flatMap { try? DiscCheck.check($0) }.map { $0.game == disc.game && $0.number == disc.number } ?? false
                check("\(url.lastPathComponent)", same && model.discState(disc.game) == .idle,
                      "\(disc.game.name), disc \(disc.number), \(disc.region.rawValue), plays \(played?.lastPathComponent ?? "nothing")")
            } catch {
                check("\(url.lastPathComponent)", false, "\(error)")
            }
        }
    }
}
