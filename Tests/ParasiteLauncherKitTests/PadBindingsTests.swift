import ControllerKit
import Foundation
@testable import ParasiteLauncherKit
import Testing

struct PadBindingsTests {
    let folder: TestFolder
    init() throws { folder = try TestFolder() }

    var profile: URL { folder.url.appending(path: "profile", directoryHint: .isDirectory) }

    @Test func defaultsArePsyZs() {
        // gamepad_p1: COUNT, COUNT + 1, LEFT_SHOULDER, RIGHT_SHOULDER, NORTH, EAST, SOUTH, WEST, BACK, LEFT_STICK,
        // RIGHT_STICK, START, DPAD_UP, DPAD_RIGHT, DPAD_DOWN, DPAD_LEFT, in the order of the port's names.
        let psyz: [PadAction: Int] = [.l2: 26, .r2: 27, .l1: 9, .r1: 10, .triangle: 3, .circle: 1, .cross: 0, .square: 2,
                                      .select: 4, .l3: 7, .r3: 8, .start: 6, .up: 11, .right: 14, .down: 12, .left: 13]
        for action in PadAction.gameButtons { #expect(action.defaultValue == psyz[action], "\(action)") }
        for action in PadAction.shortcuts { #expect(action.defaultValue == PadBinding.none) }
        #expect(PadAction.allCases.count == 21)
    }

    @Test func everyChoiceHasAValue() {
        for button in PadBinding.choices { #expect(PadBinding.button(PadBinding.value(button)) == button) }
        #expect(PadBinding.button(20) == nil)
    }

    @Test func aGameButtonTradesPlaces() {
        var settings = GameSettings.defaults(.parasiteEve)
        settings.assign(.top, to: .cross)
        #expect(settings.pad(.cross) == 3)
        #expect(settings.pad(.triangle) == 0)
        settings.assign(nil, to: .cross)
        #expect(settings.pad(.cross) == 3, "the port refuses an unset game button")
    }

    @Test func aShortcutSharesAndUnsets() {
        var settings = GameSettings.defaults(.parasiteEve)
        settings.assign(.l3, to: .speed)
        #expect(settings.pad(.speed) == 7)
        #expect(settings.pad(.l3) == 7)
        settings.assign(nil, to: .speed)
        #expect(settings.pad(.speed) == PadBinding.none)
    }

    @Test func readsAndWritesTheControllerSection() throws {
        try ProfileBuilder.prepare(.parasiteEve, profile: profile)
        let file = GameSettings.file(.parasiteEve, profile: profile)
        // As the port writes it, with a value it accepts that ControllerKit doesn't name, and one it would refuse.
        var text = try String(contentsOf: file, encoding: .utf8)
        text += "\n[keyboard]\nCross = 27\n\n[controller]\nCross = 20\nCircle = -1\nSpeed = 26\n"
        try text.write(to: file, atomically: true, encoding: .utf8)

        var settings = GameSettings.load(.parasiteEve, profile: profile)
        #expect(settings.pad(.cross) == 20)
        #expect(settings.pad(.circle) == 1)
        #expect(settings.pad(.speed) == 26)

        settings.assign(.r3, to: .screenshot)
        settings.assign(.right, to: .square)
        try settings.save(.parasiteEve, profile: profile)
        let saved = try String(contentsOf: file, encoding: .utf8)
        #expect(GameSettings.load(.parasiteEve, profile: profile) == settings)
        #expect(saved.contains("[keyboard]\nCross = 27"), "the keyboard's Cross stays")
        #expect(!saved.contains("Triangle"), "only what changed is written")
    }
}
