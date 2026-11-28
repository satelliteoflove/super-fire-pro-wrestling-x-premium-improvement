-- Check a fast routine against the original, in the checking ROM (tools/build.py --test).
--
-- The checking ROM runs the fast routine and then the original on the same input.  Around
-- them it has three labels per routine: T_<name>_before, T_<name>_mid, T_<name>_after.  At
-- 'before' this script copies low RAM ($0000-$1FFF); at 'mid' it copies it again (what the
-- fast routine left) and puts the first copy back; at 'after' it compares what the original
-- left with what the fast routine left.  The game itself carries on from the original's
-- result, so a wrong fast routine can't change the match being played.
--
-- Not compared: the stack below the stack pointer, and IGNORE, scratch that the original
-- sprite code owns and nothing reads afterwards (tools/rw.lua is how that was established).
-- EQUIV_SYM = path of the checking ROM's .sym file.  Writes OUT/equiv.txt and prints a summary.
local C, M, W = emu.cpuType.snes, emu.memType.snesMemory, emu.memType.snesWorkRam
-- low RAM, and the shadows' window tables
local ADDRS = {}
-- (but not the unused bytes between the staged size words, where the patch keeps its notes
-- on what it drew last pass: those are its own, and have to last from pass to pass)
for a = 0, 0x1FFF do if not (a >= 0x039E and a <= 0x059D and (a - 0x039E) % 4 >= 2) then ADDRS[#ADDRS + 1] = a end end
for a = 0x3600, 0x3707 do ADDRS[#ADDRS + 1] = a end
local SPRITE_SCRATCH = {{0x82, 0x83}, {0x88, 0x8B}, {0xB6, 0xB9}, {0xBE, 0xBF}}
local IGNORES = {single = SPRITE_SCRATCH, pair = SPRITE_SCRATCH, shadow = {{0x92, 0x93}, {0x96, 0x97}},
                 ref = {{0x82, 0x83}, {0x88, 0x89}, {0xB6, 0xB7}, {0xBE, 0xBF}}}
local labels = {}
for line in io.lines(EQUIV_SYM) do local n, a = line:match("^(%S+) (%x+)$"); if n then labels[n] = tonumber(a, 16) end end
local log = io.open(OUT .. "/equiv.txt", "w")
local stats = {}
local function snap() local t = {}; for _, a in ipairs(ADDRS) do t[a] = emu.read(a, W) end; return t end
local function sp() return emu.getState()["cpu.sp"] end

-- An interrupt (vblank or the timer's) between two copies changes memory on its own account: such a call is
-- left out, and if it came before the first copy was put back, nothing is put back.
local nmis = 0
for _, vec in ipairs({0xFFEA, 0xFFEE}) do                -- NMI and IRQ
  local h = emu.readWord(vec, M)
  for _, bank in ipairs({0x00, 0x80}) do emu.addMemoryCallback(function() nmis = nmis + 1 end, emu.callbackType.exec, bank * 65536 + h, bank * 65536 + h, C, M) end
end
local function watch(name)
  local st = {calls = 0, bad = 0, bails = 0, interrupted = 0}; stats[name] = st
  local n0 = 0
  local IGNORE = {}
  for _, r in ipairs(IGNORES[name] or {}) do for a = r[1], r[2] do IGNORE[a] = true end end
  local before, mid, x0
  emu.addMemoryCallback(function()
    before = snap(); x0 = emu.getState()["cpu.x"]; n0 = nmis
  end, emu.callbackType.exec, labels["T_" .. name .. "_before"], labels["T_" .. name .. "_before"], C, M)
  emu.addMemoryCallback(function()
    if nmis ~= n0 then st.interrupted = st.interrupted + 1; mid = nil; return end
    mid = snap()
    for _, a in ipairs(ADDRS) do if mid[a] ~= before[a] then emu.write(a, before[a], W) end end
  end, emu.callbackType.exec, labels["T_" .. name .. "_mid"], labels["T_" .. name .. "_mid"], C, M)
  emu.addMemoryCallback(function()
    if not mid then return end
    if nmis ~= n0 then st.interrupted = st.interrupted + 1; mid = nil; return end
    st.calls = st.calls + 1
    local s = sp(); local diffs = {}
    for _, a in ipairs(ADDRS) do
      local o = emu.read(a, W)
      -- the tile upload lists: the fast routines zero the entries the figure has no sprite
      -- for, which the original leaves as they were (tools/tiles.lua checks that this never shows)
      local zeroed = a >= 0x10CA and a <= 0x118B and mid[a] == 0 and o == before[a]
      if o ~= mid[a] and not zeroed and not IGNORE[a] and not (a <= s + 2 and a > s - 48) then diffs[#diffs + 1] = string.format("%04X fast %02X original %02X (was %02X)", a, mid[a], o, before[a]) end
    end
    if #diffs > 0 then
      st.bad = st.bad + 1
      if st.bad <= 40 then
        log:write(string.format("%s: vblank %d, figure %04X, pass %d: %d bytes differ\n", name, FRAME, x0, emu.readWord(0x162, M), #diffs))
        for i = 1, math.min(#diffs, 24) do log:write("    " .. diffs[i] .. "\n") end
        log:flush()
      end
    end
    mid = nil
  end, emu.callbackType.exec, labels["T_" .. name .. "_after"], labels["T_" .. name .. "_after"], C, M)
end
for n in pairs(labels) do local name = n:match("^T_(.+)_before$"); if name then watch(name) end end
-- how often a fast routine gave up and handed over to the original
local bail = {}
for n, a in pairs(labels) do
  if not n:match("^:") and (n:match("_bail%a?$") or n:match("_orig$") or n:match("_hit$") or n:match("_miss$") or n:match("_same$") or n:match("_fill$") or n:match("^Edge%a%d$") or n:match("_bailk$") or n:match("_done$")) then bail[n] = 0; emu.addMemoryCallback(function() bail[n] = bail[n] + 1 end, emu.callbackType.exec, a, a, C, M) end
end
function on_end()
  for name, st in pairs(stats) do
    local l = string.format("%s: %d calls compared, %d differed (%d more left out: interrupted)", name, st.calls, st.bad, st.interrupted)
    print(l); log:write(l .. "\n")
  end
  for n, c in pairs(bail) do local l = string.format("%s reached %d times", n, c); print(l); log:write(l .. "\n") end
  log:close()
end
