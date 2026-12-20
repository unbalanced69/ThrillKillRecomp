# AGENTS.md — working on Thrill Kill Recompiled

Instructions for coding agents (and humans) working in this repository. Read
this before changing anything. `README.md` is the player/builder guide.

## What this is

A native Windows build of *Thrill Kill* (PlayStation, USA, SLUS-00752), made
by statically recompiling the game's MIPS code to C with
[psxrecomp](https://github.com/RetroPortingToolKit/psxrecomp) (scaffold-style
framework, formerly `mstan/psxrecomp`; PolyForm Noncommercial 1.0.0) and
linking it against the framework's hardware runtime. It is not an emulator.

## Hard rules

1. **No game data in git, ever.** No disc images, extracted executables or
   overlays, BIOS dumps, generated C, overlay caches/captures, screenshots,
   audio or RAM dumps. `.gitignore` and the pre-commit hook
   (`scripts/hooks/pre-commit`, installed by `scripts/install-hooks.ps1`)
   enforce this by path, extension, size (>2 MB) and content. Never bypass it.
   One owner-approved exception (2026-12-06): README showcase pictures in
   `docs/images/` (currently `widescreen.png`, an animated PNG of four
   1280x360 slides, each under the 2 MB limit). Nothing else.
2. **Never hand-edit `generated/`** (or the overlay cache). Fix the seed list,
   `game.toml`, the recompiler or the runtime, then regenerate.
3. **Framework fixes go in the framework**, on branch
   `feature/thrill-kill-support` of the `psxrecomp/` submodule (branched from
   `feature/hooters-road-trip-support`). Commit and push the framework first,
   then commit the new submodule pointer here. Small, focused commits.
4. **Cap build parallelism.** About one job per 4 GB of RAM (`-j7` on the
   31 GB dev machine; scripts read `JOBS`). A compiler dying with no message
   means out of memory. After every build, check no `clang`/`ninja`/`cmake`
   processes are left running.
5. **Ask the owner before** committing, pushing, creating remotes, or anything
   else hard to undo.

`psxrecomp/CLAUDE.md` describes upstream's internal process (oracle tooling,
maintainer paths). Treat it as background on the framework's design.

## The disc

