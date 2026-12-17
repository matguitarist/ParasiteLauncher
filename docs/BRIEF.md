# Parasite Launcher
One Mac app that installs, updates and plays the native ports of Parasite Eve and Parasite Eve II from the player's own discs.
## Replaces
Downloading each port by hand, its setup wizard, and one shared settings and saves folder per game.
## Main jobs
1. Add my discs and play.
2. Keep both ports up to date without losing saves.
3. Keep several playthroughs apart, with their own settings and mods.
## Data
- Profile: name, game, port version, play time, last played; its folder holds the game's saves, settings and mods.
- DiscSource: game, disc number, region, format, where the file is.
## Platforms
Mac only (Apple silicon, macOS 26): Swift 6, SwiftUI.
## Shape
Sidebar window: a page per game, then Profiles, Mods and Log. Local data, no accounts. Internet only to look up, download
and update the ports.
## System hooks
Disc images by drop, file chooser or ⌘O. Game art from the player's own media folder, read in place.
## Reference
NocturneLauncher (prebuilt engine, profiles), MMXLauncherPlus (several games in one app).
## Look
Native. Accent: the Mac's, or Ember orange when the Mac's is Multicolor. Icon: a mitochondrion. English and French.
## Not in version one
Other regions than the ports read, our own builds of the ports, HD pack downloads from the launcher, key binding.
