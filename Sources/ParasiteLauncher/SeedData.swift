import AppKit
import AppTestKit
import ParasiteLauncherKit
import SwiftUI

/// Made-up profiles, discs and art for snapshots (APP_SEED=1), only ever in a test store.
enum SeedData {
    static func addIfRequested(model: AppModel) {
        guard TestRun.isSeeded() else { return }
        if model.discs.isEmpty {
            for (game, name, number) in [(Game.parasiteEve, "Parasite Eve (USA)", 1), (.parasiteEve, "Parasite Eve (USA)", 2),
                                         (.parasiteEve2, "Parasite Eve II (USA)", 1)] {
                let url = URL(fileURLWithPath: "/Users/Shared/PlayStation/\(name) (Disc \(number)).cue")
                let disc = DiscCheck.Disc(url: url, game: game, number: number, region: .northAmerica, format: .cue)
                model.context.insert(DiscSource(disc))
            }
        }
        if model.profiles.isEmpty {
            add("Parasite Eve", .parasiteEve, "0.17.3", installed: 1_797_000_000, playedHoursAgo: 3, playTime: 18_420, to: model)
            add("EX Game", .parasiteEve, "0.17.3", installed: 1_796_500_000, playedHoursAgo: 50, playTime: 5_400, to: model)
            add("Parasite Eve II", .parasiteEve2, "0.3.9", installed: 1_796_000_000, playedHoursAgo: 26, playTime: 9_300, to: model)
        }
        try? model.context.save()
        let release = GameRelease(game: .parasiteEve2, version: "0.4.0", zipName: "Parasite-Eve-II-0.4.0-macos-arm64.zip",
                                  zipURL: Game.parasiteEve2.page, size: 15_688_176, sha256: "")
        model.latestReleases[.parasiteEve2] = UpdateCheck.Latest(release: release, notes: [
            UpdateCheck.Notes(version: "0.4.0", published: nil, body: "- Sample note", page: nil),
        ], checkedAt: .now)
        if let profile = model.profiles(of: .parasiteEve).first {
            let lang = LanguagePacks.folder(profile: profile.folder)
            try? FileManager.default.createDirectory(at: lang, withIntermediateDirectories: true)
            try? Data().write(to: lang.appending(path: "Sample Translation.pelang"))
        }
        addPlaceholderArt()
        model.refreshArt()
        let log = model.log
        log.post(.info, "Parasite Eve Disc 1 added (cue, usa)", source: "Discs")
        log.post(.info, "Installed parasite-eve-pc 0.17.3 as Parasite Eve", source: "Install")
        log.post(.info, "Starting Parasite Eve (parasite-eve-pc 0.17.3)", source: "Play")
    }

    private static func add(_ name: String, _ game: Game, _ version: String, installed: Double, playedHoursAgo: Double, playTime: Double, to model: AppModel) {
        let profile = Profile(name: name, game: game, gameVersion: version)
        profile.installedAt = Date(timeIntervalSince1970: installed)
        profile.lastPlayedAt = .now.addingTimeInterval(-playedHoursAgo * 3600)
        profile.playTime = playTime
        model.context.insert(profile)
        try? ProfileBuilder.prepare(game, profile: profile.folder)
    }

    static func addPlaceholderArt() {
        let root = AppModel.seedArt
        for (game, dark, light) in [(Game.parasiteEve, 0x3B0D05, 0xA33A12), (.parasiteEve2, 0x0B1E33, 0x2E6A8E)] as [(Game, UInt32, UInt32)] {
            let name = game.releaseNames[0]
            let (dark, light) = (NSColor(hex: dark), NSColor(hex: light))
            writePNG(size: NSSize(width: 1600, height: 900), to: root.appending(path: "fanart/\(name).png")) { rect in
                NSGradient(starting: dark, ending: light)?.draw(in: rect, angle: 30)
                NSColor.white.withAlphaComponent(0.08).setFill()
                for i in 0..<10 { NSBezierPath(ovalIn: NSRect(x: CGFloat(i * 160), y: CGFloat((i * 197) % 700), width: 90, height: 90)).fill() }  // grid: ok drawing placeholder art, not layout
            }
            writePNG(size: NSSize(width: 900, height: 260), to: root.appending(path: "logos/\(name).png")) { rect in
                let text = NSAttributedString(string: game.name.uppercased(), attributes: [
                    .font: NSFont.systemFont(ofSize: 80, weight: .black), .foregroundColor: NSColor.white])
                let size = text.size()
                text.draw(at: NSPoint(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2))
            }
            writePNG(size: NSSize(width: 300, height: 300), to: root.appending(path: "2dboxes/\(name).png")) { rect in
                NSGradient(starting: light, ending: dark)?.draw(in: NSBezierPath(roundedRect: rect.insetBy(dx: 20, dy: 20), xRadius: 30, yRadius: 30), angle: 90)
            }
        }
    }

    private static func writePNG(size: NSSize, to url: URL, draw: @escaping (NSRect) -> Void) {
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        let image = NSImage(size: size, flipped: false) { rect in draw(rect); return true }
        guard let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? png.write(to: url)
    }
}
