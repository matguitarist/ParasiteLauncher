import AppKit
import ParasiteLauncherKit
import ProcessKit
import SwiftUI
import UniformTypeIdentifiers

extension AppModel {
    func startBackup(_ profile: Profile) {
        Task { await backupSaves(for: profile) }
    }

    func backupSaves(for profile: Profile, label: String? = nil) async {
        guard !backingUp else { return }
        backingUp = true
        defer { backingUp = false }
        backupMessage = nil
        backupError = nil
        let backup = SaveBackup(profile.game.saves)
        let saves = profile.savesFolder
        let folder = DataFolder.backups(for: profile.uuid)
        let name = profile.name
        let result = await Task.detached(priority: .userInitiated) { () async -> Result<URL, SaveBackup.Failure> in
            do throws(SaveBackup.Failure) {
                return .success(try await backup.backup(saves: saves, into: folder, profileName: name, label: label))
            } catch {
                return .failure(error)
            }
        }.value
        switch result {
        case .success(let zip):
            log.post(.info, "Backed up saves for \(name) to \(zip.lastPathComponent)", source: "Saves")
            backupMessage = String(localized: "Saved backup: \(zip.lastPathComponent)")
        case .failure(.noSaves):
            backupError = String(localized: "There are no saves in this profile yet.")
        case .failure(let error):
            log.post(.error, "Backup failed for \(name): \(error)", source: "Saves")
            backupError = String(localized: "Unable to back up saves.")
        }
    }

    /// Brings saves from an emulator's memory card (DuckStation's .mcd, .mcr, .srm, .gme, .mcs) into the profile's first
    /// card, after a backup. Nothing already on the card is replaced.
    func importSaves(from file: URL, into profile: Profile) async {
        guard !isPlaying(profile), !backingUp else { return }
        backupMessage = nil
        backupError = nil
        backingUp = true
        defer { backingUp = false }
        let reading = file.startAccessingSecurityScopedResource()
        defer { if reading { file.stopAccessingSecurityScopedResource() } }
        await backUpQuietly(profile, label: "before import")
        switch profile.game {
        case .parasiteEve:
            // The game's own import, which knows its cards best.
            let executable = profile.appBundle.appending(path: "Contents/MacOS/\(profile.game.executableName)")
            let data = ProfileBuilder.data(in: profile.folder).path
            do {
                try ProfileBuilder.prepare(profile.game, profile: profile.folder)
                let output = try await Shell.run(executable.path, CardImport.firstGameArguments(file: file), in: profile.folder,
                                                 environment: ["PE_CONFIG_HOME": data, "RECOMPLAUNCHER_DATA": data], timeout: .seconds(60))
                let said = (output.text + output.errorText).trimmingCharacters(in: .whitespacesAndNewlines)
                log.post(output.succeeded ? .info : .error, "Import from \(file.lastPathComponent): \(said)", source: "Saves")
                if output.succeeded {
                    backupMessage = said.isEmpty ? String(localized: "Imported the saves.") : said
                } else {
                    backupError = said.isEmpty ? String(localized: "The game couldn't import that file.") : said
                }
            } catch {
                log.post(.error, "Import from \(file.lastPathComponent) failed: \(error)", source: "Saves")
                backupError = String(localized: "The game couldn't import that file.")
            }
        case .parasiteEve2:
            let card = SaveEditorLaunch.cards(.parasiteEve2, profile: profile.folder)
            do {
                let outcome = try CardImport.importSecondGame(from: file, into: card)
                log.post(.info, "Imported \(outcome.imported) from \(file.lastPathComponent); already there: \(outcome.alreadyThere); no room: \(outcome.noRoom)", source: "Saves")
                var parts = [outcome.imported.isEmpty ? String(localized: "No new saves.") : String(localized: "Saves imported: \(outcome.imported.count).")]
                if !outcome.alreadyThere.isEmpty { parts.append(String(localized: "Already on the card: \(outcome.alreadyThere.count).")) }
                if !outcome.noRoom.isEmpty { parts.append(String(localized: "Left out, the card is full: \(outcome.noRoom.count).")) }
                backupMessage = parts.joined(separator: " ")
            } catch {
                backupError = switch error {
                case .unreadable: String(localized: "That file can't be read.")
                case .notACard: String(localized: "That isn't a memory card or a save file.")
                case .noSaves: String(localized: "There are no Parasite Eve II saves on it. Only saves of the North American release can be imported.")
                case .cannotWrite: String(localized: "The profile's folder can't be written.")
                }
            }
        }
    }

