-- Exact time profile like tools/prof.lua, but kept apart for passes of the game loop that ran
-- long (took more than one vblank) and passes that were on time.  A pass's time is counted
-- from the start of the vblank handler before it to the end of its work ($80:D1CF), so the
-- handler's tile uploads are in it; the wait for vblank is not.
-- PROF_FROM / PROF_TO: the vblanks profiled (the callback on every instruction is only there
-- between them, so the run gets to PROF_FROM at full speed).
-- Writes OUT/prof_late.txt and OUT/prof_ontime.txt in prof.lua's format (tools/prof.py reads
-- them), and prints how many passes went into each.
local C, M = emu.cpuType.snes, emu.memType.snesMemory
local tot = {late = {cnt = {}, clk = {}, n = 0, sum = 0}, ontime = {cnt = {}, clk = {}, n = 0, sum = 0}}
local pf = {}
local cur_cnt, cur_clk = {}, {}
local last, last_t = nil, 0
local counting, in_work, nmis = false, false, 0
local function step(pc)
  local st = emu.getState()
  local t = st.masterClock
  if last and counting then
    local d = t - last_t; if d < 0 then d = d + 4294967296 end
    cur_clk[last] = (cur_clk[last] or 0) + d
    cur_cnt[last] = (cur_cnt[last] or 0) + 1
  end
  if not pf[pc] then pf[pc] = st["cpu.ps"] | (st["cpu.d"] << 8) | (st["cpu.dbr"] << 24) end
  if pc == 0x80D1FE then                       -- vblank handler
    if in_work then nmis = nmis + 1 else counting = true; cur_cnt, cur_clk = {}, {} end
  elseif pc == 0x80D1D9 then                   -- a pass begins
    in_work = true; nmis = 0
  elseif pc == 0x80D1CF then                   -- its work is done
    if in_work and counting then
      local b = nmis > 0 and tot.late or tot.ontime
      b.n = b.n + 1
      for a, c in pairs(cur_clk) do b.clk[a] = (b.clk[a] or 0) + c; b.cnt[a] = (b.cnt[a] or 0) + cur_cnt[a]; b.sum = b.sum + c end
    end
    in_work = false; counting = false
  end
  last, last_t = pc, t
end
local ref
local prevf = on_frame
function on_frame(n)
  if prevf then prevf(n) end
  if n == (PROF_FROM or 0) and not ref then ref = emu.addMemoryCallback(step, emu.callbackType.exec, 0x000000, 0xFFFFFF, C, M) end
  if PROF_TO and n == PROF_TO and ref then emu.removeMemoryCallback(ref, emu.callbackType.exec, 0x000000, 0xFFFFFF, C, M); ref = false end
end
local prev = on_end
function on_end()
  if prev then prev() end
  for name, b in pairs(tot) do
    local f = assert(io.open(OUT .. "/prof_" .. name .. ".txt", "w"))
    f:write(string.format("# clocks %d\n", b.sum))
    for a, c in pairs(b.cnt) do f:write(string.format("%06X %d %d %02X %04X %02X\n", a, c, b.clk[a], pf[a] & 0xFF, (pf[a] >> 8) & 0xFFFF, pf[a] >> 24)) end
    f:close()
    print(string.format("LATEPROF %s: %d passes, %.3f of a vblank each", name, b.n, b.n > 0 and b.sum / b.n / 357366 or 0))
  end
end
