import AppKit
import AppTestKit
import ParasiteLauncherKit
import SwiftData
import SwiftUI

enum Snapshot {
    static func runIfRequested(model: AppModel, openSettings: OpenSettingsAction) {
        guard let run = SnapshotRun.requested(layoutData: { GridProbes.shared.layoutData(window: $0) }) else { return }
        Task {
            await run.start()
            await run.shootPages(SidebarItem.allCases.map(\.rawValue)) { model.sidebar = SidebarItem(rawValue: $0)! }

            let failed = DiscState.failed(DiscCheck.Problem.binMissing("Parasite Eve II (USA) (Disc 2).bin").message, file: "Parasite Eve II (USA) (Disc 2).cue")
            let unpacking = DiscState.unpacking("Parasite Eve II (USA) (Disc 2).chd", 0.42)
            for (name, game, state) in [("discs", Game.parasiteEve, DiscState.idle), ("discs-missing", .parasiteEve2, .idle), ("discs-failed", .parasiteEve2, failed),
                                        ("discs-unpacking", .parasiteEve2, unpacking)] {
                await run.shoot(name, settle: .seconds(0.8)) {
                    model.sidebar = SidebarItem(game)
                    model.choosingDiscs = game
                    model.discStates[game] = state
                }
            }
            model.discStates = [:]
            model.choosingDiscs = nil

            for (name, phase) in [("install", InstallState.Phase.downloading(done: 9_400_000, total: 15_688_176)),
                                  ("install-failed", .failed(GameRelease.Failure.offline.message))] {
                await run.shoot(name, settle: .seconds(0.8)) {
                    model.sidebar = .parasiteEve2
                    model.install = InstallState(game: .parasiteEve2, version: "0.4.0", phase: phase)
                }
            }
            model.install = nil

            if let second = (try? model.context.fetch(FetchDescriptor<Profile>()))?.first(where: { $0.game == .parasiteEve2 }) {
                await run.shoot("save-editor-hint", in: "states", settle: .seconds(0.8)) {
                    model.sidebar = .parasiteEve2
                    model.select(second)
                    model.saveEditorHint = second.uuid
                }
                model.saveEditorHint = nil
                await run.shoot("saves-import", in: "sheets", settle: .seconds(0.8)) {
                    model.backupMessage = String(localized: "Saves imported: \(2).") + " " + String(localized: "Already on the card: \(1).")
                    model.backupsFor = second
                }
                model.backupsFor = nil
                model.backupMessage = nil
            }

            if run.wants("settings") {
                model.sidebar = .parasiteEve
                // An old version no seeded profile plays, for Updates › Older Versions.
                let old = DataFolder.releases.appending(path: "pe1/0.16.2/Parasite Eve.app/Contents")
                try? FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
                try? Data(count: 26_000_000).write(to: old.appending(path: "payload"))
                let main = WindowShot.mainWindow()
                await run.shootSettings(
                    tabs: SettingsTab.allCases.map(\.rawValue),
                    open: { openSettings() },
                    select: { model.settingsTab = SettingsTab(rawValue: $0)! }
                )
                // The second game's buttons can't be changed: its own page.
                if let second = (try? model.context.fetch(FetchDescriptor<Profile>()))?.first(where: { $0.game == .parasiteEve2 }) {
                    await run.shoot("settings-controls-pe2", in: "settings", window: { WindowShot.otherWindow(excluding: [main]) }) {
                        model.select(second)
                        model.settingsTab = .controls
                    }
                }
            }
            run.finish()
        }
    }
}
