-- Time spent between pairs of addresses, in master clocks: a cheap profile of chosen routines.
-- SPANS (from an earlier --lua file, or the default) = {{name, start address, end address}, ...}:
-- the clock runs from the instruction at start to the instruction at end (for a call: the JSR
-- and the instruction after it).  Counted from MATCH0 + 300 on.  Prints per pass of the sprite
-- builder: calls, clocks per call, share of a frame.
local C, M = emu.cpuType.snes, emu.memType.snesMemory
SPANS = SPANS or {
  {"draw (all)",        0xC10BF5, 0xC10C0E},
  {"  0C0F start",      0xC10BFB, 0xC10BFE},
  {"  12E5",            0xC10BFE, 0xC10C01},
  {"  17E1",            0xC10C01, 0xC10C04},
  {"  1830 object loop",0xC10C04, 0xC10C07},
  {"    1211 a",        0xC11891, 0xC11894},
  {"    1211 b",        0xC1189D, 0xC118A0},
  {"    1211 c",        0xC118A5, 0xC118A8},
  {"    single",        0xC11894, 0xC11897},
  {"    pair",          0xC118A0, 0xC118A3},
  {"    referee",       0xC11881, 0xC11884},
  {"  0CD9 end",        0xC10C07, 0xC10C0A},
  {"shadows",           0xC56A1D, 0xC56AAC},
  {"pack",              0x80DCFC, 0x80DD5D},
}
local function clk() return emu.getState()["masterClock"] end
local T = {}
local passes = 0
for i, s in ipairs(SPANS) do
  T[i] = {n = 0, sum = 0, t0 = nil, max = 0}
  emu.addMemoryCallback(function() if MATCH0 and FRAME >= MATCH0 + 300 then T[i].t0 = clk() end end, emu.callbackType.exec, s[2], s[2], C, M)
  emu.addMemoryCallback(function()
    local t = T[i]
    if t.t0 then local d = clk() - t.t0; if d < 0 then d = d + 4294967296 end; t.n = t.n + 1; t.sum = t.sum + d; if d > t.max then t.max = d end; t.t0 = nil end
  end, emu.callbackType.exec, s[3], s[3], C, M)
end
emu.addMemoryCallback(function() if MATCH0 and FRAME >= MATCH0 + 300 then passes = passes + 1 end end, emu.callbackType.exec, 0xC10BF5, 0xC10BF5, C, M)
function on_end()
  print(string.format("%d passes", passes))
  for i, s in ipairs(SPANS) do
    local t = T[i]
    if t.n > 0 then print(string.format("%-22s %5.2f calls/pass  %7.0f clocks/call (max %7.0f)  %.4f frame/pass", s[1], t.n / passes, t.sum / t.n, t.max, t.sum / passes / 357366)) end
  end
end
