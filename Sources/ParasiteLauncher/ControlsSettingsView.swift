import AppKit
import ControllerKit
import ControllerKitUI
import ParasiteLauncherKit
import SwiftUI

/// Settings › Controls: the connected controllers, and each game's controller buttons. Only the first game's can be
/// changed; they're saved in its parasite-eve.toml, where its own Controls page reads them too.
struct ControlsSettingsView: View {
    @Environment(AppModel.self) private var model
    /// The action waiting for a press on a controller.
    @State private var listening: PadAction?
    @State private var escape: Any?

    private var controllers: ControllerMonitor { model.controllers }

    var body: some View {
        ControllersSection(controllers, accent: Palette.accent)
            .onAppear { controllers.startWatchingPresses() }
            .onDisappear {
                listening = nil
                controllers.stopWatchingPresses()
            }
            .onChange(of: listening) { _, action in
                if action != nil { listenForEscape() } else { stopListeningForEscape() }
            }
        ProfileSettings { game, $settings in
            switch game {
            case .parasiteEve:
                ButtonMappingSection(
                    rows: PadAction.gameButtons.map { action in
                        ButtonMappingRow(id: action.rawValue, title: action.label, isPressed: isPressed(settings.pad(action))) {
                            padCell(action, settings: $settings)
                        }
                    },
                    swap: nil,
                    restore: {
                        listening = nil
                        for action in PadAction.gameButtons { settings.pads[action] = action.defaultValue }
                    },
                    canRestore: PadAction.gameButtons.contains { settings.pads[$0] != $0.defaultValue },
                    accent: Palette.accentText
                )
                Section {
                    ForEach(PadAction.shortcuts) { row($0, settings: $settings) }
                    HStack {
                        Spacer()
                        Button("Restore Defaults") {
                            listening = nil
                            for action in PadAction.shortcuts { settings.pads[action] = action.defaultValue }
                        }
                        .disabled(PadAction.shortcuts.allSatisfy { settings.pads[$0] == $0.defaultValue })
                    }
                } header: {
                    Text("Shortcuts")
                } footer: {
                    Text("They start unset and may share a button with the game. The settings menu opens when its two buttons are pressed together.")
                }
            case .parasiteEve2:
                ButtonMappingSection(
                    rows: PadAction.gameButtons.map { action in
                        ButtonMappingRow(id: action.rawValue, title: action.label, isPressed: isPressed(action.defaultValue)) {
                            ControllerButtonLabel(PadBinding.button(action.defaultValue)!, on: controllers.iconFamily)
                                .pressedHighlight(isPressed(action.defaultValue), accent: Palette.accent, cornerRadius: Radius.control)
                        }
                    },
                    swap: nil,
                    restore: {},
                    canRestore: false,
                    accent: Palette.accentText,
                    footer: Text("Parasite Eve II's controller buttons can't be changed yet. Its keys can: press Esc in the game, then Controls.")
                )
            }
        }
    }

    private func padCell(_ action: PadAction, settings: Binding<GameSettings>) -> some View {
        let value = settings.wrappedValue.pad(action)
        return ControllerButtonPicker(String(localized: "Controller button for \(action.label)"),
                                      selection: Binding { PadBinding.button(value) } set: { settings.wrappedValue.assign($0, to: action) },
                                      isListening: Binding { listening == action } set: { listening = $0 ? action : nil },
                                      monitor: controllers, choices: PadBinding.choices,
                                      unknown: value == PadBinding.none ? nil : String(localized: "Other (\(value))"))
            .pressedHighlight(isPressed(value), accent: Palette.accent, cornerRadius: Radius.control)
    }

    private func row(_ action: PadAction, settings: Binding<GameSettings>) -> some View {
        LabeledContent(action.label) { padCell(action, settings: settings) }
    }

    private func isPressed(_ value: Int) -> Bool {
        PadBinding.button(value).map(controllers.pressed.contains) ?? false
    }

    /// Escape gives up on a controller button.
    private func listenForEscape() {
        stopListeningForEscape()
        escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53 else { return event }
            listening = nil
            return nil
        }
    }

    private func stopListeningForEscape() {
        if let escape { NSEvent.removeMonitor(escape) }
        escape = nil
    }
}

extension PadAction {
    /// What a row is called: the PlayStation button's name, or the shortcut's.
    var label: String {
        switch self {
        case .speed: String(localized: "Fast forward")
        case .screenshot: String(localized: "Screenshot")
        case .settings: String(localized: "Settings menu")
        case .settings2: String(localized: "Settings menu, held with")
        case .mods: String(localized: "Mods menu")
        case .select: String(localized: "Select")
        case .start: String(localized: "Start")
        default: playStationButton!.name(on: .playStation)
        }
    }
}
