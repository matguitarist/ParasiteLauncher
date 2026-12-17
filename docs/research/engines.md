# Which engine plays each game

Looked at on 2026-12-17. [V] verified in the source or the release, [K] from the project's README.

| Project | Game | On a Mac | Decision |
| --- | --- | --- | --- |
| [khasinski/parasite-eve-pc](https://github.com/khasinski/parasite-eve-pc) 0.17.3 | PE | Signed, notarized arm64 zip, macOS 15+ [K]; checksum matches [V] | **Used** |
| [khasinski/parasite-eve-ii-pc](https://github.com/khasinski/parasite-eve-ii-pc) 0.4.0 | PE II | Same [K] | **Used** |
| [Snaity-CORE/pe2-pc-port](https://github.com/Snaity-CORE/pe2-pc-port) 0.10.0 | PE II | Windows x86 only [V] | No |
| [faligame HD Remaster 1](https://github.com/faligame/Parasite-Eve-HD-Remaster) and [2](https://github.com/faligame/Parasite-Eve-2-HD-Remaster) | Both | No release, source closed, Windows first [V] | Watch |
| [PSXRecomp](https://github.com/mstan/psxrecomp) | Any | arm64 builds, PolyForm Noncommercial [K] | Not needed |

## What the launcher relies on

- PE: `RECOMPLAUNCHER_DATA` moves settings, cards, mods and logs; `--disc`, `--disc2`; the setup wizard shows only
  without `parasite-eve.toml` [V]. Reads CUE, BIN, ISO and CHD, North American and Japanese [V].
- PE II: `PE2_CONFIG_DIR`, `PE2_MEMORY_CARD_DIR`, `PE2_DISC2`, `--disc` [V]. Reads CUE and BIN, North American only [V]. No CHD:
  the launcher unpacks it first.
- PE II is pre-alpha. Its README says play was tested into the Shelter Laboratory; the rest of the story is unverified [K].
- PE's port has no open-source license, so the launcher only downloads it from its own releases.
