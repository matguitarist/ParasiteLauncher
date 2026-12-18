import Foundation
@testable import ParasiteLauncherKit
import Testing

struct SaveEditorTests {
    let folder: TestFolder
    init() throws { folder = try TestFolder() }

    var profile: URL { folder.url.appending(path: "profile", directoryHint: .isDirectory) }

    /// A release with the game and, when asked, its Save Editor beside it.
    func release(_ game: Game, editor: Bool) throws -> URL {
        let app = folder.url.appending(path: "\(game.rawValue)/\(game.appBundleName)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        if editor {
            let bundle = SaveEditorLaunch.editor(game, gameApp: app)
            _ = try folder.write("<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict><key>CFBundleExecutable</key><string>tool</string></dict></plist>",
                             to: "\(game.rawValue)/\(game.saveEditorBundleName)/Contents/Info.plist")
            let tool = try folder.write("#!/bin/sh\n", to: "\(game.rawValue)/\(game.saveEditorBundleName)/Contents/MacOS/tool")
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
            #expect(bundle.lastPathComponent == game.saveEditorBundleName)
        }
        return app
    }

    @Test func opensTheProfilesCards() throws {
        let app = try release(.parasiteEve, editor: true)
        let launch = try SaveEditorLaunch.prepare(.parasiteEve, gameApp: app, profile: profile)
        let data = ProfileBuilder.data(in: profile)
        #expect(launch.arguments == [data.appending(path: "memory-cards/bu00").path])
        #expect(launch.environment["PE_CONFIG_HOME"] == data.path)
        #expect(launch.opensCards)
        #expect(FileManager.default.fileExists(atPath: launch.cards.path))
    }

    @Test func theSecondShowsWhereTheCardsAre() throws {
        let app = try release(.parasiteEve2, editor: true)
        let launch = try SaveEditorLaunch.prepare(.parasiteEve2, gameApp: app, profile: profile)
        let data = ProfileBuilder.data(in: profile)
        #expect(launch.cards.path == data.appending(path: "memory-cards/card0").path)
        #expect(launch.arguments.isEmpty)
        #expect(!launch.opensCards)
    }

    @Test func aReleaseWithoutOne() throws {
        let app = try release(.parasiteEve2, editor: false)
        #expect(!SaveEditorLaunch.isAvailable(.parasiteEve2, gameApp: app))
        #expect(throws: GameLaunch.Problem.missingExecutable) { try SaveEditorLaunch.prepare(.parasiteEve2, gameApp: app, profile: profile) }
    }
}
