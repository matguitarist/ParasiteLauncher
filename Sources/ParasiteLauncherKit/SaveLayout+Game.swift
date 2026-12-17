@_exported import LauncherKit

// Profile names, copying a profile, keeping its saves, and save backups come from LauncherKit.

public extension Game {
    /// What in a profile's data folder is a save. The HD packs beside them are gigabytes and can be downloaded again, so
    /// they stay out of backups.
    var saves: SaveLayout {
        switch self {
        case .parasiteEve:
            SaveLayout(folder: "data", settings: ["data/parasite-eve.toml", "data/pe_mods.ini"],
                       files: .matching { name in
                           ["memory-cards", "pe_collection.ini", "pe_wardrobe.ini"].contains(name)
                               || (name.hasPrefix("quicksave_") && (name.hasSuffix(".pec") || name.hasSuffix(".mcd")))
                       },
                       removedFromCopy: ["data/logs"])
        case .parasiteEve2:
            SaveLayout(folder: "data", settings: ["data/settings.ini"], files: .matching { $0 == "memory-cards" })
        }
    }
}
