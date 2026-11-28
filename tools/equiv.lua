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
local IGNORES = {single = SPRITE_SCRATCH, pair = SPRITE_SCRATCH, singleout = SPRITE_SCRATCH, pairout = SPRITE_SCRATCH, shadow = {{0x92, 0x93}, {0x96, 0x97}},
                 ref = {{0x82, 0x83}, {0x88, 0x89}, {0xB6, 0xB7}, {0xBE, 0xBF}}, sort = {{0xB8, 0xB9}}}
local labels = {}
for line in io.lines(EQUIV_SYM) do local n, a = line:match("^(%S+) (%x+)$"); if n then labels[n] = tonumber(a, 16) end end
local log = io.open(OUT .. "/equiv.txt", "w")
local stats = {}
local function snap() local t = {}; for _, a in ipairs(ADDRS) do t[a] = emu.read(a, W) end; return t end
local function sp() return emu.getState()["cpu.sp"] end

-- The tile upload lists ($10CA and $112C, 32 entries of 3 bytes).  The fast routines leave an
-- entry zero, for the vblank handler to skip, in two cases: the pose has no sprite for it, or
-- the graphics it would send are in video memory already.  The second is checked here against
-- a model of video memory as the patched game would have it: 'fastlist' is the lists as the
-- fast routines alone would have left them (every write to them, except the original's when it
-- runs second), and each time a list is sent 'vmodel' notes what goes where.
local LISTS = {0x10CA, 0x112C}
local fastlist, vmodel, phase = {}, {}, nil
for a = 0x10CA, 0x118B do fastlist[a] = emu.read(a, W) end
emu.addMemoryCallback(function(a, v)
  a = a & 0x1FFF
  if phase ~= "orig" then fastlist[a] = v end
end, emu.callbackType.write, 0x10CA, 0x118B, C, W)
local function send(base)
  local vbase = emu.readWord(base - 2, M)
  for k = 0, 31 do
    local e = fastlist[base + 3 * k] | (fastlist[base + 3 * k + 1] << 8) | (fastlist[base + 3 * k + 2] << 16)
    if e ~= 0 then vmodel[vbase + 32 * k] = e end
  end
end
local up = {sent = 0, there = 0, unused = 0}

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
  local draws = name == "single" or name == "pair" or name == "singleout" or name == "pairout"
  emu.addMemoryCallback(function()
    before = snap(); x0 = emu.getState()["cpu.x"]; n0 = nmis
    if draws then phase = "fast" end
  end, emu.callbackType.exec, labels["T_" .. name .. "_before"], labels["T_" .. name .. "_before"], C, M)
  emu.addMemoryCallback(function()
    if draws then phase = "orig" end
    if nmis ~= n0 then st.interrupted = st.interrupted + 1; mid = nil; return end
    mid = snap()
    for _, a in ipairs(ADDRS) do if mid[a] ~= before[a] then emu.write(a, before[a], W) end end
  end, emu.callbackType.exec, labels["T_" .. name .. "_mid"], labels["T_" .. name .. "_mid"], C, M)
  emu.addMemoryCallback(function()
    if draws then phase = nil end
    if not mid then return end
    if nmis ~= n0 then st.interrupted = st.interrupted + 1; mid = nil; return end
    st.calls = st.calls + 1
    local s = sp(); local diffs = {}
    -- the upload list of each figure drawn that has one, entry by entry
    local listed = {}
    if draws then
      local function w(t, a) return t[a] | (t[a + 1] << 8) end
      local recs = {x0}; if name == "pair" or name == "pairout" then recs[2] = w(before, x0 + 0x5B) end
      for _, rec in ipairs(recs) do
        local base = w(before, rec + 0xA6)
        if base == LISTS[1] or base == LISTS[2] then
          local count = emu.read(0xDB8005 + w(before, rec + 0xB0) * 4, M)
          local vbase = emu.readWord(base - 2, M)
          for k = 0, 31 do
            local a = base + 3 * k
            listed[a] = true; listed[a + 1] = true; listed[a + 2] = true
            local f = mid[a] | (mid[a + 1] << 8) | (mid[a + 2] << 16)
            local g = emu.read(a, W) | (emu.read(a + 1, W) << 8) | (emu.read(a + 2, W) << 16)
            local b = before[a] | (before[a + 1] << 8) | (before[a + 2] << 16)
            local slot = (k & 7) + (k >= 16 and 8 or 0)
            if f == g then
              if slot < count then up.sent = up.sent + 1 end
            elseif f == 0 and slot >= count and g == b then
              up.unused = up.unused + 1                 -- no sprite for it: the original leaves what was there
            elseif f == 0 and slot < count and vmodel[vbase + 32 * k] == g then
              up.there = up.there + 1                   -- in video memory already
            else
              diffs[#diffs + 1] = string.format("list %04X entry %d (sprite %d of %d): fast %06X original %06X (was %06X), video memory has %06X", base, k, slot, count, f, g, b, vmodel[vbase + 32 * k] or 0)
            end
          end
        end
      end
    end
    for _, a in ipairs(ADDRS) do
      local o = emu.read(a, W)
      if o ~= mid[a] and not listed[a] and not IGNORE[a] and not (a <= s + 2 and a > s - 48) then diffs[#diffs + 1] = string.format("%04X fast %02X original %02X (was %02X)", a, mid[a], o, before[a]) end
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
emu.addMemoryCallback(function() send(LISTS[1]) end, emu.callbackType.exec, labels.FastUp1, labels.FastUp1, C, M)
emu.addMemoryCallback(function() send(LISTS[2]) end, emu.callbackType.exec, labels.FastUp2, labels.FastUp2, C, M)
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
  local l = string.format("upload list entries: %d the same in both, %d left out as already in video memory, %d left out as unused", up.sent, up.there, up.unused)
  print(l); log:write(l .. "\n")
  for n, c in pairs(bail) do local l = string.format("%s reached %d times", n, c); print(l); log:write(l .. "\n") end
  log:close()
end
