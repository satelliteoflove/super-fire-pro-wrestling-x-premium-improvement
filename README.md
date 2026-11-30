# Super Fire Pro Wrestling X Premium: speed improvement patch

A patch for *Super Fire Pro Wrestling X Premium* (Human, 1996, Super Famicom) that gets rid of
nearly all of the slowdown in matches with four wrestlers. It doesn't add an SA-1 or any other
chip: the game runs on the hardware it always did, and the patch rewrites the code that draws
the wrestlers, their shadows and the referee so that it takes much less time.

It works with Brian's English translation.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/pass-times-dark.svg">
  <img src="docs/img/pass-times-light.svg" width="760" alt="Chart: the share of passes by how long they take, in a four-wrestler battle royal with Shadows on. The original's passes bunch up around 95% of a video frame and a third of them run past 100%. The patched game's are spread between 45% and 95%, and about one in 750 runs past 100%.">
</picture>

The game does its work in passes: it reads the controllers, moves the wrestlers and builds the
picture, and it has one video frame (a 60th of a second) to finish. A pass that takes longer
misses the frame, the old picture stays up for a second frame, and the game runs that much
slower. That's all the slowdown is. In the original's four-wrestler battle royal with Shadows
on, about a third of the passes missed. With the patch, about one in 750 does, and the usual
pass has a third of a frame to spare. The tag match looks much the same: 24% of its passes
missed before, and about one in 1,100 now.

**This is a test release (0.9).** I'm not familiar with this game, so I'm less likely to catch a
nuanced problem the patch might have created. If you've experienced the slowdowns, I'd like to
hear whether they're fixed for you and whether anything looks or plays differently than it
should. It also hasn't been run on real hardware, only in emulators. Please open an issue, or
reply in the thread on RHDN's "Personal Projects" forum.

## Getting the patch

The patch is on the [Releases](../../releases) page, as a BPS file with a readme. It applies to
the original Japanese ROM:

| | |
|---|---|
| File | `Super Fire Pro Wrestling X Premium (Japan).sfc`, no copier header |
| Size | 4,194,304 bytes |
| CRC32 | `82DE1380` |
| SHA-1 | `1D3B397CE08F88B6787DF63D1914BDAEB2C3999C` |

Apply it with Flips or [Rom Patcher JS](https://www.marcrobledo.com/RomPatcher.js/).

For English, apply this patch first, and then apply the IPS from
[Brian's translation](https://www.romhacking.net/translations/3238/) to the result. The order
matters because a BPS patch only applies to the exact ROM it was made for. The two patches don't
change any of the same bytes.

## What it does

Speed in a ten-minute match played by the computer against itself, as a share of full speed
(measured in Mesen 2, with the translation on):

| | Original | Patched |
|---|---|---|
| Battle royal, Shadows on | 75% | 99.9% |
| Tag match, Shadows on | 81% | 99.9% |
| Battle royal, Shadows on Auto | 96% | 100% |
| Tag match, Shadows on Auto | 98% | 100% |
| Singles match, Shadows on | 100% | 100% |

bsnes and Snes9x agree with Mesen. In the same battle royal with Shadows on, the original ran at
79% in bsnes and 74% in Snes9x (75% in Mesen), and the patched game ran at 99.6% in all three.
That figure counts the whole ten minutes, including a pause of about a second when the match
ends, which the original has too and the table above leaves out.

"Shadows" is a setting on the game's Option screen, and Auto is the default. With Shadows on, a
four-wrestler match still drops a frame every 12 to 18 seconds or so, where the original dropped
700 to 900 a minute. Getting rid of the last of it would have taken an added chip after all.

The game doesn't run any faster than it was meant to, and the picture is the same. The new code
was written to put exactly what the original would have put on screen. A test build runs each
new routine and then the original's on the same input and compares what they leave behind; over
eight kinds of match that was more than a million comparisons without a difference. None of the
code that decides what happens in a match was touched.

- [docs/speed-patch-results.html](docs/speed-patch-results.html): the numbers, what was
  rewritten, how it was checked, and why it stops at 99.9%.
- [docs/slowdown-investigation.html](docs/slowdown-investigation.html): the measurements from
  before the patch, and where the time was going.
- [docs/release/readme.txt](docs/release/readme.txt): the readme that ships with the patch.

Both HTML pages are single files; download one and open it in a browser.

## Building it

You'll need your own copy of the ROM above in the repository's top directory (it's git-ignored),
Python 3, and [asar](https://github.com/RPGHacker/asar) on your path.

    tools/release.sh        # build/release/: the BPS patch, the readme and a zip of the two

The source is `src/speed.asm`. `tools/build.py` checks the bytes at every place the patch hooks
before it assembles, so it stops if it's given a different ROM.

The tests run in [Mesen 2](https://github.com/SourMesen/Mesen2) without a window, through
`tools/run.py`. Most of them want the translated ROM. The translation isn't in this repository: download it
from RHDN (link above), unzip it into `build/translation/`, and then:

    python3 tools/ips.py apply "Super Fire Pro Wrestling X Premium (Japan).sfc" build/translation/sfpwxp-brian.ips build/sfpwxp-en.sfc
    python3 tools/build.py                                   # build/sfpwxp-fast-en.sfc
    python3 tools/equiv.py br --shadows on --frames 5000     # new routines against the originals
    tools/campaign.sh test 30000                             # the same over eight kinds of match

`CLAUDE.md` has the rest: the other tools, what's known about the game's code, and the things
that cost time once.

## How this was made

I made this patch with Claude, Anthropic's AI model, working in Claude Code. Claude did the
reverse engineering and wrote the patch's code and its build and test tools. I set the goals and
decided where to stop.

## License

The patch's source, the tools and the documents in this repository are under the MIT license (see
`LICENSE`), so you're free to use them, change them and build on them. That covers only what's in
this repository. The game belongs to its owners, and the translation is Brian's.

## Thanks

Thanks to SCD, who asked on RHDN whether the slowdown could be fixed, and to Brian and the
people who found his translation again and put it on RHDN.
