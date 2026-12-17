import AppKit
import ParasiteLauncherKit
import SwiftUI
import UniformTypeIdentifiers

/// The first game's built-in mods and translations, for its current profile.
struct ModsPage: View {
    @Environment(AppModel.self) private var model
    @State private var builtIn = false
    @State private var packs: [URL] = []
    @State private var adding = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let profile = model.currentProfile(of: .parasiteEve) {
                page(profile)
            } else {
                ContentUnavailableView(
                    "No Mods Yet",
                    systemImage: SidebarItem.mods.symbol,
                    description: Text("Install Parasite Eve to use its mods and translations.")
                )
            }
        }
        .navigationTitle("Mods")
    }

    private func page(_ profile: Profile) -> some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { builtIn }, set: { setBuiltIn($0, profile) })) {
                    Text("Built-in mods")
                    Text("Costumes, quick saves and other extras that come with the port. Choose them in the game with F1.")
                }
            } header: {
                Text(verbatim: profile.name == Game.parasiteEve.name ? profile.name : "\(Game.parasiteEve.name) — \(profile.name)")
            }
            Section {
                if packs.isEmpty {
                    Text("No translation added.").foregroundStyle(.secondary)
                }
                ForEach(packs, id: \.self) { pack in
                    HStack {
                        Label(pack.deletingPathExtension().lastPathComponent, systemImage: "character.bubble")
                        Spacer()
                        Button("Remove", systemImage: "trash") { remove(pack, profile) }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .help("Move this translation to the Trash")
                    }
                }
                HStack {
                    Link("Find Translations", destination: Credits.translations)
                    Spacer()
                    Button("Add…") { adding = true }
                        .help("Add a .pelang file")
                }
            } header: {
                Text("Translations")
            } footer: {
                Text("Community translations, as .pelang files. The game asks which one to use the first time, then F1 changes it.")
            }
            Section {
                Text("Both games can download HD backgrounds themselves. While playing, press Esc, then Mods.")
            } header: {
                Text("HD Backgrounds")
            } footer: {
                Text("The packs are large, and each profile keeps its own.")
            }
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .symbolRenderingMode(.multicolor)
                }
            }
        }
        .formStyle(.grouped)
        .disabled(model.isPlaying(profile))
        .onAppear { reload(profile) }
        .onChange(of: profile.uuid) { reload(profile) }
        .onChange(of: model.isPlaying(profile)) { reload(profile) }
        .fileImporter(isPresented: $adding, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            errorMessage = nil
            for url in urls { add(url, profile) }
            reload(profile)
        }
    }

    private func reload(_ profile: Profile) {
        builtIn = BuiltInMods.isOn(profile: profile.folder)
        packs = LanguagePacks.list(profile: profile.folder)
    }

    private func setBuiltIn(_ on: Bool, _ profile: Profile) {
        errorMessage = nil
        do {
            try BuiltInMods.set(on, profile: profile.folder)
            model.log.post(.info, "Built-in mods \(on ? "on" : "off") for \(profile.name)", source: "Mods")
        } catch {
            report(error)
        }
        reload(profile)
    }

    private func add(_ url: URL, _ profile: Profile) {
        do {
            try LanguagePacks.add(url, profile: profile.folder)
            model.log.post(.info, "Added \(url.lastPathComponent) to \(profile.name)", source: "Mods")
        } catch LanguagePacks.Failure.notAPack(let name) {
            errorMessage = String(localized: "\(name) isn't a .pelang translation. Unpack it first if it's an archive.")
        } catch {
            report(error)
        }
    }

    private func remove(_ pack: URL, _ profile: Profile) {
        errorMessage = nil
        do {
            try LanguagePacks.remove(pack)
            model.log.post(.info, "Removed \(pack.lastPathComponent) from \(profile.name)", source: "Mods")
        } catch {
            report(error)
        }
        reload(profile)
    }

    private func report(_ error: any Error) {
        model.log.post(.error, "Mods: \(error)", source: "Mods")
        errorMessage = error.localizedDescription
    }
}
