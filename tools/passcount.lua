-- The game's own count of passes ($7E:0162, 16 bits) against the vblanks run, from MATCH0 + 300 on:
-- the same measure tools/coretest.py takes in bsnes and Snes9x, here in Mesen, so that the two
-- ways of measuring speed (this counter, and tools/load.lua's timing of each pass) can be
-- compared in one emulator.  Writes OUT/passcount.txt, with the speed per 3600 vblanks.
local W = emu.memType.snesWorkRam
local last, passes, n, wp, win = nil, 0, 0, 0, {}
local prev_frame, prev_end = on_frame, on_end
function on_frame(f)
  if prev_frame then prev_frame(f) end
  local c = emu.readWord(0x0162, W)
  if f >= MATCH0 + 300 and last then
    local d = (c - last) & 0xFFFF
    passes = passes + d; wp = wp + d; n = n + 1
    if n % 3600 == 0 then win[#win + 1] = string.format("%.2f", wp / 3600); wp = 0 end
  end
  last = c
end
function on_end()
  if prev_end then prev_end() end
  local o = io.open(OUT .. "/passcount.txt", "w")
  o:write(string.format("%d passes in %d vblanks: speed %.3f; per 3600 vblanks: %s\n", passes, n, passes / n, table.concat(win, " ")))
  o:close()
end
