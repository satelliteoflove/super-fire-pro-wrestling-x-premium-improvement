# RHDN texts: drafts

So far just the one: the post for the "Personal Projects" forum that asks for testers. The hack
page description and the news post come after the feedback, with 1.0.

The forum uses BBCode, not Markdown, so the post below has no tables or Markdown links, and
its list is written with [list] and [li] tags. This is the text with Chris's own
edits (2026-11-28).

## Personal Projects forum post

Title:

```
Super Fire Pro Wrestling X Premium: fixing the four-wrestler slowdowns
```

Body:

```
Hi all,

A little while back, after the Outlander SA-1 patch, SCD asked me whether anything could be done about the slowdown in Super Fire Pro Wrestling X Premium when there are four wrestlers in the ring. I didn't know the game at all, but I took a look, and I've got a patch for it now. I'd really like some help testing it before I call it 1.0.

One nice thing is that it didn't end up needing the SA-1. It turns out most of the lost time was going to the code that draws the wrestlers, their shadows and the referee, and rewriting that code was enough. So this runs on a plain cartridge, same as the original, and nothing else about the game was changed.

I'm glad it worked out that way, because this would have been a much harder SA-1 job than Outlander was. It's a HiROM game, and the SA-1 lays the ROM out differently in the banks this game runs its code from, so the whole ROM would have needed rearranging before the chip could do anything useful. A plain patch also runs on anything, where an SA-1 patch needs a cart or emulator that supports the chip.

Below are some numbers, just because I think it helps put the improvement into perspective. These come from automated testing in Mesen 2: ten-minute matches with the computer playing against itself, and the figure is how much of full speed the game managed.

Battle royal, Shadows on: 75% before, 99.9% after
Tag match, Shadows on: 81% before, 99.9% after
Battle royal, Shadows on Auto: 96% before, 100% after
Tag match, Shadows on Auto: 98% before, 100% after

("Shadows" is on the Option screen, and Auto is the default. Singles matches never slowed down to begin with.)

So with Shadows on it isn't quite perfect. A four-wrestler match still drops a frame every 12 to 18 seconds or so. The original was dropping 700 to 900 a minute, so I doubt you'll be able to see what's left, but tell me if you can, or if I've missed specific situations where there is momentary but still-significant slowdown. I'm actually thinking *that* situation (brief, specific spots of slowdown) is going to be the remaining bugbear...but we will see.

It works with Brian's English translation too. You apply my patch to the original Japanese ROM first, and then put the translation's IPS on top of that. The readme walks through it.

Now, why I'm asking for testers instead of just releasing it. I'm not familiar with this game, so I'm a lot less likely to catch some nuanced problem the patch might have created. The test scripts compared the new drawing code against the original's and it came out the same every time, but a script only looks for what it was told to look for, and this is a game that is hard for a single person to test extensively. Those of you who've played this game and experienced the slowdowns are going to notice things I never would. So I'd like you to confirm that it's actually fixed for you, and to tell me if anything looks or plays differently than it should.

Things I'd especially like to hear about:

[list]
[li]Four-wrestler matches (battle royal and tag) with Shadows on. That's where the slowdown was worst.[/li]
[li]Anything that looks off compared to the original: flickering or missing sprites, a wrestler showing up in front of the ropes when he ought to be behind them (or the other way around), or shadows that look wrong. Those are the parts of the game the patch rewrote.[/li]
[li]Real hardware! I don't have a flash cart or an FPGA, so it's only been run in emulators (Mesen 2, bsnes and Snes9x). It doesn't use any special chip, so I'd expect it to work, but I can't say that it does until somebody tries it.[/li]
[/list]

If you do try it, please mention what you played it on and whether you had the translation applied.

The patch and its readme are here, and the source is in the same place if you're curious:
https://github.com/satelliteoflove/super-fire-pro-wrestling-x-premium-improvement/releases

The front page of that repository also has a chart that shows the before and after pretty well. The difference is very significant.

I made this with Claude, Anthropic's AI model, working in Claude Code. Claude did the reverse engineering and wrote the patch's code and the test tools, and I set the goals and made final decisions as needed.

Once I've gotten some feedback I'll submit it to RHDN proper as 1.0. Thanks to SCD for asking about this one, and thanks ahead of time to anyone who takes the time to try it out.
```

## Follow-up post: what was slow, and what each change bought

A reply to the post above. The speeds are the battle royal with Shadows on, from the
build-by-build benchmarks in `progress/data/runs.jsonl`; the shares of a frame are the original's
average pass in that match.

```
By the way, for anyone curious about what was actually slowing the game down and what was done about it, here's the short version. The numbers are for the battle royal with Shadows on, since that was the worst case.

The game has a 60th of a second to get everything done for a frame. In the original, an average frame of a four-wrestler match was taking about 96% of that, so there was almost nothing to spare, and about a third of the frames ran over. Roughly 42% of the time went to building the sprites, 31% to the game's own logic (moving the wrestlers, the computer players and so on), 10% to the shadows and 10% to sending graphics to video memory.

Nearly everything the patch does is in the sprite and shadow code. Here it is in rough order, with the speed the game reached after each step:

[list]
[li]Drawing a wrestler who's on his own. A wrestler is made of up to 16 sprites, and the original code worked out the same things over again for every one of them. Doing that work once per wrestler took the game from 75% to about 84%.[/li]
[li]Drawing two wrestlers in a hold. Same idea. About 90%.[/li]
[li]The shadows. Each shadow is built a line at a time, and that loop was rewritten. About 94%.[/li]
[li]The referee, plus some bookkeeping the game does on the sprites at the end of every frame. About 96%.[/li]
[li]Not redrawing what hasn't changed. About half the time, a wrestler looks exactly the way he did on the frame before, and so does his shadow, so the patch leaves them alone. About 98%.[/li]
[li]Holds again. The original went through both wrestlers' sprite lists three times, once for each layer. Nearly all of the game's 13,808 poses already have their sprites in layer order, so once is enough. About 99%.[/li]
[li]Graphics. When a wrestler changes pose, the game sends all of his new graphics to video memory, but over 40% of the pieces are the same ones that were already there. Leaving those out got it to 99.2%.[/li]
[li]A bunch of smaller stuff after that: a tighter shadow loop, wrestlers outside the ring, and a shortcut for a wrestler who's completely on screen and not crossing the ropes, which is nine times out of ten. That was the last stretch, from 99.2% to 99.9%.[/li]
[/list]

A couple of things did nothing that could be measured, like a second go at the referee. One change also made the average frame quite a bit lighter without moving the speed at all, because the frames that run over are the ones where everything changes at once, and there's nothing to skip on those.

So the first three changes did most of the work, and everything after that was chasing the last 5%. What's left is mostly the game's own logic, which the patch doesn't touch, and the time it takes to send new graphics to video memory, which is up to the hardware.

The repository has the build-by-build numbers and a longer write-up if you want more:
https://github.com/satelliteoflove/super-fire-pro-wrestling-x-premium-improvement
```
