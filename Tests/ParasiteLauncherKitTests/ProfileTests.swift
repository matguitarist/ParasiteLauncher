import ArchiveKit
import Foundation
@testable import ParasiteLauncherKit
import ProcessKit
import Testing

struct ProfileTests {
    let folder: TestFolder
    init() throws { folder = try TestFolder() }

    var profile: URL { folder.url.appending(path: "profile", directoryHint: .isDirectory) }
    var data: URL { ProfileBuilder.data(in: profile) }

    // MARK: Releases

    @Test func picksTheGameNotItsTools() {
        let names = ["Parasite-Eve-Save-Editor-0.17.3-macos-arm64.zip", "Parasite-Eve-Translator-0.17.3-macos-arm64.zip",
                     "Parasite-Eve-0.17.3-windows-x86_64.zip", "Parasite-Eve-0.17.3-macos-arm64.zip", "SHA256SUMS"]
        #expect(GameRelease.macAsset(of: .parasiteEve, in: names) == "Parasite-Eve-0.17.3-macos-arm64.zip")
        #expect(GameRelease.macAsset(of: .parasiteEve2, in: names) == nil)
        let second = ["Parasite-Eve-II-0.4.0-macos-arm64.zip", "Parasite-Eve-II-Save-Editor-0.4.0-macos-arm64.zip"]
        #expect(GameRelease.macAsset(of: .parasiteEve2, in: second) == second[0])
        #expect(GameRelease.macAsset(of: .parasiteEve, in: second) == nil)
    }

    /// A zip laid out like the port's: one folder with the app, its tools and `lang`.
    func releaseZip(_ game: Game, executable: String? = nil) async throws -> URL {
        let top = "\(game.assetPrefix)-1.0-macos-arm64"
        let program = try folder.write("#!/bin/sh\nexit 0\n", to: "\(top)/\(game.appBundleName)/Contents/MacOS/\(executable ?? game.executableName)")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        try folder.write("x", to: "\(top)/lang/readme.txt")
        let zip = folder.url.appending(path: "release.zip")
        let result = try await Shell.run("/usr/bin/ditto", ["-c", "-k", "--keepParent", folder.url.appending(path: top).path, zip.path])
        try #require(result.succeeded)
        return zip
    }

    @Test func unpacksTheWholeRelease() async throws {
        let releases = folder.url.appending(path: "Releases")
        for game in Game.allCases {
            let zip = try await releaseZip(game)
            #expect(!ProfileBuilder.isInstalled(game, version: "1.0", in: releases))
            let app = try await ProfileBuilder.unpackRelease(game, zip: zip, version: "1.0", into: releases, checkSignature: false)
            #expect(app == releases.appending(path: "\(game.rawValue)/1.0/\(game.appBundleName)", directoryHint: .isDirectory))
            #expect(ProfileBuilder.isInstalled(game, version: "1.0", in: releases))
            #expect(FileManager.default.fileExists(atPath: app.deletingLastPathComponent().appending(path: "lang/readme.txt").path))
        }
    }

