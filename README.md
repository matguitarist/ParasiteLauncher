# Parasite Launcher

> [Version française](README.fr.md)

A Mac launcher for **Parasite Eve** and **Parasite Eve II**. It installs the native ports by
[khasinski](https://github.com/khasinski), keeps them up to date, and plays them from your own disc images.

**[Download Parasite Launcher](https://github.com/matguitarist/ParasiteLauncher/releases/latest/download/ParasiteLauncher.dmg)** · macOS 26 or later, Apple silicon.

**No game files are included.** You need your own discs.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/play-dark.webp">
  <img src="docs/screenshots/play-light.webp" alt="Parasite Launcher Play page for Parasite Eve and Parasite Eve II">
</picture>

## What it does

- Recognizes your discs when you drop them in, and tells you what's wrong when one doesn't fit.
- Downloads each port from its own GitHub releases, and checks its checksum and signature.
- Keeps profiles: each has its own saves, settings and mods.
- Backs up saves, before every update and whenever you ask, imports them from emulators such as DuckStation, and opens each port's Save Editor on a profile's cards.
- Sets picture detail, widescreen, smoothing, volume and more before you play.
- Shows your controllers, and lets you choose the first game's controller buttons, with your pad's own names.
- Turns on the first game's built-in mods and adds community translations.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/profiles-dark.webp">
  <img src="docs/screenshots/profiles-light.webp" alt="Parasite Launcher Profiles view">
</picture>

## What you need

- A Mac with Apple silicon and macOS 26.
- **Parasite Eve**: both discs, North American or Japanese, as CUE with BIN, CHD or ISO.
- **Parasite Eve II**: both North American discs, as CUE with BIN, or CHD. Its port can't read CHD, so the launcher keeps
  an unpacked copy, up to about 700 MB per disc.

The ports are young: the first is in beta, and the second is in early development, so it may not play to the end yet.

## Build

```sh
./build.sh --open
swift test --scratch-path ~/Library/Developer/ParasiteLauncher/test-build
```

## Credits

- [parasite-eve-pc](https://github.com/khasinski/parasite-eve-pc) and
  [parasite-eve-ii-pc](https://github.com/khasinski/parasite-eve-ii-pc), the native ports, by khasinski.
- [PsyZ](https://github.com/Xeeynamo/psyz) by Xeeynamo, the runtime under both
  ([the ports' version](https://github.com/khasinski/parasite-eve-psyz)).
- The decompilations: [Parasite Eve](https://github.com/khasinski/parasite-eve-decomp) by khasinski and
  [Parasite Eve II](https://github.com/GabeRealB/parasite-eve-2-decomp) by GabeRealB and contributors.
- [libchdr](https://github.com/rtissera/libchdr) by Romain Tisserand and contributors, which reads CHD images. Its
  licenses are in [Vendor](Vendor/Third-Party%20Licenses.txt).
- faligame's HD Remaster projects for [Parasite Eve](https://github.com/faligame/Parasite-Eve-HD-Remaster) and
  [Parasite Eve II](https://github.com/faligame/Parasite-Eve-2-HD-Remaster), whose credits started this one.

The launcher is under the [MIT license](LICENSE). The ports have their own. Unofficial: not affiliated with Square Enix
or the ports' authors. *Parasite Eve* is a trademark of Square Enix.