    /// A backup made on the way to something else: only the log says so.
    func backUpQuietly(_ profile: Profile, label: String) async {
        let layout = profile.game.saves
        guard ProfileFiles(layout).hasSaves(game: profile.folder) else { return }
        do {
            let zip = try await SaveBackup(layout).backup(saves: profile.savesFolder, into: DataFolder.backups(for: profile.uuid), profileName: profile.name, label: label)
            log.post(.info, "Backed up saves \(label): \(zip.lastPathComponent)", source: "Saves")
        } catch {
            log.post(.error, "The backup \(label) failed for \(profile.name): \(error)", source: "Saves")
        }
    }
}

struct SavesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let profile: Profile

    @State private var backups: [SaveBackup.Backup] = []
    @State private var confirmRestore: SaveBackup.Backup?
    @State private var importing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("Saves — \(profile.name)")
                    .font(.title2.bold())
                Text("Back up this profile's memory cards and quick saves, restore an earlier backup, or import saves from an emulator.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(Space.lg)
            Divider()
            List {
                Section("Backups") {
                    if backups.isEmpty {
                        Text("No backups yet.").foregroundStyle(.secondary)
                    } else {
                        ForEach(backups, id: \.url) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.url.deletingPathExtension().lastPathComponent)
                                    Text(item.date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Restore") { confirmRestore = item }
                                    .disabled(model.isPlaying)
                            }
                        }
                    }
                }
            }
            .listStyle(.inset)
            if let message = model.backupMessage {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Space.lg)
                    .padding(.vertical, Space.sm)
            }
            if let error = model.backupError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .font(.callout)
                    .padding(.horizontal, Space.lg)
                    .padding(.vertical, Space.sm)
            }
            Divider()
            HStack(spacing: Space.md) {
                Button("Back Up Now") {
                    Task {
                        await model.backupSaves(for: profile)
                        reload()
                    }
                }
                .disabled(model.backingUp || model.isPlaying)
                Button("Import…") { importing = true }
                    .help("Bring saves from an emulator's memory card, such as DuckStation's. Nothing on this profile's card is replaced.")
                    .disabled(model.backingUp || model.isPlaying)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(Space.lg)
        }
        .frame(width: 500, height: 440)
        .onAppear { reload() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
            guard case .success(let file) = result else { return }
            Task {
                await model.importSaves(from: file, into: profile)
                reload()
            }
        }
        .confirmationDialog("Restore this backup?", isPresented: Binding(get: { confirmRestore != nil }, set: { if !$0 { confirmRestore = nil } })) {
            Button("Restore", role: .destructive) {
                if let item = confirmRestore {
                    Task { await restore(item) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A safety backup of your current saves will be made first.")
        }
    }

    private func reload() {
        backups = SaveBackup(profile.game.saves).list(in: DataFolder.backups(for: profile.uuid))
    }

    private func restore(_ item: SaveBackup.Backup) async {
        if ProfileFiles(profile.game.saves).hasSaves(game: profile.folder) {
            await model.backupSaves(for: profile, label: "before restore")
        }
        let backup = SaveBackup(profile.game.saves)
        let saves = profile.savesFolder
        let result = await Task.detached(priority: .userInitiated) { () async -> Result<Void, SaveBackup.Failure> in
            do throws(SaveBackup.Failure) { try await backup.restore(item.url, into: saves); return .success(()) } catch { return .failure(error) }
        }.value
        switch result {
        case .success:
            model.backupError = nil
            model.backupMessage = String(localized: "Restored backup.")
            reload()
        case .failure:
            model.backupError = String(localized: "Unable to restore that backup.")
        }
    }
}
