# Stories

## M1 Play both games (0.1.0)

### S-001 Add my discs
As the player, I drop or choose my disc images and see which game and disc each one is.
Screens: discs, discs-missing, discs-failed
Acceptance:
- [unit] Each disc of both games is recognized from its files, on either game's page.
- [unit] An archive, a CUE without its BIN, another game, an unsupported region and a damaged image each say why.
- [live] A real image of each disc is recognized.
Status: done

### S-002 Install a port
As the player, I install the newest release of a game in one click.
Screens: install, install-failed
Depends: S-001
Acceptance:
- [unit] The game's zip is chosen, never the Save Editor or the Translator.
- [unit] A zip without the game, or with a bad signature, installs nothing.
- [live] Both current releases download, match their checksum and unpack.
Status: done

### S-003 Play, stop, see my play time
As the player, I press Play and the game starts in my profile with my discs.
Screens: pe1, pe2
Depends: S-002
Acceptance:
- [unit] Each game gets its own arguments and its profile's folders.
- [self] Missing game files or discs say what to do.
- [manual] Each game starts, saves in its profile, and Stop ends it.
Status: done

### S-004 Update without losing anything
As the player, I update a game and my saves are backed up first.
Screens: pe2
Acceptance:
- [unit] A backup holds saves only and restores them.
- [manual] An update keeps settings and saves.
Status: built

### S-005 Keep playthroughs apart
As the player, I add, rename, duplicate and delete profiles of both games.
Screens: profiles
Acceptance:
- [self] A copy belongs to the same game; deleting can keep the saves.
Status: done

### S-006 Change settings before playing
As the player, I pick a profile in Settings and change its picture and sound.
Screens: settings-display, settings-gameplay
Acceptance:
- [unit] Only the changed keys of the game's file change.
- [manual] The game starts with what Settings shows.
Status: built

### S-007 Mods and translations for the first game
As the player, I turn on the built-in mods and add a translation.
Screens: mods
Acceptance:
- [unit] The switch and a .pelang file land where the game reads them.
- [manual] The game offers the translation.
Status: built

### S-012 Use CHD images
As the player, I add CHD images of either game and play from them.
Screens: discs-unpacking
Depends: S-001
Acceptance:
- [unit] Each disc is recognized inside its CHD; a damaged or unsuitable CHD says why.
- [unit] For the second game, the unpacked copy matches the original BIN, with every codec chdman uses for CDs.
- [manual] Each game starts from a CHD.
Status: done

## M2 Comfort (0.2.0)

### S-013 Choose my controller's buttons
As the player, I see my controllers and set the first game's controller buttons in Settings, with my pad's own names.
Screens: settings-controls, settings-controls-pe2
Acceptance:
- [unit] The defaults are PsyZ's; a game button trades places with the one that had it; a shortcut can share or be unset.
- [unit] Only the changed keys of parasite-eve.toml's [controller] section are written; the keyboard's stay.
- [snap] Each row shows the PlayStation button and the one it is on this controller; a press lights its row.
- [manual] The game plays with the new buttons.
Status: built

### S-008 Open the Save Editor
As the player, I open the port's own Save Editor on my profile's memory cards.
Screens: save-editor-hint
Acceptance:
- [unit] The first game's editor gets the profile's bu00 and settings folder; the second's card folder is card0.
- [unit] A release without an editor has no button.
- [snap] For the second game, a note says how to open the copied card folder in its editor.
- [manual] Each editor opens with the profile's saves; saves are backed up first.
Status: built

### S-009 Download the HD backgrounds once for all profiles
As the player, I download a game's HD backgrounds once in the game, and every profile of that game uses them.
Acceptance:
- [unit] Each profile's mods/upscale is a relative link to one folder per game; packs a profile already had move in.
- [unit] Before the second game starts, its pack pointer and settings point at the current profile's folder.
- [self] A profile's pack folder is a link into the data folder.
- [manual] A pack downloaded in one profile shows in another without downloading again.
Status: built
Note: the packs come from the port author's server through the game's own downloader (pe.polanka.ovh, with its own
checks); the launcher shares them rather than downloading them itself, so there is one downloader to trust.

### S-010 Import saves from an emulator
As the player, I bring a memory card from DuckStation into a profile.
Screens: saves-import
Acceptance:
- [unit] The second game's saves are read from .mcd/.mcr/.srm, .gme, .mcs and single save files; nothing on the card
  is replaced, a taken slot letter moves to a free one, a full card leaves the rest out.
- [self] A DuckStation card's save lands in the profile's card0.
- [manual] The first game imports through its own `--card import` (never over a save, undoable) and shows the saves.
Status: built

### S-011 Remove old versions
As the player, I get back the space of releases no profile uses.
Screens: settings-updates
Acceptance:
- [unit] Only version folders no profile plays are listed, oldest first; an unpack in progress stays.
- [snap] Settings › Updates lists them with their size, and removes them after a confirmation.
Status: built

## Later
- RetroAchievements (AchievementsKit) if a port supports them.

## Dropped
- Building the ports on this Mac: their releases are signed and notarized.
