# RHDN texts: drafts

So far just the one: the post for the "Personal Projects" forum that asks for testers. The hack
page description and the news post come after the feedback, with 1.0.

## Personal Projects forum post

**Title:** Super Fire Pro Wrestling X Premium: fixing the four-wrestler slowdown (test release, no SA-1)

After the Outlander SA-1 patch, SCD asked whether anything could be done about the slowdown in
Super Fire Pro Wrestling X Premium when there are four wrestlers in the ring. I have a patch for
it now, and I'd like some help testing it before I call it 1.0.

It turned out not to need the SA-1. Most of the lost time was going to the code that draws the
wrestlers, their shadows and the referee, and rewriting that code was enough. The game still runs
on the stock hardware, and nothing else about it was changed.

This is what the automated testing measured in Mesen 2, in ten-minute matches played by the
computer against itself. The numbers are the share of full speed:

| | Original | Patched |
|---|---|---|
| Battle royal, Shadows on | 75% | 99.9% |
| Tag match, Shadows on | 81% | 99.9% |
| Battle royal, Shadows on Auto | 96% | 100% |
| Tag match, Shadows on Auto | 98% | 100% |
| Singles match, Shadows on | 100% | 100% |

"Shadows" is the setting on the Option screen, and Auto is the game's default. With Shadows on, a
four-wrestler match still drops a frame every 12 to 18 seconds or so, where the original dropped
700 to 900 a minute. I doubt what's left can be seen.

It works with Brian's English translation. The patch goes on the original Japanese ROM first, and
the translation's IPS goes on after that. The readme has the details.

As for why I'm asking for testers: I'm not familiar with this game, so I'm less likely to catch a
nuanced problem the patch might have created. The new drawing code was compared against the
original's by test scripts and came out the same every time, but a script only sees what it was
written to look for. I'd like those of you who've experienced the slowdowns to confirm that it's
fixed for you, and to tell me if anything looks or plays differently than it should.

A few things would be especially useful to hear about:

- Four-wrestler matches (battle royal and tag) with Shadows on.
- Anything that looks different from the original: flickering or missing sprites, a wrestler
  drawn in front of the ropes when he should be behind them or the other way around, or shadows
  that look wrong. Those are the parts of the game the patch rewrote.
- Real hardware. I don't have a flash cartridge or an FPGA console, so it's only been run in
  emulators (Mesen 2, bsnes and Snes9x). It doesn't need any special chip.

Please mention what you played it on and whether you had the translation on.

The patch and its readme are here, along with the source and notes:
https://github.com/satelliteoflove/super-fire-pro-wrestling-x-premium-improvement/releases

I made this with Claude, Anthropic's AI model, working in Claude Code. Claude did the reverse
engineering and wrote the patch's code and test tools. I set the goals and decided where to stop.

Once I've heard back, I'll submit it to RHDN as 1.0. Thanks to SCD for asking, and thanks in
advance to anyone who takes the time to try it.
