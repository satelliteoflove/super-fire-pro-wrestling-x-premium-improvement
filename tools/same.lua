-- How much sprite building repeats itself: for every wrestler drawn, whether everything that
-- goes into the drawing (pose, flip, place on screen, palette, priority, the ropes' lines, and
-- where in the sprite table it starts) is what it was on the pass before, and how long the
-- drawing took.  Writes OUT/same.csv, one line per pass of the game loop that built sprites:
--   vblank at which the pass began (as in load.csv), figures drawn, figures unchanged,
--   clocks spent drawing unchanged figures
local C, M = emu.cpuType.snes, emu.memType.snesMemory
local function rw(a) return emu.readWord(a, M) end
local function clk() return emu.getState()["masterClock"] end
local last, rows = {}, {}
local vb0, figs, hits, saved, pass = 0, 0, 0, 0, 0
local function key(x)
  return string.format("%04X %04X %04X %04X %04X %04X %04X %04X %04X %04X %04X %04X", rw(x + 0xB0), rw(x + 0xAC), rw(x + 0xB4), rw(x + 0xAA), rw(x + 0xB2),
    (rw(x + 0xB6) - rw(0x0FA3)) & 0xFFFF, (rw(x + 0xB8) - rw(0x0FA5)) & 0xFFFF, rw(0xDA), rw(0x1C), rw(0x1E), rw(0x20), rw(0x22)), rw(x + 0xA6) == 0
end
local function on(addr, fn) emu.addMemoryCallback(fn, emu.callbackType.exec, addr, addr, C, M) end
on(0x80D1D9, function() vb0 = FRAME end)
on(0xC10BF5, function() pass = pass + 1; figs, hits, saved = 0, 0, 0 end)
on(0xC10C0E, function() rows[#rows + 1] = string.format("%d,%d,%d,%d", vb0, figs, hits, saved) end)
local cur
local function hook(name, a, b, n)
  on(a, function()
    local x = emu.getState()["cpu.x"]
    local k, noup = key(x)
    if n == 2 then local k2, n2 = key(rw(x + 0x5B)); k = k .. "|" .. k2; noup = noup and n2 end
    k = name .. k
    local l = last[x]
    cur = {t = clk(), hit = l and l[1] == pass - 1 and l[2] == k and noup}
    last[x] = {pass, k}; figs = figs + n
  end)
  on(b, function()
    if not cur then return end
    local d = clk() - cur.t; if d < 0 then d = d + 4294967296 end
    if cur.hit then hits = hits + n; saved = saved + d end
    cur = nil
  end)
end
hook("single", 0xC11894, 0xC11897, 1); hook("pair", 0xC118A0, 0xC118A3, 2)
local prev = on_end
function on_end()
  if prev then prev() end
  local f = io.open(OUT .. "/same.csv", "w"); f:write("vblank,figs,same,clocks\n"); f:write(table.concat(rows, "\n")); f:write("\n"); f:close()
end
