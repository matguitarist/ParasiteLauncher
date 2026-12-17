import AppShellUpdates
import ParasiteLauncherKit
import SwiftUI

struct InstallPage: View {
    @Environment(AppModel.self) private var model
    let state: InstallState

    var body: some View {
        VStack(spacing: Space.xxl) {
            VStack(spacing: Space.sm) {
                Text(heading)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                Text(subtitle)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }
            content
        }
        .padding(Space.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var content: some View {
        switch state.phase {
        case .checking, .unpacking:
            VStack(spacing: Space.md) {
                ProgressView().controlSize(.large)
                cancelButton
            }
        case .downloading(let done, let total):
            VStack(spacing: Space.md) {
                ProgressView(value: Double(min(done, total)), total: Double(max(total, 1)))
                    .frame(width: 360)
                Text("\(done.formatted(.byteCount(style: .file).locale(.app))) of \(total.formatted(.byteCount(style: .file).locale(.app)))")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                cancelButton
            }
        case .failed(let message):
            VStack(spacing: Space.lg) {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
                HStack(spacing: Space.md) {
                    Button("Cancel") { model.install = nil }
                        .keyboardShortcut(.cancelAction)
                    Button("Try Again") { model.retryInstall() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
    }

    private var cancelButton: some View {
        Button("Cancel") { model.cancelInstall() }
            .keyboardShortcut(.cancelAction)
    }

    private var heading: String {
        let name = [state.game.name, state.version].compactMap { $0 }.joined(separator: " ")
        return switch state.phase {
        case .checking: String(localized: "Checking GitHub…")
        case .downloading: String(localized: "Downloading \(name)")
        case .unpacking: String(localized: "Installing \(name)")
        case .failed: String(localized: "Install Failed")
        }
    }

    private var subtitle: String {
        switch state.phase {
        case .checking: String(localized: "Looking for the newest Mac version of the port.")
        case .downloading: String(localized: "From the port's own releases, by \(Credits.portAuthor).")
        case .unpacking: String(localized: "The download matched its checksum. Unpacking it and checking its signature.")
        case .failed: String(localized: "Your discs and saves were not changed.")
        }
    }
}
