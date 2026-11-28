-- What each pass of the game loop did, by counts: how many times chosen labels of the patch
-- (ANAT_SYM, a .sym file) and a few of the original's routines were reached.  Writes
-- OUT/anat.csv, a line per pass keyed by the vblank it began at, as load.csv is, so the two
-- can be put side by side (tools/anat.py).  Also the clocks spent between some pairs of
-- addresses (spans), which a count can't give.
local C, M = emu.cpuType.snes, emu.memType.snesMemory
local function clk() return emu.getState()["masterClock"] end
local function since(t) local d = clk() - t; if d < 0 then d = d + 4294967296 end; return d end
local function on(addr, fn) emu.addMemoryCallback(fn, emu.callbackType.exec, addr, addr, C, M) end
local labels = {}
for line in io.lines(ANAT_SYM) do local n, a = line:match("^(%S+) (%x+)$"); if n then labels[n] = tonumber(a, 16) end end
local names = {"FastSingle_miss", "FastSingle_hit", "FastSingle_orig", "PlainSingle", "FastPair_miss", "FastPair_hit", "FastPair_orig",
  "PlainPairA", "PlainPairB", "FastSingleOut_miss", "FastSingleOut_hit", "FastSingleOut_orig", "FastPairOut", "FastPairOut_orig",
  "EdgeA0", "EdgeA1", "EdgeB0", "EdgeB1", "UploadA", "UploadB", "ShadowFill_fill", "ShadowFill_same", "FastRef_done", "FastRef_orig", "FastRef_bail", "FastUp1", "FastUp2"}
local extra = {hold_out2 = 0xC12A7C, obj_1211 = 0xC11211}
local cols, count = {}, {}
for _, n in ipairs(names) do if labels[n] then cols[#cols + 1] = n; count[n] = 0; on(labels[n], function() count[n] = count[n] + 1 end) end end
for n, a in pairs(extra) do cols[#cols + 1] = n; count[n] = 0; on(a, function() count[n] = count[n] + 1 end) end
-- spans: clocks from one address to another, summed over the pass
local spans = {ref = {0xC11881, 0xC11884}, sort = {0xC117E1, 0xC11872}, pre = {0xC10BF5, 0xC117E1}, shadows = {0xC56A1D, 0xC56AAC}}
local scols, stime, sstart = {}, {}, {}
for n, ab in pairs(spans) do
  scols[#scols + 1] = n; stime[n] = 0
  on(ab[1], function() sstart[n] = clk() end)
  on(ab[2], function() if sstart[n] then stime[n] = stime[n] + since(sstart[n]); sstart[n] = nil end end)
end
table.sort(scols)
local rows, vb0 = {}, 0
on(0x80D1D9, function() vb0 = FRAME end)
on(0x80D1CF, function()
  local r = {tostring(vb0)}
  for _, n in ipairs(cols) do r[#r + 1] = tostring(count[n]); count[n] = 0 end
  for _, n in ipairs(scols) do r[#r + 1] = tostring(stime[n]); stime[n] = 0 end
  rows[#rows + 1] = table.concat(r, ",")
end)
local prev = on_end
function on_end()
  if prev then prev() end
  local f = io.open(OUT .. "/anat.csv", "w")
  f:write("vblank," .. table.concat(cols, ",") .. "," .. table.concat(scols, ",") .. "\n", table.concat(rows, "\n"), "\n"); f:close()
end
