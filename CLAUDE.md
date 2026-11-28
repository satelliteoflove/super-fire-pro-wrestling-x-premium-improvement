# CLAUDE.md

Guidance for Claude Code when working in this repository.

## What this is

An improvement hack of *Super Fire Pro Wrestling X Premium* (Human, 1996, Super Famicom) to get rid of its slowdown in matches with four wrestlers. Asked for by SCD on RHDN after the Outlander SA-1 patch. Whatever is done has to work with the "Brian" English translation (`sfpwxp-brian.zip`, RHDN translation 3238), or come with a way for players to have both.

**Status: investigation done, nothing patched.** Read `docs/slowdown-investigation.html` first; it has the measurements, where the time goes, the options and the open questions. The short version:

- The trigger is the Option screen's Shadows setting. On, a four-man match runs at about three-quarters speed with long stretches at half. Auto (the default) turns shadows off for four wrestlers and still stutters. Singles never drops a frame.
- More than half of a four-man pass is one routine, the sprite table builder at `$C1:0BF5`. Shadows are window tables built at `$C5:6A1D`.
- The recommendation is to rewrite those routines for the S-CPU first and decide about an SA-1 only after measuring that. Chris has not decided yet.

## The ROMs

`Super Fire Pro Wrestling X Premium (Japan).sfc` is the unmodified original (4 MB, HiROM, FastROM, CRC32 `82DE1380`). It is copyrighted: git-ignored, never committed or uploaded. Never modify it in place; everything built goes to `build/`.

    python3 tools/ips.py apply "Super Fire Pro Wrestling X Premium (Japan).sfc" build/translation/sfpwxp-brian.ips build/sfpwxp-en.sfc

(unzip `sfpwxp-brian.zip` into `build/translation/` first). HiROM: file offset `N` is address `$C0:0000 + N`; banks `$80`-`$BF` from `$8000` up mirror the same data and the engine runs from them.

## Commands

    # a CPU-only match typed in from the title screen, every pass of the game loop recorded
    python3 tools/scenario.py build/sfpwxp-en.sfc br --shadows on --frames 36000 --lua tools/load.lua --out build/m_br_on
    python3 tools/load.py build/m_br_on/load.csv --hist
    python3 tools/load.py build/m_br_on/load.csv --whatif draw=0.5,shadow=0.5,pack=0.5

    python3 tools/coretest.py build/sfpwxp-en.sfc br --core bsnes       # speed in bsnes / snes9x (libretro)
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
