# Parasite Launcher (`ParasiteLauncher`)

A native Apple silicon Mac launcher in SwiftUI that installs, updates and plays khasinski's native ports of
[Parasite Eve](https://github.com/khasinski/parasite-eve-pc) and
[Parasite Eve II](https://github.com/khasinski/parasite-eve-ii-pc) from the player's own disc images, with saves,
settings and mods kept apart in profiles. One app for both games: they share the port author, the runtime and the code here.

Shared rules for my Mac apps (build and check, design rules, skills, git):
@~/.claude/mac-app-conventions.md

Shared rules for how every project is laid out and named:
@~/.claude/project-layout.md

## Layout

- `Sources/ParasiteLauncherKit/` everything about the ports, without SwiftUI. `Game.swift` is the descriptor: what
  differs between the two games starts there. `DiscCheck.swift` (which disc is this), `GameRelease.swift` and
  `UpdateCheck.swift` (GitHub), `ProfileBuilder.swift` (unpack, prepare a profile), `CHDImage.swift` and `UnpackedDisc.swift` (CHD), `GameLaunch.swift`
  (arguments and environment) and `SaveEditorLaunch.swift`, `CardImport.swift` (emulator cards), `GameSettings.swift` (the ports' own settings files), `PadBindings.swift` (the first
  game's controller buttons, SDL3 numbers), `LanguagePacks.swift`,
  `SaveLayout+Game.swift`, `GameReport.swift`. Tests in `Tests/ParasiteLauncherKitTests/`.
- `Vendor/libchdr/` the CHD reader, built as `Cchdr`. `Vendor/README.md` says how to update it.
- `Sources/ParasiteLauncher/` the app. `App.swift` has the window, menus, `AppModel` and the data folders;
  `Discs.swift`, `Install.swift`, `GameRunner.swift` extend `AppModel`.
- Shared kits: LauncherKit, AppShellKit, LogKit, ProcessKit, ArchiveKit, DownloadKit, FileKit, AppTestKit, ControllerKit.

## How the ports work here

- **Prebuilt and notarized.** `<prefix>-<version>-macos-arm64.zip`, checked against its SHA-256, unpacked whole into
  `<Data>/Releases/<game>/<version>/`, then `codesign --verify`. Never re-sign the app or strip its quarantine.
- **Never redistribute the first port.** It has no open-source license: the launcher downloads it from its own
  releases and nowhere else. The second is CC0.
- **Profiles.** Everything a game writes goes in `<Data>/Profiles/<uuid>/data/`:
  - Parasite Eve: `RECOMPLAUNCHER_DATA` and `PE_CONFIG_HOME`. `parasite-eve.toml` must exist before the first start,
    or the game opens its own setup wizard. We write it with screenshot uploads off.
  - Parasite Eve II: `PE2_CONFIG_DIR` (`settings.ini`, crash reports) and `PE2_MEMORY_CARD_DIR`.
- **HD backgrounds** are downloaded by the games themselves into `data/mods/upscale`, a relative link to
  `<Data>/HD Backgrounds/<game>/` made before each start (`HDPacks.swift`). The second game keeps full paths, so they
  are pointed at the profile that starts.
- **Settings files belong to the games**, which rewrite them when they run. We change only the keys shown in Settings,
  only while the game is closed. `settings.ini` has no sections and no spaces around "=" (`FlatFile`).
- **Discs are read in place** and recognized by the files on them, with the ports' own rules. CHDs are read with
  libchdr (`Vendor/`, unchanged upstream code; `CHDImage.swift`). The first game plays a CHD directly. The second can't,
  so `UnpackedDisc.swift` keeps an unpacked copy in `<Data>/Discs/pe2-<disc>/`, removed with the disc.

## Checks of its own

- `PE_LIVE=1 swift test …` downloads and unpacks both real releases (about 50 MB), without starting them.
- `PE_DISCS="/a.cue:/b.cue" tools/selftest.sh` also checks real disc images.
- Never add game files, box art or screenshots of the games to this repo.
