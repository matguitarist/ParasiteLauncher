import AppKit
import ParasiteLauncherKit

extension AppModel {
    func hasSaveEditor(_ profile: Profile) -> Bool {
        SaveEditorLaunch.isAvailable(profile.game, gameApp: profile.appBundle)
    }

    /// Opens the port's Save Editor on the profile's memory cards, after a backup of its saves.
    func openSaveEditor(_ profile: Profile) async {
        guard !isPlaying(profile) else { return }
        saveEditorError = nil
        saveEditorHint = nil
        let launch: SaveEditorLaunch
        do {
            launch = try SaveEditorLaunch.prepare(profile.game, gameApp: profile.appBundle, profile: profile.folder)
        } catch {
            saveEditorError = error == .missingExecutable
                ? String(localized: "This version of the game has no Save Editor. Install it again or update it.")
                : String(localized: "The profile's folder can't be written.")
            return
        }
        await backUpQuietly(profile, label: "before the Save Editor")
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = launch.arguments
        configuration.environment = launch.environment
        // One editor for each profile: another one may already be open on other cards.
        configuration.createsNewApplicationInstance = true
        do {
            try await NSWorkspace.shared.openApplication(at: launch.app, configuration: configuration)
            log.post(.info, "Save Editor opened on \(profile.name)", source: "Saves")
        } catch {
            log.post(.error, "Unable to open the Save Editor: \(error.localizedDescription)", source: "Saves")
            saveEditorError = String(localized: "The Save Editor didn't open: \(error.localizedDescription)")
            return
        }
        if !launch.opensCards {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(launch.cards.path, forType: .string)
            saveEditorHint = profile.uuid
        }
    }
}
