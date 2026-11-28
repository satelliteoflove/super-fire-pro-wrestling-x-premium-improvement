-- How much of a vblank's time each pass of the game's main loop ("game frame") needs.
--
-- The game ends a pass by calling $80:D19E, which packs the sprite table's size bits, clears
-- $C1 ($80:D1CF) and spins until the NMI handler ($80:D1FE) has run (it sets $C1); the
-- pass's work is everything from the end of that wait ($80:D1D9) to the next clearing of $C1.  When a pass is still working at the next NMI the handler takes its short
-- path and the picture stays as it was for another vblank: a dropped frame.
--
-- Writes OUT/load.csv (or LOAD_PATH), one line per game frame:
--   vblank at which the pass began, vblanks it took (1 = on time), master clocks of work
--   (short NMIs inside it left out), clocks of the full NMI handler before it, clocks of
--   short NMIs inside it, clocks spent building the sprite table ($C1:0BF5, part of the
--   work), sprites in the table when it was done, clocks spent building the shadows'
--   window tables ($C5:6A1D, part of the work; 0 when shadows are off), and which of the four
--   wrestlers' records are in use (bit n set: record n's type word, at +$12, is not zero); this
--   gives the number of wrestlers in the match, and does not change when one is eliminated
-- and prints a count.  LOAD_FROM / LOAD_TO limit the vblanks counted (default: from MATCH0,
-- which tools/scenario.py sets, + 300: the versus screen has been left and the match loaded).
local C, M = emu.cpuType.snes, emu.memType.snesMemory
local function clk() return emu.getState()["masterClock"] end
local function since(t) local d = clk() - t; if d < 0 then d = d + 4294967296 end; return d end  -- the clock wraps at 32 bits
local rows = {}
local t_exit, t_nmi, nmi_full, in_work = nil, nil, 0, false
local short, nmis, vb0, nmi_was_short = 0, 0, 0, false
local function on(addr, fn) emu.addMemoryCallback(fn, emu.callbackType.exec, addr, addr, C, M) end
on(0x80D1FE, function()                    -- NMI entry
  t_nmi = clk(); nmi_was_short = in_work
  if in_work then nmis = nmis + 1 end
end)
on(0x80D31B, function()                    -- RTI
  if not t_nmi then return end
  local d = since(t_nmi)
  if nmi_was_short then short = short + d else nmi_full = d end
  t_nmi = nil
end)
on(0x80D1D9, function()                    -- the wait is over: a pass begins
  t_exit = clk(); in_work = true; short = 0; nmis = 0; vb0 = FRAME
end)
local t_draw, draw, sprites = nil, 0, 0
on(0xC10BF5, function() t_draw = clk() end)
on(0xC10C0E, function() if t_draw then draw = since(t_draw); t_draw = nil end end)
local t_sh, shadow = nil, 0
on(0xC56A1D, function() t_sh = clk() end)
on(0xC56AAC, function() if t_sh then shadow = since(t_sh); t_sh = nil end end)
on(0xC118CB, function() sprites = (emu.readWord(0xDA, M) - 0x17E) // 4 end)   -- the table is at $017E
local REC = {0x0A79, 0x0B7D, 0x0C81, 0x0D85}
local last_act, act_n = -1, 0
local function active()
  local m, t = 0, {}
  for i, a in ipairs(REC) do
    local v = emu.readWord(a + 0x12, M); t[i] = string.format("%04X", v)
    if v ~= 0 then m = m | (1 << (i - 1)) end
  end
  if m ~= last_act and act_n < 60 and FRAME >= (LOAD_FROM or (MATCH0 and MATCH0 + 300) or 0) then
    print(string.format("vblank %d: wrestler records in use %d%d%d%d (type words %s)", FRAME, m & 1, (m >> 1) & 1, (m >> 2) & 1, (m >> 3) & 1, table.concat(t, " ")))
    act_n = act_n + 1
  end
  last_act = m
  return m
end
on(0x80D1CF, function()                    -- the pass is done
  if t_exit and FRAME >= (LOAD_FROM or (MATCH0 and MATCH0 + 300) or 0) and (not LOAD_TO or FRAME <= LOAD_TO) then
    rows[#rows + 1] = string.format("%d,%d,%d,%d,%d,%d,%d,%d,%d", vb0, nmis + 1, since(t_exit) - short, nmi_full, short, draw, sprites, shadow, active())
  end
  in_work = false; draw = 0; sprites = 0; shadow = 0
end)
local prev = on_end
function on_end()
  if prev then prev() end
  local f = assert(io.open(LOAD_PATH or (OUT .. "/load.csv"), "w"))
  f:write("vblank,vblanks,work,nmi,short,draw,sprites,shadow,active\n", table.concat(rows, "\n"), "\n"); f:close()
  print(string.format("game frames: %d", #rows))
end
