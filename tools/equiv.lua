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
local SIZE = 0x2000
local IGNORE = {}
for _, r in ipairs(EQUIV_IGNORE or {{0x82, 0x83}, {0x88, 0x8B}, {0xB6, 0xB9}, {0xBE, 0xBF}}) do for a = r[1], r[2] do IGNORE[a] = true end end
local labels = {}
for line in io.lines(EQUIV_SYM) do local n, a = line:match("^(%S+) (%x+)$"); if n then labels[n] = tonumber(a, 16) end end
local log = io.open(OUT .. "/equiv.txt", "w")
local stats = {}
local function snap() local t = {}; for a = 0, SIZE - 1 do t[a] = emu.read(a, W) end; return t end
local function sp() return emu.getState()["cpu.sp"] end

local function watch(name)
  local st = {calls = 0, bad = 0, bails = 0}; stats[name] = st
  local before, mid, x0
  emu.addMemoryCallback(function()
    before = snap(); x0 = emu.getState()["cpu.x"]
  end, emu.callbackType.exec, labels["T_" .. name .. "_before"], labels["T_" .. name .. "_before"], C, M)
  emu.addMemoryCallback(function()
    mid = snap()
    for a = 0, SIZE - 1 do if mid[a] ~= before[a] then emu.write(a, before[a], W) end end
  end, emu.callbackType.exec, labels["T_" .. name .. "_mid"], labels["T_" .. name .. "_mid"], C, M)
  emu.addMemoryCallback(function()
    if not mid then return end
    st.calls = st.calls + 1
    local s = sp(); local diffs = {}
    for a = 0, SIZE - 1 do
      local o = emu.read(a, W)
      if o ~= mid[a] and not IGNORE[a] and not (a <= s and a > s - 48) then diffs[#diffs + 1] = string.format("%04X fast %02X original %02X (was %02X)", a, mid[a], o, before[a]) end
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
  if n:match("_bail%a?$") or n:match("_orig$") then bail[n] = 0; emu.addMemoryCallback(function() bail[n] = bail[n] + 1 end, emu.callbackType.exec, a, a, C, M) end
end
function on_end()
  for name, st in pairs(stats) do
    local l = string.format("%s: %d calls compared, %d differed", name, st.calls, st.bad)
    print(l); log:write(l .. "\n")
  end
  for n, c in pairs(bail) do local l = string.format("%s reached %d times", n, c); print(l); log:write(l .. "\n") end
  log:close()
end
