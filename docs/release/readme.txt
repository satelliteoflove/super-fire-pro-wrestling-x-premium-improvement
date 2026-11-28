Super Fire Pro Wrestling X Premium Speed Improvement Patch
Version 0.9 (test release)
by Christopher Childress (satelliteoflove)


ABOUT
-----

Super Fire Pro Wrestling X Premium slows down when there are four wrestlers
in the match. It's worst with the "Shadows" setting on the Option screen
turned on: a battle royal runs at about three-quarters speed over a whole
match, and drops to about half speed when all four are fighting close
together. This patch gets rid of nearly all of that.

It doesn't add an SA-1 or any other chip. The game runs on the same hardware
it always did. The patch rewrites the code that draws the wrestlers, their
shadows and the referee so that it takes much less time, and the game stops
falling behind.

It works with the English translation. See "USING IT WITH THE ENGLISH
TRANSLATION" below.


THIS IS A TEST RELEASE
----------------------

I'm not familiar with this game, so I'm less likely to catch a nuanced
problem the patch might have created. Before I call it 1.0, I'd like to hear
from those who've experienced the slowdowns whether they're fixed for you,
and whether anything looks or plays differently than it should.

A few things would be especially useful to hear about:

  - Four-wrestler matches (battle royal and tag) with Shadows on.
  - Anything that looks different from the original: flickering or missing
    sprites, a wrestler drawn in front of the ropes when he should be behind
    them or the other way around, or shadows that look wrong. Those are the
    parts of the game the patch rewrote.
  - Real hardware. I don't have a flash cartridge or an FPGA console, so
    it's only been run in emulators.

Please say what you played it on and whether you had the translation on.
You can reply in the thread on RHDN's "Personal Projects" forum, or open an
issue at
https://github.com/satelliteoflove/super-fire-pro-wrestling-x-premium-improvement


WHAT THE PATCH CHANGES
----------------------

  Speed in a ten-minute match, as a share of full speed (60 frames a second):

                                    Original    Patched
    Battle royal, Shadows on           75%       99.9%
    Tag match, Shadows on              81%       99.9%
    Battle royal, Shadows on Auto      96%       100%
    Tag match, Shadows on Auto         98%       100%
    Singles match, Shadows on         100%       100%

  The figures come from automated testing: matches played by the computer
  against itself in Mesen 2, set up the same way on the original and the
  patched game. The table was measured with the English translation on both.
  Without the translation the original's battle royal with Shadows on came
  out at 78%, and the patched game's at 99.9%.

  "Auto" is the game's default. It turns the shadows off when there are four
  wrestlers, and the original still stuttered a little there. With the patch
  it doesn't.

  With Shadows on, a four-wrestler match still drops a frame every 12 to 18
  seconds or so, where the original dropped 700 to 900 a minute. I doubt
  anyone can see what's left. Getting rid of the last of it would have taken
  an added chip after all.


WHAT IT DOESN'T CHANGE
----------------------

  - The game doesn't run any faster than it was meant to. Singles matches
    never slowed down in the first place, and they play as they did.
  - The picture is the same. The new code was written to put exactly what
    the original would have put on screen, and it was checked against the
    original's code more than a million times over eight kinds of match
    without one difference turning up.
  - The wrestlers, moves, computer opponents, graphics, music and sound are
    the game's own. None of the code that decides what happens in a match
    was touched.
  - The ROM is still 4 MB, and the patch doesn't touch the game's saves.


REQUIRED ROM
------------

  Super Fire Pro Wrestling X Premium (Japan).sfc
  Size:    4,194,304 bytes (no copier header)
  CRC32:   82DE1380
  SHA-1:   1D3B397CE08F88B6787DF63D1914BDAEB2C3999C

  The patch won't apply to any other dump, or to a ROM that already has the
  translation on it.

  After patching:
  CRC32:   3DBB5941
  SHA-1:   E8CF0162D3F1CDD420696D755E60BF8BDCC53878


HOW TO APPLY
------------

  The patch is a BPS file,
  Super-Fire-Pro-Wrestling-X-Premium-Speed-Improvement-v0.9.bps. Apply it
  with Flips, or in a browser with Rom Patcher JS
  (https://www.marcrobledo.com/RomPatcher.js/). Both check that you've given
  them the right ROM.

  Keep a copy of your original ROM.


USING IT WITH THE ENGLISH TRANSLATION
-------------------------------------

  The patch was made and tested alongside Brian's English translation
  (https://www.romhacking.net/translations/3238/). To have both:

    1. Apply this patch to the original Japanese ROM.
    2. Apply the translation's IPS file (sfpwxp-brian.ips) to the result.

  The order matters. A BPS patch only applies to the exact ROM it was made
  for, so this one has to go on first. An IPS patch doesn't check, so the
  translation can go on afterward.

  The two patches don't change any of the same bytes, so neither one undoes
  anything the other did. With the translation as it is on RHDN today, the
  ROM with both comes out as:

  CRC32:   90AD2A9B
  SHA-1:   C8E815312EB77ED8ED85E1ED191855B9020C61C5

  The checksum in the ROM's header will be wrong once the translation is on,
  and some emulators will say so. The translation by itself has the same
  thing, and it doesn't hurt anything.

  The patch was made for the Japanese ROM so that it doesn't depend on any
  one version of the translation. It should go together with a later or
  different translation as long as that one doesn't use the same blank parts
  of the ROM. For anyone who needs to know, the patch puts its code and
  tables at $C1:6F03-$7FFF, $C1:E4D6-$FFFF, $C5:33DB-$427B, $C5:44F4-$594A
  and $D5:C220-$FFFF, and changes a number of the game's own sprite, shadow
  and tile upload routines in banks $C0, $C1 and $C5.


TESTING
-------

  This has only been tested in emulators: Mesen 2, bsnes-mercury (accuracy)
  and Snes9x. It hasn't been tried on a real console or a flash cartridge.
  It doesn't need anything a plain cartridge doesn't have, so I'd expect it
  to work there, but I can't say that it does.

  The testing was automated. Scripts played full matches on the original and
  the patched game, measured how often each one fell behind, and compared
  what the new code drew with what the original's code would have drawn.


HOW THIS WAS MADE
-----------------

  I made this patch with Claude, Anthropic's AI model, working in Claude
  Code. Claude did the reverse engineering and wrote the patch's code and
  its build and test tools. I set the goals and decided where to stop.


CREDITS
-------

  Patch by Christopher Childress (satelliteoflove).

  Super Fire Pro Wrestling X Premium was made by Human.

  The English translation is Brian's, and it was found again and put on RHDN
  by the people named in its readme.

  Thanks to SCD, who asked whether the slowdown could be fixed.

  Thanks to the authors of Mesen 2, bsnes, Snes9x, asar, Flips and Rom
  Patcher JS, all of which were a big help in making and testing this.

  The source and notes are at
  https://github.com/satelliteoflove/super-fire-pro-wrestling-x-premium-improvement


VERSION HISTORY
---------------

  0.9 (2026-11-28)  Test release.
