-- Time profile of the S-CPU, per executed address: master clocks from one instruction's
-- start to the next one's (so an instruction's time includes any DMA it starts).
-- Slow: it reads the emulator's state on every instruction.
-- PROF_FROM / PROF_TO: vblanks profiled (default: the whole run).  Writes PROF_PATH
-- (default OUT/prof.txt):  address count clocks P D DB   one line per address.
-- Report with tools/prof.py.
local C, M = emu.cpuType.snes, emu.memType.snesMemory
local cnt, clk, pf = {}, {}, {}
local last, last_t, total = nil, 0, 0
emu.addMemoryCallback(function(pc)
  if FRAME < (PROF_FROM or 0) or (PROF_TO and FRAME >= PROF_TO) then last = nil; return end
  local st = emu.getState()
  local t = st.masterClock
  if last then
    local d = t - last_t; if d < 0 then d = d + 4294967296 end
    clk[last] = clk[last] + d; total = total + d
  end
  local c = cnt[pc]
  if c then cnt[pc] = c + 1
  else cnt[pc] = 1; clk[pc] = 0; pf[pc] = st["cpu.ps"] | (st["cpu.d"] << 8) | (st["cpu.dbr"] << 24) end
  last, last_t = pc, t
end, emu.callbackType.exec, 0x000000, 0xFFFFFF, C, M)
local prev = on_end
function on_end()
  if prev then prev() end
  local f = assert(io.open(PROF_PATH or (OUT .. "/prof.txt"), "w"))
  f:write(string.format("# clocks %d\n", total))
  for a, c in pairs(cnt) do
    f:write(string.format("%06X %d %d %02X %04X %02X\n", a, c, clk[a], pf[a] & 0xFF, (pf[a] >> 8) & 0xFFFF, pf[a] >> 24))
  end
  f:close()
  print(string.format("profiled %.1f vblanks of S-CPU time", total / 357366))
end
