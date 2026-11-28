-- Per pass of the game loop: clocks spent in each of a list of code spans, and how often
-- each of a list of addresses was reached.  For looking at what the long passes are made of.
-- ANATOMY_SYM = a build's .sym file (for the patch's labels).  Writes OUT/anatomy.csv, one
-- line per pass that built sprites, keyed by the vblank the pass began at (as load.csv).
local C, M = emu.cpuType.snes, emu.memType.snesMemory
local labels = {}
if ANATOMY_SYM then for line in io.lines(ANATOMY_SYM) do local n, a = line:match("^(%S+) (%x+)$"); if n then labels[n] = tonumber(a, 16) end end end
local SP = {
  {"single", 0xC11894, 0xC11897}, {"pair", 0xC118A0, 0xC118A3}, {"referee", 0xC11881, 0xC11884},
  {"start0C0F", 0xC10BFB, 0xC10BFE}, {"poses12E5", 0xC10BFE, 0xC10C01}, {"r17E1", 0xC10C01, 0xC10C04}, {"end0CD9", 0xC10C07, 0xC10C0A},
  {"objloop", 0xC10C04, 0xC10C07}, {"shadows", 0xC56A1D, 0xC56AAC},
}
local CT = {}
for _, n in ipairs({"FastSingle_hit", "FastSingle_miss", "FastSingle_bail", "FastSingle_orig", "FastPair_hit", "FastPair_miss", "FastPair_bailA", "FastPair_bailB", "FastPair_orig", "FastRef_bail", "FastRef_orig"}) do
  if labels[n] then CT[#CT + 1] = {n, labels[n]} end
end
CT[#CT + 1] = {"uploads", 0xC119AD}       -- (original path only)
local function clk() return emu.getState()["masterClock"] end
local function on(addr, fn) emu.addMemoryCallback(fn, emu.callbackType.exec, addr, addr, C, M) end
local t, n, c, t0 = {}, {}, {}, {}
local vb0 = 0
local rows = {}
local function reset() for i = 1, #SP do t[i] = 0; n[i] = 0 end; for i = 1, #CT do c[i] = 0 end end
reset()
for i, s in ipairs(SP) do
  on(s[2], function() t0[i] = clk() end)
  on(s[3], function() if t0[i] then local d = clk() - t0[i]; if d < 0 then d = d + 4294967296 end; t[i] = t[i] + d; n[i] = n[i] + 1; t0[i] = nil end end)
end
for i, s in ipairs(CT) do on(s[2], function() c[i] = c[i] + 1 end) end
local up1, up2 = 0, 0
on(0x80D1D9, function() vb0 = FRAME end)
on(0xC10BF5, function() reset() end)
on(0xC10C0E, function()
  local r = {vb0}
  for i = 1, #SP do r[#r + 1] = n[i]; r[#r + 1] = t[i] end
  for i = 1, #CT do r[#r + 1] = c[i] end
  r[#r + 1] = (emu.readWord(0x10C8, M) ~= 0 and 1 or 0) + (emu.readWord(0x112A, M) ~= 0 and 1 or 0)
  r[#r + 1] = emu.readWord(0x118C, M) ~= 0 and 1 or 0
  rows[#rows + 1] = table.concat(r, ",")
end)
local prev = on_end
function on_end()
  if prev then prev() end
  local h = {"vblank"}
  for _, s in ipairs(SP) do h[#h + 1] = "n_" .. s[1]; h[#h + 1] = "t_" .. s[1] end
  for _, s in ipairs(CT) do h[#h + 1] = s[1] end
  h[#h + 1] = "lists"; h[#h + 1] = "reflist"
  local f = io.open(OUT .. "/anatomy.csv", "w"); f:write(table.concat(h, ",") .. "\n" .. table.concat(rows, "\n") .. "\n"); f:close()
end
