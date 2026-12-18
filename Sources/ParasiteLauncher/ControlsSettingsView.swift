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
        ProfileSettings { game, $settings in
            switch game {
            case .parasiteEve:
                Section {
                    ForEach(PadAction.gameButtons) { row($0, settings: $settings) }
                } header: {
                    Text("Buttons")
                } footer: {
                    Text("Click a button, then press the new one on your controller, or choose it from the menu.")
                }
                Section {
                    ForEach(PadAction.shortcuts) { row($0, settings: $settings) }
                    HStack {
                        Spacer()
                        Button("Reset to Defaults") {
                            listening = nil
                            settings.pads = GameSettings.defaultPads
                        }
                        .disabled(settings.pads == GameSettings.defaultPads)
                    }
                } header: {
                    Text("Shortcuts")
                } footer: {
                    Text("They start unset and may share a button with the game. The settings menu opens when its two buttons are pressed together.")
                }
            case .parasiteEve2:
                Section {
                    ForEach(PadAction.gameButtons) { action in
                        LabeledContent {
                            ControllerButtonLabel(PadBinding.button(action.defaultValue)!, on: controllers.iconFamily)
                                .pressedHighlight(isPressed(action.defaultValue), accent: Palette.accent, cornerRadius: Radius.control)
                        } label: {
                            playStationLabel(action)
                        }
                    }
                } header: {
                    Text("Buttons")
                } footer: {
                    Text("Parasite Eve II's controller buttons can't be changed yet. Its keys can: press Esc in the game, then Controls.")
                }
            }
        }
        Section {
            ConnectedControllersList(controllers, accent: Palette.accent)
            ControllerIconsPicker(selection: Bindable(controllers).chosenIcons)
                .help("The buttons shown on this page")
        } header: {
            Text("Controllers")
        }
        .onAppear { controllers.startWatchingPresses() }
        .onDisappear {
            listening = nil
            controllers.stopWatchingPresses()
        }
        .onChange(of: listening) { _, action in
            if action != nil { listenForEscape() } else { stopListeningForEscape() }
        }
    }

    private func row(_ action: PadAction, settings: Binding<GameSettings>) -> some View {
        let value = settings.wrappedValue.pad(action)
        return LabeledContent {
            ControllerButtonPicker(String(localized: "Controller button for \(action.label)"),
                                   selection: Binding { PadBinding.button(value) } set: { settings.wrappedValue.assign($0, to: action) },
                                   isListening: Binding { listening == action } set: { listening = $0 ? action : nil },
                                   monitor: controllers, choices: PadBinding.choices,
                                   unknown: value == PadBinding.none ? nil : String(localized: "Other (\(value))"))
                .pressedHighlight(isPressed(value), accent: Palette.accent, cornerRadius: Radius.control)
        } label: {
            if action.isShortcut {
                Text(action.label)
            } else {
                playStationLabel(action)
            }
        }
    }

    /// The button the game knows, as the original controller had it: Select and Start, not a newer pad's names.
    private func playStationLabel(_ action: PadAction) -> some View {
        HStack(spacing: Space.xs) {
            // Select and Start have no picture of their own on the original pad: keep the names lined up.
            ControllerButtonIcon(action.playStationButton!, on: .playStation)
                .opacity(action == .select || action == .start ? 0 : 1)
            Text(action.label)
        }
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