| File | What |
| --- | --- |
| `SLUS_007.52` | boot program (SYSTEM.CNF BOOT). PS-X EXE, load 0x801A0000, entry 0x801B1F34, 0x47000 bytes. Shows the warning screen, then starts GAME.EXE. Recompiled at build time (`game.toml [game]`). |
| `GAME.EXE` | main game. PS-X EXE, load 0x80010000, entry 0x800665E0, 0x8F800 bytes. Loaded at run time; compiled ahead of time into `build-release/cache/` by `setup.ps1` (extract_generic + compile_overlays). Its C is one 94 MB file, so setup passes `--release-object-cache work/aot/objects` to split it into ~400 units compiled on all build jobs (about 2 minutes instead of 10; objects kept for the next build, keyed by clang.exe's hash). A 9000-frame scripted fight gave the same frames as the one-unit DLL. |
| `PSXDATA/KILLS/<char>/K*.BIN` | 11 kill-move code overlays (word 0 = id, then code or a jump table; targets around 0x800EE000-0x800EF800). Interpreted today. |
| `PSXDATA/...` | models (`.DTA`), animation (`.ROT`), cameras (`.TOD`), sound banks (`.VB/.VH`), FMV (`.STR`), stills (`.PSX`). 13 CD-DA music tracks. |

## Layout

| Path | What |
| --- | --- |
| `psxrecomp/` | framework submodule |
| `recomp-ui/` | launcher UI submodule |
| `game.toml` | game config (serial, boot EXE, addresses, disc digests) |
| `seeds/ghidra_funcs.txt` | function seeds for SLUS_007.52 (505 from the JAL scan) |
| `scripts/setup.ps1` | one command: emitters, verify disc, extract, generate, build, AOT GAME.EXE |
| `scripts/extract_disc.py` | ISO9660 walker: boot EXE, every PS-X EXE, `--extra` patterns |
| `scripts/playthrough.ps1` | unattended scripted run with captures and run report |
| `scripts/hooks/pre-commit` | blocks game data |
| `ThrillKill.ps1` | launcher wrapper |
| `disc/`, `generated/`, `build-*/`, `work/` | local only, gitignored |
| `work/NOTES.md` | running notes (local) |

## Widescreen

- Mod package `mods/preloaded/packages/tk.enhancement.widescreen/` (option
  `aspect`), trusted plugin `src/tk_widescreen.c` (linked through
  `EXTRAS_SOURCES` in `CMakeLists.txt`). It sets the runtime's fixed or
  adaptive display aspect.
- `game.toml [widescreen] gte_game_mode = true`: only frames that project
  through the GTE widen, so 2D screens stay 4:3.
- `game.toml [widescreen.cull] branch_keep_sites`: GAME.EXE's three triangle
  renderers (0x80076954, 0x80076C7C, 0x800784A0) reject a polygon whose three
  vertices are all past +-W/2 (`(SX << 16)` against `W << 15`, W from
  0x8009F7A8), in a main loop and a tail, left and right: 12 branches. The
  branches are not taken while widened. Each polygon owns a preallocated
  packet, so keeping off-screen ones cannot overflow a list.
- Changing cull sites changes the overlay-cache identity: rerun `setup.ps1`
  (it regenerates and recompiles GAME.EXE into a new cache folder).
- Check: capture with `playthrough.ps1 -CaptureSize 1120x480` (21:9) or
  `1706x480` (32:9) with the mod enabled in `build-release\mods\state.toml`.
  With the mod off, frames must be byte-identical to an earlier run at the
  same `-CaptureSize`. Reset `state.toml` afterwards.

## Unlock Everything cheat

- Mod package `mods/preloaded/packages/tk.cheat.unlock-all/`, VBlank plugin
  `src/tk_unlock_all.c` (in `EXTRAS_SOURCES`). Each frame it ORs bits into
  the progress record at the end of SLUS_007.52's image: fighters
  `0x801E6DFE |= 0x07FF` (bits 8-10 = the three hidden fighters; bit 8
  alone puts Cain one LEFT from Tormentor at character select), arenas
  `0x801E6E00 |= 0xFFFF`, endings `0x801E6E02 |= 0xFFFF`. It waits until the
  starting eight fighters are set (`& 0xFF == 0xFF`).
- This disc is the leaked "Final Beta" build: these are the published Final
  Beta codebreaker addresses, checked live (default record `0x00FF 0x00FF
  0x0000`). Codes for the other builds (`0x801E51CE`, `0x801E6D20`) do not
  apply.
- Online, every match is unlocked for both players: netplay clears the mod
  plan, so `src/tk_unlock_all.c` also registers the same callback with
  `psx_game_register_netplay_vblank` (framework, `feature/thrill-kill-support`):
  a game-owned hook on guest VBlank that runs only in netplay sessions, on
  both peers at the same guest instant. Offline it never runs;
  `PSX_GAME_FILTER_OFFLINE_PROBE=1` forces it on to test it offline.
- Every netplay room says so under the players table, for host and guests:
  `psx_game_register_netplay_lobby_note` (framework) ->
  `recomp_launcher_set_lobby_note` (recomp-ui, `RECOMP_LAUNCHER_HAS_LOBBY_NOTE`,
  branch `feature/title-footer-toggle`), drawn in the accent colour after the
  seat table. Text set in `src/tk_unlock_all.c`.
- Check: `work/cycle_chars.txt`-style run (Versus, P1 LEFT x14 at character
  select): 11 fighters with the cheat, 8 without. The first LEFT (frame 3660)
  shows Marukka when unlocked, Cleetus when not. Online check: the
  `nettest`-style two-peer run with P1 on that script (no `3:` lines) and P2
  pressing X at 2500: Marukka at 3660, peers' frames and `live dig` equal. Arena select: 10 DOWN
  presses wrap to the first arena with the cheat, land on the second
  without (one arena locked).

## Clean Audio

- Mod package `mods/preloaded/packages/tk.enhancement.clean-audio/` (option
  `effects` = `sharper` | `original`), activation plugin
  `src/tk_clean_audio.c` (in `EXTRAS_SOURCES`), calling the framework's
  `psx_mod_set_audio_output_enhance(headroom, cubic)`
  (`spu_set_output_enhance` in `psxrecomp/runtime/src/spu.c`).
- Why: the SPU sums CD music, voices and reverb on a 16-bit bus that
  saturates before main volume. Over a 4-fighter match
  (`work/fight_audio.txt`, 10800 frames, from 105 s) about 15,000 samples
  per channel sat at +-32765 in 1,600+ flat-topped runs.
- headroom: the bus stays 32-bit through main volume, then a stereo-linked
  look-ahead limiter (64 samples, 0.5 ms attack, 0.2 s release, ceiling
  30000). The bus reaches about twice full scale on the loudest hits.
  cubic: Catmull-Rom over the same four decoded samples the Gaussian reads,
  for the dry output only.
- Output-only by design: capture buffers, reverb send and work area, pitch
  modulation and IRQs keep the hardware samples. The float shadow
  ("Enhanced audio") is skipped while either stage is on.
- Check: `playthrough.ps1 -Wav` on `work/fight_audio.txt` with
  `PSX_AUDIO_SHADOW=0`. Mod off: `audio.wav` byte-identical to an earlier
  run. Mod on: peak below 32767 (no flat tops), captured frames identical to
  the mod-off run.

## Memory card and endings

- Title menu: Arcade, Versus, Team, Practice, Options (`0x801E7024` = 2-6).
  Options: Controller Config, Memory Card (Auto Save Setup, Load Game Data,
  Save Game Data, slots 1-A to 1-D with the multitap), Audio Setup, Other,
  Character Movies (the 10 endings), Records, Credits.
- Check (save round trip): `--memcard-dir` on an empty folder, debug-server
  `write_ram 0x801E6DFF = 01`, Options > Memory Card > Save Game Data > 1-A:
  "Save Successful", card directory gains `BASLUS-00752TK...`. Restart on
  that folder: "Previous Game Data Retrieved", record reads `0x01FF`, Versus
  LEFT shows Cain (Cleetus on a default record).
- Check (endings): set `0x801E6E02`/`03` = FF, Options > Character Movies:
  all 10 listed UNLOCKED; each plays moving video and START returns to the
  list. Run report clean (no unknown dispatch, no silent CD reads).

## Four players (multitap)

- `game.toml`: `[game] players = 4`, `[controller] multitap = true`,
  `multitap_port = 1`. `CMakeLists.txt`: `MAX_PLAYERS 5` (one SCPH-1070 in
  Port 1 = seats 1-4, plus the Port 2 pad). The runtime arms the tap once
  GAME.EXE runs (three or more offline seats).
- `[controller] lock_mode = true` with `default_mode = "digital"`,
  `multitap_analog = false`. The launcher arms DualShock-on-tap
  (`multitap_analog`) by default, and with it the fight ignores the pad
  while menus still respond. The lock forces it off whatever `settings.toml`
  says. Confirmed by the owner with a real gamepad (2026-12-05). Check:
  `work/fight_input2.txt` (RIGHT and SQUARE held from 6000)
  against `work/menu1.txt`: frames must differ from 6300 on.
- Input scripts drive any seat: `3600 3:CROSS`. Seats 3+ are framework
  support on `feature/thrill-kill-support` (`psx_capture_input_seat`).
- `work/menu_vs4.txt`-style path to a 4-human fight: title -> DOWN (Versus)
  -> X; character select is up by about frame 3450; seats 2-4 press X to join,
  each moves to a different fighter, all confirm; X through arena select. A
  4-fighter Versus match runs by frame 6300.

## Netplay (LAN / Direct IP)

- `CMakeLists.txt`: `PSX_NETPLAY ON`, `RNET_ENABLE_ICE OFF` (ICE serves only
  online lobbies and fetches libjuice), `ENABLE_NETPLAY_IF_PRESENT`. No
  `NETPLAY_LOBBY_URL`. Launcher LAN rooms seat two (recomp-ui
  `recomp_netplay_host.c`).
- The runtime refuses every netplay start until the title registers a host
  profile catalog: `src/tk_netplay.c` (`thrillkill-x64`, revision 1, x64,
  both backends, observers allowed). Raise the revision and the qualification
  digest when the determinism evidence is redone for a changed setup.
- Peers must run byte-identical executables. The framework now links MinGW
  builds with `--no-insert-timestamp` (MSVC `/Brepro`); two relinks hash the
  same, and the exe embeds no local paths.
- Check on one PC: two instances, `--netplay --net-slot 0|1 --net-bind
  127.0.0.1:7777|7778 --net-peer 127.0.0.1:7778|7777` plus capture options.
  Frames and the `rb live dig` lines in stderr must match between the peers.
  During netplay, GAME.EXE runs interpreted (`overlays=interpreted`).
- The owner confirmed online play works (2026-12-05).

### Netplay smoothness

- New launcher rooms start in **delay-sync**, not rollback:
  `src/tk_netplay.c` calls `psx_mod_netplay_set_default_rollback(0)`
  (framework API on `feature/thrill-kill-support`, wired to the launcher's
  `create_default_rollback` hook and the engine-side mode). The host can still
  untick "Disable Rollback"; the guest follows the host.
- Why: during netplay GAME.EXE runs interpreted, and a rollback here is an
  episode both peers enter together (`rb episode` / `rb replay 2688..2712`),
  a joint pause while up to ~24 frames replay. Rollback auto-delay also
  retunes D in the first minute (`auto delay 5 -> 8 -> 11 -> 10`). Measured
  with the relay below at 30 +- 10 ms one way and busy random inputs, 6000
  frames unpaced: rollback 76 s (3 episodes, 3 delay changes), delay-sync D=8
  67 s (no replays, no changes), frames and digests identical.
- Delay-sync auto D (launcher, Manual Input Delay off) is
  `ceil(RTT_ms * 60 / 1000) + 3`. Too low stalls; too high adds input lag.
- Logs: `ThrillKill.ps1` saves each session's stderr (netplay, `rbe:` lines)
  and stdout to `build-release\logs\session-*.log`, keeping 10 sessions
  (`TK_NO_LOG=1` turns it off). Running the exe directly saves nothing.
- Check under lag on one PC: a UDP relay that delays each direction and
  forwards from the port the receiver sends to (Windows needs
  `SIO_UDP_CONNRESET` off), peers' `--net-peer` pointed at the relay,
  `PSX_NET_MODE=rollback|delay`, `PSX_NET_DELAY=N`. Compare `live dig`
  lines and PNGs between peers; count `rb episode`, `delay committed`.
  `--hidden-window` without capture options runs paced. Release builds compile
  out `PSX_NET_TEST_INPUT_SEED` (`PSX_NO_DEBUG_TOOLS`).

### Start in Versus (host option)

- `src/tk_auto_versus.c` (in `EXTRAS_SOURCES`) registers a host-only room
  choice, "Start in: Title screen | Versus", with
  `psx_game_register_netplay_start_options` (framework,
  `feature/thrill-kill-support`). The launcher shows it as the room's
  session selector in Lobby Settings, disabled for guests.
  `PSX_NETPLAY_START_OPTION=1` sets it for a `--netplay` command-line host.
- With Versus picked, a `psx_game_register_netplay_local_pad` callback ORs
  presses onto the host's own pad before it is staged. Peers receive it as
  ordinary input, so there is nothing extra to sync and the guest needs no
  setting. It reads the screen from RAM (SLUS_007.52 globals), not the clock:
  `0x801E6D24` mode (0 warning/FMV: CROSS+SQUARE+START; 7 memory card:
  CROSS; 2 "Load Game Data / Game Data Not Found" (blank card, after the
  first title press): CROSS; 1 title: DOWN/UP until `0x801E7024` = 3 (2 Arcade, 3 Versus,
  4 Team), then CROSS; 3 with `0x801E6D28` = 2: character select, stop).
  Mode 3 also shows during loading with another second word, and
  `0x801EA94A` holds the title index one press late: neither may be used.
  Other modes wait. Each press is held 6 ticks, then 45 ticks pass before the
  next look (input delay up to 12 plus the menu's reaction). It gives up 7200
  ticks after (re)arming.
- After a match it re-arms: at character select it keeps watching. Mode
  `0x1D` (a short transition into or out of arena selection) followed by 600
  ticks of mode 3 (arena selection, loading and the fight all show mode 3)
  marks a fight; character select (3/2) clears it. The next title menu (mode
  1 with `0x801E7024` in 2-6) after a fight is driven to Versus again. Pause >
  Quit > Yes goes mode 0 (boot screen) -> title with Arcade selected; the
  driver then reached Versus character select (`work/vs_quit.txt`, frame
  8818). Back from character select stays on the title (`work/vs_back.txt`;
  the attract demo that starts after ~1700 idle frames does not count as a
  fight). Not reproduced: a match that ends by a kill and the rematch
  question, because scripted fights never finished (holding P1's kill meter
  `0x800DB7AC` at 100, the published Final Beta code, plus hits and chords
  did not end a 1v1). The rematch "No" path is assumed to land on the title
  menu, as the owner described.
- The host's launcher checkbox (below) also turns it on online: the netplay
  hook drives when seat 0 has the room option at Versus OR
  `psx_game_launcher_toggle()` set. Seats other than 0 never drive, whatever
  their checkbox says (their presses would reach the host's game too).
  Check: two-peer run with `title_toggle = true` (both peers read the same
  `build-release\settings.toml`) and no `PSX_NETPLAY_START_OPTION`: Versus
  character select by frame 1500 on both, frames equal (`work/av5-p*`).
- Check: two-peer loopback run with empty input scripts and
  `PSX_NETPLAY_START_OPTION=1` on slot 0 only: Versus character select by
  frame 2400 in delay D=4, D=12 and rollback, frames and `live dig` equal
  between peers. With the option at 0 the run stays on the warning screen.

### Start in Versus (offline launcher checkbox)

- The same driver runs offline from a launcher footer checkbox, "Start in
  Versus", drawn beside "Skip launcher on boot". The game registers it with
  `psx_game_register_launcher_toggle` and reads it with
  `psx_game_launcher_toggle()`; it is saved as `settings.toml [launcher]
  title_toggle`. The presses come from a
  `psx_game_register_offline_local_pad` callback on P1's pad, which the
  runtime calls on both the real-pad path and the override path (capture
  runs, input scripts, debug-server `press`), never during netplay (online
  the netplay hook reads the same checkbox for the host).
- The checkbox itself is a general recomp-ui hook,
  `recomp_launcher_set_footer_toggle` (`RECOMP_LAUNCHER_HAS_FOOTER_TOGGLE`),
  on branch `feature/title-footer-toggle` of the `recomp-ui/` submodule.
- Check: `--no-launcher` capture runs with `title_toggle = true` in
  `build-release\settings.toml`, empty input script: Versus character
  select by frame 3000 with `saves\card1.mcd` copied to the memcard dir and
  with an empty memcard dir (that path visits mode 2). With it off, the run
  stays on the warning screen. Put `settings.toml` back afterwards.

## Releases (build kit)

- Releases are a **self-compile kit**, chosen by the owner (2026-12-09)
  because rule 1 forbids the framework's bundled model (committed
  `generated/` C, compiled game in the zip). The scaffold's
  `scripts/package_release.sh`, `scripts/package_prebuilt_release.sh` and
  `packaging/release.toml` are for that model and are not used.
- `scripts/package_kit.py` zips `git ls-files --recurse-submodules` (tracked
  files only, so nothing local can leak) plus `packaging/kit/` (`Build Thrill Kill.bat`,
  `START_HERE.txt`) and `kit-version.txt` (every pinned SHA).
  It refuses disc/card formats, the game's executable and overlay names,
  this repo's local-only folders and files over 16 MB (framework test
  fixtures under `psxrecomp/runtime/tests/` are allowed).
- Player path: `Build Thrill Kill.bat` -> `scripts/install.ps1` (finds or
  downloads the pinned cmake-clang-v1 into `toolchain\`, SHA-256 checked;
  file picker for the `.cue`) -> `scripts/setup.ps1`. No Git or bash
  needed: `setup.ps1` builds the recompiler by calling CMake itself. The
  build ends by
  running `scripts/make_play_folder.ps1` (copies the exe, `assets`, OpenBIOS,
  `game.toml`, `game_options.toml`, `mods/bundled`, `cache`,
  `overlay_toolchain`, licenses and `disc.cfg` into `ThrillKill/`; seeds but
  never overwrites `settings.toml`, `*.ini`, `mods/state.toml`, `saves/`),
  then making a "Thrill Kill.lnk" in the kit root (and, if the player agrees,
  on the desktop) pointing at `ThrillKill\Thrill_Kill.exe`, working folder
  `ThrillKill`: the exe finds `disc.cfg`, `game.toml`, `cache` and `saves`
  (game.toml `memcard_dir`) beside itself. Checked by copying the folder
  elsewhere: boots, GAME.EXE native (12 interpreted instructions in 4800
  frames), clean run report, cards written to its own `saves`. The folder
  holds disc-derived code: never ship it (gitignored, refused by the kit
  packager).
  Running the exe this way saves no session logs (`ThrillKill.ps1` does).
  When bumping the
  toolchain, update `$TcVersion`, `$TcUrl`, `$TcSha256`, `$TcSize`.
- `.github/workflows/release.yml`: a pushed tag `v<VERSION>` builds the kit on
  ubuntu and publishes a GitHub Release (notes from
  `packaging/kit/RELEASE_NOTES.md` plus generated notes). The tag must match
  `VERSION`. A manual run only uploads the kit as a workflow artifact.
- Every submodule commit must be pushed before tagging, or the runner's
  recursive checkout fails.
- Zip entry times have no time zone and unzip reads them as local time. The
  0.1.0-0.1.3 kits were stamped in UTC on the runner, so west of UTC every
  file unpacked hours in the future and CMake/Ninja looped on "Re-running
  CMake...". `package_kit.py` now stamps every entry 2000-01-01, and
  `install.ps1` first resets any future-dated file in the kit to now. Checked
  with the published 0.1.3 zip unpacked by `Expand-Archive` at UTC-6: 3943
  files reset, build done in 8 minutes, no re-run.
- Check: unzip a kit into a new folder and run `scripts\install.ps1 -Cue
  <cue> -NoPause` with `USERPROFILE` pointed at an empty folder and `PATH`
  without Git (forces the download). `setup.ps1` adds
  `C:\Program Files\Git` to `PATH` itself, so change that path in the kit's
  copy too, or Git is still found.
- Also build from a folder like `~~ Games\...` with the toolchain inside the
  kit. 0.1.5 and earlier ran `psxrecomp/tools/ci/build_emitters.sh`, which
  failed two ways: Git's bash does not turn `/e/...` into `E:/...` for CMake
  when the path has `/~` in it (reported from `E:\~~ QuiverLauncher`), and
  the busybox `bash` fallback has no arrays, so it could not run the script
  at all without Git.

## RecompLauncher

- `recomplauncher.json` (repo root, so the kit zip carries it at the top of
  its folder) follows https://github.com/elripalda/RecompLauncher
  `docs/ADD-SUPPORT.md` and `DEVELOPERS.md`. Validate it against
  `docs/recomplauncher.schema.json` there after every change.
- Input `game`: the `.cue` (the label names .cue, so `{input:game}` is the
  sheet, not the .bin), checked by `iso9660` SLUS_007.52 and `ids`
  SLUS-00752. No `dumps`: this "Final Beta" leak is not on Redump.
- `prepare`: `scripts/recomplauncher-prepare.cmd <cue>` ->
  `install.ps1 -RecompLauncher`: no window or questions, `progress` lines,
  no shortcuts, `wrong-input game ...` when the pick is not a .cue or
  `setup.ps1` exits 3 (its disc checks: cue, FILE line, data track, SHA-1s).
  `ThrillKill\recomplauncher-build.txt` (kit-version.txt + cue path, size,
  mtime) is removed before a build and written after it; when it matches and
  `ThrillKill\Thrill_Kill.exe` exists the step prints `progress 1 Already
  built` and exits 0 (the launcher reruns the step after every release).
  `done` lists both files. No `keeps_copy`: the game reads the disc while it
  plays, so Play passes it (`--disc {input:game}`).
- The build goes in `{install}` (kit folder: `toolchain\`, `build-*`,
  `generated\`, `disc\`, `ThrillKill\`), none of which the kit ships, so
  updates keep it. `saves` lists `ThrillKill\saves`, `settings.toml`,
  `keybinds.ini` and `{data}/keyboard-profiles` (recomp-ui's named keyboard
  profiles, moved there from `%APPDATA%` by `start.env`
  `RECOMP_UI_KEYBOARD_PROFILES_DIR`). The framework's caches under
  `%LOCALAPPDATA%` (`media_cache_root`, resident `cache_dir`) go to
  `{data}/cache/...` when `RECOMPLAUNCHER_DATA` is set. The Vulkan pipeline
  cache uses the SDL pref path only with `PSX_VK_PIPELINE_CACHE=1` (off).
- `psx_last_run_report.json` and `psx_freeze_heartbeat.json` are written to
  the working folder, which the launcher does not promise; with
  `RECOMPLAUNCHER_DATA` set they go to `{data}/logs` instead
  (`psx_diag_file_path`, framework). `folders.logs` names it.
- Check (2026-12-10): kit unzipped to a new folder, the `.cmd` run from
  another folder with the launcher's environment: progress lines, built in
  633 s, no shortcuts, second run `progress 1 Already built` in 0 s; a fake
  .cue and a non-.cue pick each end with `wrong-input game` and exit 3. The
  built exe started from `%USERPROFILE%` with `--disc <cue> --no-launcher`
  and from its own folder with no new arguments: identical frames, nothing
  new under `%LOCALAPPDATA%\psxrecomp`, reports in `{data}/logs` only for
  the launcher run.
- Settings on the launcher's page: "Start in Versus" (`launcher/title_toggle`
  in `ThrillKill\settings.toml`) and "Thrill Kill's own launcher" (Show it /
  Skip it = `--no-launcher`; it holds netplay, so Show is the default).
- No self-update exists to turn off: recomp-ui's toolchain update check
  (`toolchain_update_available`) is only wired for codegen hosts, and this
  runtime registers none.
- Release asset names carry the system and processor
  (`ThrillKill-<v>-windows-x64-kit.zip`): the launcher picks a download by
  those words. Windows only; the README says Linux/Proton is untested.

## Environment (Windows)

- Toolchain: RetroPorting `cmake-clang-v1` at `%USERPROFILE%\retcomm-toolchain`
  (clang 22, CMake, Ninja, Python 3.12, SDL3), `bin` first on `PATH`. Its
  Python is the one to use: `python3` on this machine is the Store stub.
- The game exe is a GUI-subsystem program: use `Start-Process -Wait`.
- `psxrecomp/tools/debug_client.py` needs its own folder on `sys.path`: run it
  with `python -E -s`, not `-I`.

## Debugging

```powershell
powershell -ExecutionPolicy Bypass -File scripts\playthrough.ps1 -Out work\run1 -Frames 6000 -InputScript work\menu.txt -Wav
```

A path into a fight: `600 CROSS+SQUARE` (warning screen), `1500 START`,
`2100 START`, then CROSS taps every 600 frames from 2700; a 4-fighter match
is running by frame 6000. Do not pass `--headless` with capture options (the
runtime refuses it; capture runs already use a hidden window).

Check `psx_last_run_report.json`: `unknown_dispatch_tail.total`,
`segment_misses.total`, `interp_unsupported`, `interp_detail.interpreter`
(`insns_run`: large means GAME.EXE is not using the native cache),
`cdrom.silent_reads`. Any unknown dispatch is fatal: fix it first.

Live inspection: enable the debug server for a run by writing
`build-release\mods\state.toml` with the `psx.integration.debug-server`
package/feature (format_version 2), then
`python -E -s psxrecomp\tools\debug_client.py <cmd> key=value` on port 4370
(`gcp_ring key=fn top=20`, `read_ram`, `wtrace_range`/`wtrace_dump`,
`cdrom_trace_dump`, `gpu_state`, `dispatch_stats`, `dirty_ram_stats per_pc=1`).
Put `state.toml` back to `format_version = 2` alone afterwards.
