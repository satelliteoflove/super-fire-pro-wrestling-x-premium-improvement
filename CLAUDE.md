# CLAUDE.md

Guidance for Claude Code when working in this repository.

## What this is

An improvement hack of *Super Fire Pro Wrestling X Premium* (Human, 1996, Super Famicom) to get rid of its slowdown in matches with four wrestlers. Asked for by SCD on RHDN after the Outlander SA-1 patch. Whatever is done has to work with the "Brian" English translation (`sfpwxp-brian.zip`, RHDN translation 3238), or come with a way for players to have both.

**Status: speed patch under way on the stock CPU (branch `feature/speed-patch`), no SA-1.** Chris asked for the most that can be had without the chip, ideally four wrestlers at full speed with Shadows on. `docs/slowdown-investigation.html` has the measurements from before the patch, where the time went and the options. The patch is `src/speed.asm`; `progress/` is a phone-sized progress page served on port 8100 (systemd user unit `sfpwx-progress`), fed by `tools/progress.py`.

- The trigger is the Option screen's Shadows setting. On, a four-man match ran at about three-quarters speed with long stretches at half. Auto (the default) turns shadows off for four wrestlers and still stuttered. Singles never drops a frame.
- The rule for the patch: the game's output must not change. Every fast routine either produces what the original would have (sprite table, size bits, shadow tables, all of low RAM bar named scratch) or hands the work to the original. The one stated exception is the vblank tile upload, which skips pieces no sprite uses; video memory then differs from the original's in tiles that are never shown.
- What is rewritten so far: the sprite routines for a wrestler alone (`$C1:18E7`), two in a hold (`$C1:1CB8`), the same two outside the ring (`$C1:1A47`, `$C1:23C3`) and the referee (`$C1:3794`), the object list's sort (`$C1:17E1`), the shadow table loop (`$C5:6AAD`), size-bit packing (`$80:DCFC`), the vblank tile upload (`$C1:3914` and `$C1:3AC7`), plus two shortcuts: a wrestler's sprites are left alone when nothing about them changed since the pass before, and a wrestler whose pose's box (`tools/boxes.py`) is wholly on screen and on one side of the ropes' priority test is drawn by a short loop that does no per-sprite tests (`BoxCheck`, `PlainLoop`).
- Where it stands (v17, ten-minute CPU matches): four wrestlers with Shadows on run at 99.9% of full speed (the original: 75% battle royal, 81% tag), a dropped frame every 12 to 18 seconds; Shadows Auto and singles at 100.0%. `docs/speed-patch-results.html` has the numbers, how it was checked, and why the rest (game logic, vblank uploads) isn't going away on the stock CPU. Later additions: a lone wrestler wholly off the screen's side is drawn from his last sprite on (`!FarA`), and the first figure's tile list is built by unrolled code (`UploadUnrolled`).
- Free space left: about 160 bytes at `$C1:7F5D`, 99 at `$C1:FF9D`, 860 at `$C5:55EB`; `$D5:C220` is full. The same source assembles onto the Japanese ROM (`tools/build.py --rom ... --out build/sfpwxp-fast-jp.sfc`); only the header checksum differs from the English build.
- Chris has called 99.9% done (2026-11-28); what is left is the release. His plan for this one: a 0.9 test release first (GitHub repository with the patch as a downloadable release, then a post in RHDN's "Personal Projects" forum asking SCD and others to test it), and 1.0 on RHDN with a news post only after feedback. He doesn't know this game well and has no flash cart or FPGA, and both texts say so. The repository is public at https://github.com/satelliteoflove/super-fire-pro-wrestling-x-premium-improvement (only `main` is pushed), and v0.9 is published there as a pre-release with the BPS and `readme.txt` attached (2026-11-28). Chris posted the request for testers in RHDN's "Personal Projects" forum himself (the text, with his edits, is in `docs/release/rhdn.md`; the forum takes BBCode, not Markdown). **The project is on hold from 2026-11-28 until testers report back.** When they do: look into anything reported (he expects brief, specific spots of slowdown to be the likeliest complaint), then 1.0 means `tools/release.sh 1.0`, the version and history lines in `docs/release/readme.txt`, the test-release wording taken out of that readme and `README.md`, a GitHub release that isn't a pre-release, and the RHDN hack page text and news post (not written yet). The readme's and README's "I set the goals and decided where to stop" should become "I set the goals and made final decisions as needed", his wording from the forum post. Pushing still needs his say-so each time. Applying the speed patch to the Japanese ROM and then the translation's IPS gives the same ROM as building on the translated one, apart from the four checksum bytes in the header (the translation leaves the header checksum wrong anyway: it says `$0242`, the bytes add up to `$6B7E`). Chris decided the release is one BPS against the Japanese ROM, so it doesn't depend on any one version of the translation; players wanting English apply it first and the translation's IPS second (`docs/release/readme.txt` is the draft readme, in his voice, for him to edit). Flips applies the BPS from `tools/bps.py` and gets the built ROM, and refuses the translated ROM.

## The ROMs

`Super Fire Pro Wrestling X Premium (Japan).sfc` is the unmodified original (4 MB, HiROM, FastROM, CRC32 `82DE1380`). It is copyrighted: git-ignored, never committed or uploaded. Never modify it in place; everything built goes to `build/`.

    python3 tools/ips.py apply "Super Fire Pro Wrestling X Premium (Japan).sfc" build/translation/sfpwxp-brian.ips build/sfpwxp-en.sfc

(unzip `sfpwxp-brian.zip` into `build/translation/` first; the zip is not in the repository and is git-ignored, since it is someone else's patch. It was taken out of the history on 2026-11-28 before the repository went to GitHub. Download it from RHDN, translation 3238). HiROM: file offset `N` is address `$C0:0000 + N`; banks `$80`-`$BF` from `$8000` up mirror the same data and the engine runs from them.

## Commands

    python3 tools/build.py                 # build/sfpwxp-fast-en.sfc from build/sfpwxp-en.sfc with asar (checks the bytes it hooks first)
    python3 tools/equiv.py br --shadows on --frames 5000    # checking ROM: fast routine, then the original, on the same input; compares memory
    tools/campaign.sh v11 30000            # the same over eight kinds of match at once (about 25 minutes)
    tools/bench.sh NAME build/ROM.sfc PREFIX br_on tag_on br_auto tag_auto 1v1_on    # ten-minute matches, results into progress/data/runs.jsonl
    python3 tools/progress.py note step "..."               # journal line for the progress page (also: status --phase --doing --next --done)

    # a CPU-only match typed in from the title screen, every pass of the game loop recorded
    python3 tools/scenario.py build/sfpwxp-en.sfc br --shadows on --frames 36000 --lua tools/load.lua --out build/m_br_on
    python3 tools/load.py build/m_br_on/load.csv --hist
    python3 tools/load.py build/m_br_on/load.csv --whatif draw=0.5,shadow=0.5,pack=0.5
    # other --lua files: tools/spans.lua (clocks per call of chosen routines), tools/same.lua (how often a wrestler's
    # drawing repeats), tools/tiles.lua (does a skipped tile upload ever show), tools/gaps.lua, tools/rw.lua,
    # tools/vram.lua (are the tiles a sprite shows really in video memory), tools/lateprof.lua (exact profile of
    # late passes and on-time passes apart), tools/anat.lua (what each pass did, by counts of the patch's labels)
    python3 tools/boxtest.py build/sfpwxp-en.sfc             # the box rule against the original's arithmetic, offline

    python3 tools/coretest.py build/sfpwxp-en.sfc br --shadows on --core bsnes     # speed in bsnes / snes9x (libretro), by the game's own pass counter
    # the same counter in Mesen, to compare like with like: add --lua tools/passcount.lua to a tools/scenario.py run
    python3 tools/readme_chart.py          # docs/img/pass-times-{light,dark}.svg, the README's chart, from progress/data/runs.jsonl (rerun after a new benchmark)
    tools/release.sh 0.9                   # build/release/: the BPS against the Japanese ROM, docs/release/readme.txt, and a zip of the two
    python3 tools/bps.py info build/release/*.bps            # tools/bps.py also has create and apply
    python3 tools/nav.py build/sfpwxp-en.sfc --load STATE down down start   # step through menus, a screenshot per press
    python3 tools/run.py ROM --load STATE --frames 480 --lua tools/prof.lua --out build/prof    # exact profile, ~3 s a frame
    python3 tools/prof.py report build/prof/prof.txt
    python3 tools/summarize.py && python3 tools/report.py                # rebuild the investigation page

`tools/run.py` is the harness under all of it (Mesen 2, `mesen2 --testRunner`, no window): scripted input, screenshots, savestates, extra Lua files with `on_frame` / `on_end` hooks. Savestates don't carry between different ROMs.

## Things that cost time once

- A run is reproducible only if the input is the same to the frame. The game stirs its random numbers while it waits for vblank, so a ten-frame change in the menus gives a different match. Compare statistics across runs, not frames, unless the inputs are identical.
- On the main menu, pressing Down on the last entry wraps to the top and the next press is dropped. `tools/scenario.py` only goes up from Option.
- A pass ends where the game clears `$C1` (`$80:D1CF`), not where it calls the wait routine (`$80:D19E`): the sprite table's size bits are packed in between, and a pass that ends during that has missed the vblank.
- Code called at the end of a pass through `$85:C1AD` runs in the vblank handler, not in the pass: `$80:D794` puts the rest of the calling routine off until vblank.
- The sprite routines use the stack pointer as a spare register with NMI switched off (`$4200` = 0). Anything hooked in there has no stack.
- Mesen's master clock, read from Lua, is a signed 32-bit number and wraps every 200 seconds of console time. Take differences and add 2^32 to a negative one.
- The patch keeps its notes on what it drew last pass in the two unused bytes after each staged size word (`$03A0 + 4n`); `tools/gaps.lua` showed nothing in the game reads or writes them. `tools/equiv.lua` leaves them out of its compare and its restore.
- In the sprite code, `$82`-`$83` are used by the tile upload arithmetic. Scratch that looks free in one routine may not be in the next; check `src/speed.asm` for every use before taking a direct page byte.
- The checking ROM's compare has to set aside calls an interrupt landed in: the NMI, and the timer IRQ too.
- Free space the patch uses (checked blank by `tools/build.py`): `$C1:6F03`-`$7FFF` (sprite routines; nearly full in the checking build), `$C1:E4D6`-`$FFFF` (shadows, referee, edge sprites), `$C5:44F4` (5,207 bytes: packing, and the bit table below), `$C5:33DB` (3,745 bytes: vblank upload, nearly full), `$D5:C220` (15,840 bytes: the poses' boxes, full). The object loop's hooks are `JSR`s, so what they call has to start in bank `$C1`; the short loops are in `$C5` and are reached and left with `JML` (the data bank stays `$81`).
- `tools/build.py` writes `build/layerorder.asm` from the ROM before assembling: a bit per pose saying its sprite list is already in layer order, which lets the hold routine go through it once. 13,030 of 13,808 poses are.
- A wrestler's pose (`$B0,X`) only changes on a pass that also gives him a tile upload list (`$C1:1636`, `$C1:0766`). His graphics bases (`$C6`-`$D7,X`, set by `$C1:0B1E`) can change without one, and kind 7's graphics are in RAM (`$7E:8000` up), not ROM.
- Bank `$7F` is in use by the game, all of it. The spare RAM the patch has is the gap bytes and nothing else so far.
- `tools/campaign.sh TAG [frames]` runs the checking ROM over eight kinds of match at once; do it for every build before trusting it. It builds from the source as it is when it starts, unless `build/sfpwxp-test-TAG.sfc` is already there: put one there first if the source is going to be edited while a benchmark ahead of it in the queue runs.
- A pose has one tile list and three offset lists (the wrestler's build picks one, `$AC,X` = 0, `$22`, `$44`); no pose has more than 16 sprites. Outside the ring a hold gets `$3000` on layer 0 and the ropes' test between `$3000` and `$2000` on layers 1 and 2; one figure gets `$3000`/`$2000`/`$1000` by layer and no test.
- The ropes' test hardly ever splits a wrestler (about 1 redraw in 100), so the emulator check sees few such cases. `tools/boxtest.py` is what covers the rule's edges; run it after any change to `BoxCheck` or `tools/boxes.py`. `tools/unused.lua` is too slow to finish as written (it asks for the CPU state on every RAM access).
- The first bsnes / Snes9x runs of v17 were made without `--shadows on` and so on Auto (the tool's default then), and were written up as Shadows on. A side check caught it on 2026-11-28; `tools/coretest.py` now refuses to run without `--shadows` and prints it. Rerun with Shadows on, whole ten minutes by the game's pass counter (`$7E:0162`), battle royal: original 75.2% Mesen, 79.4% bsnes, 73.9% Snes9x; v17 99.6% in all three (the 0.4% is mostly the 53-vblank pause when the match ends, which the original has too and `tools/load.py` leaves out). Tag: original 80.6 / 86.6 / 81.9, v17 99.9 / 99.6 / 99.9. The Japanese ROM: original 77.8 / 75.8 / 75.6, release build 99.6 in bsnes and Snes9x. Mesen's two ways of counting (pass counter, and `tools/load.lua`'s timing) agree to within two passes in 26,856. When writing a figure down, say which setting and which emulator it came from, and check the command that produced it.
- asar: a branch to a label more than 127 bytes off fails at build time, and macro-local labels show up in the symbol file as `:macro_N_name`.
- Run long jobs in the background and wait for their notification; don't run more than about eight emulators at once or the exact profiler times out.
