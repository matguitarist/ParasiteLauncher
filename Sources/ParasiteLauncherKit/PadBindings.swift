import ControllerKit
import Foundation

/// One of Parasite Eve's controller bindings, by its key in parasite-eve.toml's [controller] section. The second game's
/// buttons can't be changed: it always uses the defaults below.
public enum PadAction: String, CaseIterable, Identifiable, Sendable {
    case cross = "Cross", circle = "Circle", square = "Square", triangle = "Triangle"
    case l1 = "L1", r1 = "R1", l2 = "L2", r2 = "R2", l3 = "L3", r3 = "R3"
    case select = "Select", start = "Start"
    case up = "Up", down = "Down", left = "Left", right = "Right"
    /// The port's own: fast forward, a screenshot, its Settings menu (two buttons pressed together) and its Mods menu.
    case speed = "Speed", screenshot = "Screenshot", settings = "Settings", settings2 = "Settings2", mods = "Mods"

    public var id: String { rawValue }

    /// The port's own shortcuts start unset, can be unset, and may share a button with the game's.
    public var isShortcut: Bool { playStationButton == nil }

    public static var gameButtons: [PadAction] { allCases.filter { !$0.isShortcut } }
    public static var shortcuts: [PadAction] { allCases.filter(\.isShortcut) }

    /// The PlayStation button it plays as, where it sits on the pad.
    public var playStationButton: ControllerButton? {
        switch self {
        case .cross: .bottom
        case .circle: .right
        case .square: .left
        case .triangle: .top
        case .l1: .l1
        case .r1: .r1
        case .l2: .l2
        case .r2: .r2
        case .l3: .l3
        case .r3: .r3
        case .select: .select
        case .start: .start
        case .up: .dpadUp
        case .down: .dpadDown
        case .left: .dpadLeft
        case .right: .dpadRight
        case .speed, .screenshot, .settings, .settings2, .mods: nil
        }
    }

    /// PsyZ's defaults (gamepad_p1, the same in both ports): the button in the same place.
    public var defaultValue: Int { playStationButton.map(PadBinding.value) ?? PadBinding.none }
}

/// The ports' values for a controller button: SDL3's SDL_GamepadButton, which names places, so the bottom button is 0
/// on every controller; 26 and 27 (SDL_GAMEPAD_BUTTON_COUNT and the next) are the triggers; -1 is none.
public enum PadBinding {
    public static let none = -1
    /// What the first port accepts.
    public static let range = -1...27

    private static let buttons: [(Int, ControllerButton)] = [
        (0, .bottom), (1, .right), (2, .left), (3, .top), (4, .select), (5, .home), (6, .start), (7, .l3), (8, .r3),
        (9, .l1), (10, .r1), (11, .dpadUp), (12, .dpadDown), (13, .dpadLeft), (14, .dpadRight), (26, .l2), (27, .r2),
    ]

    /// Nil for none, and for buttons ControllerKit doesn't name (paddles, the touchpad, the capture button).
    public static func button(_ value: Int) -> ControllerButton? { buttons.first { $0.0 == value }?.1 }

    public static func value(_ button: ControllerButton) -> Int { buttons.first { $0.1 == button }!.0 }

    /// Every button but Home, which macOS keeps.
    public static let choices = ControllerButton.allCases.filter { $0 != .home }
}

extension GameSettings {
    public static let defaultPads = Dictionary(uniqueKeysWithValues: PadAction.allCases.map { ($0, $0.defaultValue) })

    public func pad(_ action: PadAction) -> Int { pads[action] ?? action.defaultValue }

    /// Gives an action a button. Among the game's buttons, the one that had it gets the old one, so one press never
    /// plays two; a shortcut may share a button, and can be unset. The game's buttons can't: the port refuses -1 for them.
    public mutating func assign(_ button: ControllerButton?, to action: PadAction) {
        guard let button else {
            if action.isShortcut { pads[action] = PadBinding.none }
            return
        }
        let value = PadBinding.value(button)
        guard !action.isShortcut else { return pads[action] = value }
        var game = Dictionary(uniqueKeysWithValues: PadAction.gameButtons.map { ($0, pad($0)) })
        game.trade(value, to: action, unassigned: PadBinding.none)
        pads.merge(game) { $1 }
    }

    static func padFields() -> [Field] {
        PadAction.allCases.map { action in
            Field(section: "controller", key: action.rawValue, get: { String($0.pad(action)) }, set: { settings, text in
                guard let value = Int(text), PadBinding.range.contains(value), value != PadBinding.none || action.isShortcut else { return }
                settings.pads[action] = value
            })
        }
    }
}
