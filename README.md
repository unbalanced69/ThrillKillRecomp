# Thrill Kill — Recompiled

<a href="https://recomplauncher.com/game/thrillkillrecomp"><picture><source media="(prefers-color-scheme: dark)" srcset="https://recomplauncher.com/assets/press/launcher/badge-light.svg"><img alt="Get it on RecompLauncher" src="https://recomplauncher.com/assets/press/launcher/badge-dark.svg" height="48"></picture></a>

A native PC build of *Thrill Kill Full Uncensored* (PlayStation, USA, SLUS-00752). The game's
MIPS executables are statically recompiled to C by
[psxrecomp](https://github.com/RetroPortingToolKit/psxrecomp) and linked
against a runtime that stands in for the console hardware. It is an ordinary
Windows program, not an emulator.

**This repository contains no game data.** No disc image, no extracted
executables, no BIOS, no recompiled code. You build everything from your own
copy of the game.

## Status

| Area | State |
| --- | --- |
| Boot, warning screen, intro FMV (STR/MDEC) | works |
| Title menu, character select | works, played with a gamepad |
| Fights (4 fighters, 3D arena, HUD) | works: the player controls their fighter with a gamepad (d-pad or left stick) |
| Music / sound effects (CD-DA, SPU) | audible in captures; not yet compared against hardware. Optional Clean Audio mod removes clipping crackle in fights |
| Kill-move code overlays (`KILLS/*/K*.BIN`) | load and run on the runtime's interpreter; not yet compiled ahead of time |
| Memory card saves | work: on a blank card, Options > Memory Card > Save Game Data says "Save Successful" and writes the save; after a restart the boot screen reads it back ("Previous Game Data Retrieved") and the saved progress is in effect (a hidden fighter selectable) |
| Endings (Options > Character Movies) | all 10 ending movies play once unlocked (checked with the progress record set; not by clearing Arcade mode) |
| 100,000-frame unattended soak (idle after the warning screen) | passes: no unknown dispatch, no unsupported instruction, no silent CD reads |
| 3-4 players (Multitap in Port 1, Versus / Team modes) | 4 human fighters join and fight in scripted tests |
| Unlock Everything cheat (fighters, arenas, endings) | hidden fighters and all arenas selectable in scripted tests; off by default offline, always on in online matches |
| Widescreen / ultrawide (16:9, 21:9, 32:9, fit to window) | fights render wider in scripted tests; menus and FMV stay 4:3; off by default |
| Fullscreen | Alt+Enter / Ctrl+F (F11 not bound yet) |
| Online play: LAN / Direct IP, also over Tailscale or Radmin VPN (2 players) | works: played online by the owner; delay-sync by default for smooth play; peers stay in exact lockstep in a loopback test with simulated 60 ms ping |
| "Start in Versus" launcher checkbox (offline) | boots straight to Versus character select in scripted tests, with a saved card and with a blank one; the checkbox itself not yet seen on screen |
| Online "Start in Versus" host option | goes straight to Versus character select on both peers in loopback tests (delay-sync and rollback); the room selector itself not yet seen on screen |
| Platforms | Windows 10/11 x64 only so far; Linux / Steam Deck not attempted |

How the code runs:

- `SLUS_007.52` (the boot program, at `0x801A0000`) is recompiled to C at
  build time.
- `GAME.EXE` (the main game, at `0x80010000`) is loaded by the boot program at
  run time. `setup.ps1` compiles it ahead of time from your disc into the
  runtime's native code cache (`build-release\cache\`), so it runs natively
  from the first start.
- The per-character kill-move overlays are small code files loaded during
  fights. They run on the runtime's interpreter until an ahead-of-time recipe
  for them exists.

Known gaps: audio not compared against a reference, saves stored beside the exe rather than in `%APPDATA%`, F11 not
bound, 3-4 players tested only with scripted input (not yet with four real
gamepads).

## Which disc you need

Thrill Kill was never released, and several builds circulate. The
[Thrill Kill wiki](https://thrillkill.fandom.com/wiki/Thrill_Kill_versions)
lists four. Only one works with this port: the full uncensored USA build,
serial **SLUS-00752**.

| Version (wiki name) | Serial | Works? |
|---|---|---|
| Full Uncensored | SLUS-00752 | **Yes**: this port is built from it |
| Full Censored | SLUS-00752 | No: its data differs, so the disc check refuses it |
| NTSC Beta | SLUS-12345 | No: a different, earlier build |
| PAL Beta | SLES-01337 | No: a different, earlier build |

The right copy is a `.cue` with **one** `.bin` holding all 14 tracks (1 data
track and 13 music tracks), 625,982,448 bytes. It is often named
`pr-tku.cue` / `pr-tku.bin`. The build checks the `.bin` and stops with "not
the known USA release" if it is any other copy. To check a copy yourself,
run this in PowerShell (use your own path):

```powershell
(Get-FileHash -Algorithm SHA1 "C:\Games\pr-tku.bin").Hash.ToLower()
```

It must print `413bc43ac24740ff17d96a64be7d16a79b909a5a`. A copy split into
one `.bin` per track can hold the same game but will not match; the build
needs the single-`.bin` copy.

## Quick start: release kit (Windows 10/11 x64)

The [Releases](https://github.com/unbalanced69/ThrillKillRecomp/releases)
page has a build kit, `ThrillKill-<version>-windows-x64-kit.zip`. Like this
repository it holds no game code; it builds the game from your disc without
Git or any manual setup.

1. Unzip it to a short path, for example `C:\Games\ThrillKill`.
2. Run **Build Thrill Kill.bat** and choose your `.cue` (see
   [Which disc you need](#which-disc-you-need)). The first run downloads the RetroPorting toolchain
   (about 200 MB, checked by SHA-256) into the kit's `toolchain\` folder, then
   runs `scripts\setup.ps1`.
3. Start the game with the **Thrill Kill** shortcut the build made (in the
   kit folder, and on the desktop if you said yes). It opens
   `ThrillKill\Thrill_Kill.exe`, which you can also run directly.

The build copies just what the game needs into the kit's `ThrillKill\` folder
(`scripts\make_play_folder.ps1`); your memory cards are in `ThrillKill\saves\`
and your settings in `ThrillKill\settings.toml`. Running the build again
replaces the game files and keeps those. The folder holds code compiled from
your disc: it is for your own use, do not share it. `build-release\` only
holds the build itself.

### With RecompLauncher (Windows only)

The kit carries a `recomplauncher.json`, so
[RecompLauncher](https://recomplauncher.com) can install it, ask for your
`.cue`, build the game without a window (`scripts\recomplauncher-prepare.cmd`,
which runs `install.ps1 -RecompLauncher`) and start it. Its setup step builds
into the kit's `ThrillKill\` folder like **Build Thrill Kill.bat**, skips the
shortcuts, and after an update rebuilds only when the kit changed. Play passes
your disc with `--disc`; the game page has "Start in Versus" and a choice to
skip Thrill Kill's own launcher (which has online play, controls and mods).
The setup step is PowerShell and the build needs the Windows toolchain, so this
works on Windows only: Linux, Proton and the Steam Deck are untested.

The rest of this section is for building from a git checkout.

## Requirements (Windows 10/11 x64)

- Your own copy of *Thrill Kill (USA)*, SLUS-00752, as `.cue` + `.bin` (one BIN
  holding the data track and 13 audio tracks; SHA-1 of the BIN
  `413bc43ac24740ff17d96a64be7d16a79b909a5a`). See
  [Which disc you need](#which-disc-you-need).
- Git for Windows: `winget install Git.Git`
- The RetroPorting toolchain (clang, CMake, Ninja, Python, SDL3): download
  `cmake-clang-v1-windows-x64.zip` from
  [RetroPorting-Toolchains releases](https://github.com/RetroPortingToolKit/RetroPorting-Toolchains/releases)
  and unzip it to `%USERPROFILE%\retcomm-toolchain` (or set
  `PSXRECOMP_TOOLCHAIN_DIR`).
- About 200 MB free disk and 8 GB+ RAM. The generated C is ~3 million lines.

No BIOS dump is needed: the build uses the bundled open-source OpenBIOS.

## Build

```powershell
git clone --recurse-submodules <this repo> ThrillKillRecomp
cd ThrillKillRecomp
powershell -ExecutionPolicy Bypass -File scripts\install-hooks.ps1
powershell -ExecutionPolicy Bypass -File scripts\setup.ps1 "D:\Games\Thrill Kill (USA).cue"
```

`setup.ps1` builds the recompiler, checks your disc against the known release,
extracts the executables and kill overlays into `disc\` and checks their
SHA-1s, recompiles the boot program into `generated\`, builds the game into
`build-release\`, compiles `GAME.EXE` into the native code cache, and records
where your disc is so the game can stream fights, music and movies from it.
All of those folders are gitignored.

| Variable | Effect |
| --- | --- |
| `JOBS` | build parallelism. Default: one job per 4 GB of RAM. The generated C is large: too many jobs runs out of memory, and the compiler then dies without a message. |
| `TK_SKIP_VERIFY=1` | skip the SHA-1 checks (other revisions; untested) |
| `PSXRECOMP_FRAMEWORK` | build against another psxrecomp checkout |
| `PSXRECOMP_TOOLCHAIN_DIR` | toolchain location |
| `BUILD_DIR` | build folder (default `build-release`) |

## Play

```powershell
.\ThrillKill.ps1
```

The launcher window opens first (settings, controls, BIOS/disc check). Press
Play. Pass `--no-launcher` to go straight into the game. Set `TK_DISC` to use
a different disc image.

At the warning screen, press Cross and Square together to continue.

## Controls

Keyboard (rebind in the launcher's Controls page or `build-release\keybinds.ini`):

| PlayStation | Key |
| --- | --- |
| D-pad | Arrow keys |
| Cross / Circle / Square / Triangle | X / S / Z / A |
| L1 / R1 / L2 / R2 | Q / W / E / R |
| Start / Select | Enter / Right Shift |

Gamepads are picked up through SDL's game-controller database (Xbox,
DualShock/DualSense, Switch Pro and others) and map by position.

### Up to four players

Thrill Kill supports four players through the PlayStation Multitap
(SCPH-1070), and the build plugs a virtual one into console Port 1 when the
game starts. Players 1-4 are the four multitap seats: connect up to four
gamepads, and the launcher's Controls page assigns them to players 1-4. Choose
**Versus Mode** (or Team Mode) on the title screen. At character select, each
extra player presses X to join, picks a fighter and presses X to confirm.
Arcade Mode is one human against computer opponents.

**Start in Versus.** Tick **Start in Versus** at the bottom of the launcher,
next to **Skip launcher on boot**, and the game skips the warning screen,
intro, memory-card screens and title menu by itself and opens on Versus
character select. After a match, when the game returns to the title screen
("No" on the rematch question, or Quit from the pause menu), it goes straight
back to Versus character select too. Backing out of character select without
fighting leaves you on the title screen, so Arcade and Options stay reachable.
It is saved with your settings; untick it to boot to the title screen as
usual. Online it applies when you host: the room starts in Versus if the
host's box is ticked or the room's Start in setting is Versus. A guest's box
has no effect; the guest follows the host.

Every keyboard player starts with the same keys. To share one keyboard,
give each player different keys in the launcher's Controls page. Turning off
the launcher's Multitap toggle goes back to two players without a multitap.
Every pad is a digital controller, as the game expects: the left stick and
the d-pad both move your fighter. The pad mode and the "DualShock on
multitap" option are locked for this game. With an analog pad on the
multitap, the game's menus respond but the fighter ignores it.

| Action | Key |
| --- | --- |
| Fullscreen | Alt+Enter or Ctrl+F |
| In-game menu | Esc |
| Save / load state | F5 / Shift+F5 (menu: F7) |
| Fast-forward toggle | F9 (hold: Tab) |

## Online play (LAN, Tailscale, Radmin VPN)

Two players can play over a network from the launcher's **LAN / Direct IP**
rooms. Tailscale, Radmin VPN and ZeroTier put both PCs on one virtual LAN,
so they work the same way as a home network, with no router setup.

**Both players need the same build.** The game compares the two executables
and refuses to connect if they differ. Builds come out identical when both
players use the same commit of this repository, the same toolchain release,
and a disc that passes `setup.ps1`'s checksum check.

1. **Network.** On a home network, skip this. Otherwise both players install
   [Tailscale](https://tailscale.com/) (sign in and share the host's machine
   with the other player) or [Radmin VPN](https://www.radmin-vpn.com/) (one
   player creates a network, the other joins it).
2. **Host.** Open the launcher's netplay page, create a room with
   **LAN/Direct IP Only** checked, and keep the waiting room open. When
   Windows Firewall asks, allow Thrill Kill on the network types you use. A
   VPN adapter is often a "Public" network.
3. **Join.** The other player joins by the host's IP: the LAN address
   (`192.168.x.x`), the Tailscale address (`100.x.x.x`) or the Radmin address
   (`26.x.x.x`). The host's UDP port is 7777 by default.
4. The host starts the match. The host is player 1, the guest is player 2.

**Start in Versus.** Before starting, the host can open the room's **Lobby
Settings** and set **Start in** to **Versus**. The match then skips the
warning screen, intro, memory-card screens and title menu by itself and opens
on Versus character select for both players, and returns there after each
match that ends on the title screen. The default, **Title screen**,
starts at boot as usual. Only the host can change it.

**Smoothness.** Rooms start with rollback off ("Disable Rollback" ticked).
The game then holds a steady input delay sized from the ping between the
two PCs (5-8 frames for a 20-70 ms ping) and never rewinds, so there are no
mid-match hitches or corrections. With a high or unstable ping, raise
**Manual Input Delay** a frame or two until it stays smooth. Rollback can still
be turned back on in the room. In this build it replays frames on both PCs at
once, which shows up as stutter on anything but a very good connection.

**Logs.** Started through `ThrillKill.ps1`, every session writes
`build-release\logs\session-<date>-<time>.log` (network, input delay,
stalls) and a `-stdout.log` beside it. The newest 10 sessions are kept.
Include them when reporting a netplay problem.

Over the plain internet without a VPN, the host must forward UDP port 7777 on
the router to the host PC.

LAN / Direct IP rooms hold two players. Three or four players online need an
online lobby server, which this build does not configure. Four players on one
PC work through the multitap (see "Up to four players").

## Saves

Memory cards are standard 128 KB raw images (`.mcd`), readable by emulators.
By default they are stored in `saves\` beside the game executable; pass
`--memcard-dir <folder>` to keep them elsewhere.

## Options

Runtime command-line options (pass through `ThrillKill.ps1`):

| Option | Effect |
| --- | --- |
| `--no-launcher` | skip the launcher |
| `--disc <cue>` | disc image |
| `--memcard-dir <dir>` | memory card folder |
| `--renderer software\|opengl\|vulkan` | renderer |
| `--headless` | no window and no presenter (cannot be combined with the capture options) |
| `--capture-out <dir> --capture-every N --exit-at-frame N` | unattended run in a hidden window: write frames as PNG (`--capture-format ppm` for PPM) and exit |
| `--capture-wav <file>` | record the audio output |
| `--input-script <file>` | scripted input: lines of `<frame> [N:]BUTTON+BUTTON` (`N` = player 1-4, default 1), `-` releases |

`scripts\playthrough.ps1 -Out work\run1 -Frames 6000 [-InputScript <file>] [-Wav]`
wraps the capture options for debugging runs and leaves
`psx_last_run_report.json` (dispatch misses, interpreted code, CD reads) in
the output folder.

Volume, internal resolution, filtering and similar settings live in the
launcher and persist in `settings.toml` beside the executable.

### Unlock Everything (cheat)

Turn on **Unlock Everything** in the launcher's mods page (group Cheats). It
unlocks every fighter, including the hidden Marukka, Judas and Cain (11 in
all), every arena, and every ending, as if each secret had been earned.

**Online matches always have everything unlocked**, for both players, whether
or not either of you turned the cheat on.

The game saves its unlocks to the memory card along with its options, so
anything unlocked while the cheat is on stays unlocked in that save after you
turn it off. Use a separate memory card folder (`--memcard-dir`) if you want
to keep an untouched save.

### Clean Audio

The original console mix clips when the fight music and the hits play at the
same time, which crackles. Turn on **Clean Audio** in the launcher's mods page
(group Audio) to mix with headroom instead: the loudest moments are turned
down smoothly for a fraction of a second rather than chopped off. Its
**Sound effects** option picks **Sharper** (default: keeps the treble the
console's filter softens, so voices and hits are clearer, with a little more
hiss) or **Original filter** (only removes the clipping). It is off by
default. Turn it off for the exact original console sound. It changes only
what you hear, not the game, so saves and online play are unaffected.

### Widescreen and ultrawide

Turn on **Widescreen / Ultrawide** in the launcher's mods page (group
Display, marked experimental) and pick an aspect: `16:9`, `21:9` (default),
`32:9`, or `fit` (follows the window shape). Fights are rendered with a wider
field of view, not stretched. The warning screen, menus, character select and
movies stay 4:3 with side bars. At 32:9 the edges of some arenas fade to
black, because the game never built scenery that far out. With the mod off
the game renders exactly as the original (checked frame by frame).

<p align="center">
  <img src="docs/images/widescreen.png" alt="The same moment of a four-player fight shown in turn at 4:3, 16:9, 21:9 and 32:9" width="100%">
</p>
<p align="center"><sub>The same moment of a 4-player fight, cycling through 4:3 (original), 16:9, 21:9 and 32:9.</sub></p>

## Contributing

- Never commit game data. The pre-commit hook (`scripts\install-hooks.ps1`)
  refuses disc images, executables, saves, dumps, anything under
  `generated\`/`disc\`/`build*\`/`work\`, and any file over 2 MB.
- Never edit `generated\`. Fix the seed list (`seeds\ghidra_funcs.txt`),
  `game.toml`, or the framework, then regenerate.
- Framework fixes go to the psxrecomp submodule on branch
  `feature/thrill-kill-support`; commit and push them there first, then
  commit the new submodule pointer here.

## Legal

Not affiliated with or endorsed by Virgin Interactive, Paradox Development,
Electronic Arts or Sony Interactive Entertainment. You must supply your own
legally obtained copy of the game. psxrecomp is licensed under PolyForm
Noncommercial 1.0.0 (see `psxrecomp\LICENSE` and `psxrecomp\PERMISSIONS.md`);
this project is noncommercial.
