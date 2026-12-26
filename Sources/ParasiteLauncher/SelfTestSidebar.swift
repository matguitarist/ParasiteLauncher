import AppKit
import AppTestKit
import LauncherKit
import ParasiteLauncherKit

extension SelfTest {
    /// A page taller than the smallest window pushes the sidebar under the toolbar. Every page as it opens, then the
    /// welcome, install and Play pages with the most they can show.
    static func checkSidebar(model: AppModel) async {
        let page = model.sidebar
        let profile = Profile(name: "Sidebar", game: .parasiteEve2, gameVersion: "0.0.1")
        model.context.insert(profile)
        try? model.context.save()
        model.select(profile)
        for item in SidebarItem.allCases {
            model.sidebar = item
            await checkSidebar(with: "the \(item.rawValue) page")
        }

        model.sidebar = .parasiteEve2
        model.choosingDiscs = .parasiteEve2
        model.discStates[.parasiteEve2] = .failed(DiscCheck.Problem.binMissing("Parasite Eve II (USA) (Disc 2).bin").message,
                                                  file: "Parasite Eve II (USA) (Disc 2).cue")
        await checkSidebar(with: "a refused disc on the welcome page")
        model.discStates[.parasiteEve2] = nil
        model.choosingDiscs = nil

        model.install = InstallState(game: .parasiteEve2, version: "99.0", phase: .failed(GameRelease.Failure.damaged.message))
        await checkSidebar(with: "a failed install")
        model.install = nil

        let latest = model.latestReleases[.parasiteEve2]
        let release = GameRelease(game: .parasiteEve2, version: "99.0", zipName: "Sample.zip",
                                  zipURL: URL(fileURLWithPath: "/tmp/Sample.zip"), size: 1, sha256: "")
        model.latestReleases[.parasiteEve2] = UpdateCheck.Latest(release: release, notes: [VersionChanges(tag: "99.0", notes: "- Sample note")])
        model.lastGameFailure = GameFailure(profile: profile.uuid, log: Store.logURL, status: 134, pid: 1, profileFolder: profile.folder)
        model.playFailure = PlayFailure(profile: profile.uuid, error: .gameMissing)
        model.saveEditorHint = profile.uuid
        await checkSidebar(with: "the Play page with an update and a game that stopped")
        model.latestReleases[.parasiteEve2] = latest
        model.lastGameFailure = nil
        model.playFailure = nil
        model.saveEditorHint = nil

        model.context.delete(profile)
        try? model.context.save()
        model.sidebar = page
    }

    private static func checkSidebar(with what: String) async {
        let sidebar = await SidebarFit.atSmallestSize()
        check("\(what) leaves the sidebar in place", sidebar.fits, sidebar.detail)
    }
}