    @Test func refusesAnotherAppOrABadSignature() async throws {
        let releases = folder.url.appending(path: "Releases")
        let wrong = try await releaseZip(.parasiteEve, executable: "Other")
        await #expect(throws: ProfileBuilder.Failure.missingApp("Parasite Eve.app")) {
            try await ProfileBuilder.unpackRelease(.parasiteEve, zip: wrong, version: "1.0", into: releases, checkSignature: false)
        }
        let unsigned = try await releaseZip(.parasiteEve2)
        await #expect(throws: ProfileBuilder.Failure.badSignature) {
            try await ProfileBuilder.unpackRelease(.parasiteEve2, zip: unsigned, version: "1.0", into: releases)
        }
        #expect(!ProfileBuilder.isInstalled(.parasiteEve2, version: "1.0", in: releases))
        // Nothing half unpacked stays behind.
        let left = (try? FileManager.default.contentsOfDirectory(atPath: releases.appending(path: "pe2").path)) ?? []
        #expect(left.isEmpty)
    }

    // MARK: Settings

    @Test func firstGameStartsWithoutItsWizardOrUploads() throws {
        try ProfileBuilder.prepare(.parasiteEve, profile: profile)
        let file = data.appending(path: "parasite-eve.toml")
        #expect(try String(contentsOf: file, encoding: .utf8) == "[screenshots]\nauto_upload = false\n")
        // A second start must not touch what the player changed since.
        try Data("[audio]\nvolume = 3\n".utf8).write(to: file)
        try ProfileBuilder.prepare(.parasiteEve, profile: profile)
        #expect(GameSettings.load(.parasiteEve, profile: profile).volume == 3)
    }

    @Test func settingsRoundTrip() throws {
        for game in Game.allCases {
            #expect(GameSettings.load(game, profile: profile) == GameSettings.defaults(game))
            var settings = GameSettings.defaults(game)
            settings.detail = 6
            settings.widescreen = true
            settings.geometryCorrection.toggle()
            settings.antialiasing = true
            settings.modelFiltering = true
            settings.dynamicLighting = true
            settings.volume = 0
            settings.hdBackgrounds = false
            if game == .parasiteEve {
                settings.fullscreen = true
                settings.smoothMotion = true
                settings.vsync = .off
                settings.fastForward = 4
                settings.fastForwardToggles = true
            } else {
                settings.screenRelativeMovement = true
            }
            try settings.save(game, profile: profile)
            #expect(GameSettings.load(game, profile: profile) == settings)
        }
    }

    @Test func savingChangesOnlyWhatChanged() throws {
        let toml = "# mine\n[graphics]\ninternal_resolution = 2\nvsync = 1\n\n[keyboard]\nup = 82\n"
        try folder.write(toml, to: "profile/data/parasite-eve.toml")
        var first = GameSettings.load(.parasiteEve, profile: profile)
        #expect(first.detail == 2 && first.vsync == .on)
        first.detail = 4
        try first.save(.parasiteEve, profile: profile)
        #expect(try String(contentsOf: data.appending(path: "parasite-eve.toml"), encoding: .utf8)
            == toml.replacing("internal_resolution = 2", with: "internal_resolution = 4"))

        // The second game splits at "=" and takes the rest, spaces included, so none may be written.
        let ini = "disc1=/a b/c=d.cue\nscale=2\nkey0=82\n"
        try folder.write(ini, to: "profile/data/settings.ini")
        var second = GameSettings.load(.parasiteEve2, profile: profile)
        second.widescreen = true
        second.detail = 8
        try second.save(.parasiteEve2, profile: profile)
        #expect(try String(contentsOf: data.appending(path: "settings.ini"), encoding: .utf8)
            == "disc1=/a b/c=d.cue\nscale=8\nkey0=82\nwidescreen=1\n")
    }

    @Test func valuesOutOfRangeKeepTheDefault() throws {
        try folder.write("scale=99\nvolume=-4\naa=yes\n", to: "profile/data/settings.ini")
        #expect(GameSettings.load(.parasiteEve2, profile: profile) == GameSettings.defaults(.parasiteEve2))
    }

    @Test func builtInMods() throws {
        try folder.write("Visual/Costume=3\n", to: "profile/data/pe_mods.ini")
        #expect(!BuiltInMods.isOn(profile: profile))
        try BuiltInMods.set(true, profile: profile)
        #expect(BuiltInMods.isOn(profile: profile))
        try BuiltInMods.set(false, profile: profile)
        #expect(try String(contentsOf: data.appending(path: "pe_mods.ini"), encoding: .utf8) == "Visual/Costume=3\nManage mods/All mods=0\n")
    }

    @Test func languagePacks() throws {
        let pack = try folder.write("one", to: "Français.pelang")
        try LanguagePacks.add(pack, profile: profile)
        try Data("two".utf8).write(to: pack)
        try LanguagePacks.add(pack, profile: profile)
        let list = LanguagePacks.list(profile: profile)
        #expect(list.map(\.lastPathComponent) == ["Français.pelang"])
        #expect(try String(contentsOf: list[0], encoding: .utf8) == "two")
        let other = try folder.write("x", to: "pack.zip")
        #expect(throws: LanguagePacks.Failure.notAPack("pack.zip")) { try LanguagePacks.add(other, profile: profile) }
    }

    // MARK: Saves

    @Test func backupHoldsSavesOnlyAndRestores() async throws {
        for game in Game.allCases {
            let backup = SaveBackup(game.saves), root = folder.url.appending(path: game.rawValue, directoryHint: .isDirectory)
            let card = try folder.write("card", to: "\(game.rawValue)/data/memory-cards/bu00/SAVE")
            let hd = try folder.write("big", to: "\(game.rawValue)/data/mods/upscale/pack.bin")
            #expect(ProfileFiles(game.saves).hasSaves(game: root))
            let zip = try await backup.backup(saves: game.saves.saves(game: root), into: folder.url.appending(path: "backups"), profileName: game.name)
            try Data("changed".utf8).write(to: card)
            try await backup.restore(zip, into: game.saves.saves(game: root))
            #expect(try String(contentsOf: card, encoding: .utf8) == "card")
            #expect(FileManager.default.fileExists(atPath: hd.path))
        }
        #expect(Game.parasiteEve.saves.isSave("quicksave_0.pec"))
        #expect(!Game.parasiteEve.saves.isSave("parasite-eve.toml"))
    }

    // MARK: Starting

    func installedApp(_ game: Game) throws -> URL {
        let program = try folder.write("", to: "app/\(game.appBundleName)/Contents/MacOS/\(game.executableName)")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        return folder.url.appending(path: "app/\(game.appBundleName)")
    }

    @Test func startsEachGameInItsProfile() throws {
        let one = try folder.write("", to: "one.cue"), two = try folder.write("", to: "two.cue")
        let first = try GameLaunch.prepare(.parasiteEve, appBundle: try installedApp(.parasiteEve), profile: profile, discs: [1: one, 2: two])
        #expect(first.executable.lastPathComponent == "Parasite Eve")
        #expect(first.arguments == ["--disc", one.path, "--disc2", two.path])
        #expect(first.environment == ["PE_CONFIG_HOME": data.path, "RECOMPLAUNCHER_DATA": data.path])

        let app = try installedApp(.parasiteEve2)
        let second = try GameLaunch.prepare(.parasiteEve2, appBundle: app, profile: profile, discs: [1: one])
        #expect(second.arguments == ["--disc", one.path])
        #expect(second.environment == ["PE2_CONFIG_DIR": data.path, "PE2_MEMORY_CARD_DIR": data.path + "/memory-cards", "PE2_DISC2": ""])
        #expect(FileManager.default.fileExists(atPath: data.path))
    }

    @Test func saysWhatIsMissingToStart() throws {
        func problem(_ game: Game, _ app: URL, _ discs: [Int: URL]) -> GameLaunch.Problem? {
            do throws(GameLaunch.Problem) { _ = try GameLaunch.prepare(game, appBundle: app, profile: profile, discs: discs); return nil } catch { return error }
        }
        let disc = try folder.write("", to: "two.cue"), gone = folder.url.appending(path: "gone.cue")
        let first = try installedApp(.parasiteEve), second = try installedApp(.parasiteEve2)
        #expect(problem(.parasiteEve, folder.url.appending(path: "none.app"), [1: disc]) == .missingExecutable)
        #expect(problem(.parasiteEve, first, [:]) == .noDisc)
        #expect(problem(.parasiteEve, first, [2: disc]) == nil)
        #expect(problem(.parasiteEve2, second, [2: disc]) == .noDisc)
        #expect(problem(.parasiteEve, first, [1: disc, 2: gone]) == .discMissing(2, "gone.cue"))
    }

    @Test func reportHasLogsAndNeverGameFiles() throws {
        try folder.write("x", to: "profile/data/parasite-eve.toml")
        try folder.write("x", to: "profile/data/logs/crash.txt")
        try folder.write("x", to: "profile/data/logs/state.bin")
        #expect(Set(GameReport.files(.parasiteEve, profile: profile, sessionLog: nil).map(\.lastPathComponent)) == ["parasite-eve.toml", "crash.txt"])
        try folder.write("x", to: "profile/data/parasite-eve-ii-crash-20261217-101010.log")
        #expect(GameReport.files(.parasiteEve2, profile: profile, sessionLog: nil).map(\.lastPathComponent) == ["parasite-eve-ii-crash-20261217-101010.log"])
    }
}
