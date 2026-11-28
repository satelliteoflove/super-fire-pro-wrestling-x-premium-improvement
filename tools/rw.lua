-- What a routine reads and writes in low RAM ($0000-$1FFF), and which of the things the
-- sprite code writes are read again by other code before being written over.
--
-- REGIONS (set by an earlier --lua file, or the default below) is a list of
-- {name, entry address, exit address}: a region is active from the instruction at its entry
-- to the instruction at its exit (an RTS/RTL).  Accesses made while the NMI handler runs are
-- left out.  Writes OUT/rw.txt:
--   W name addr count        addresses the region wrote
--   R name addr count        addresses the region read before writing them in that call (inputs)
--   L addr pc count          addr was last written inside the first region and then read by
--                            code at pc outside it (the value is live after the routine)
local C, M = emu.cpuType.snes, emu.memType.snesMemory
REGIONS = REGIONS or {
  {"draw",   0xC10BF5, 0xC10C0E},
  {"single", 0xC118E7, 0xC11A46},
  {"pair",   0xC11CB8, 0xC123C2},
  {"ref",    0xC13794, nil},       -- exit filled in from the first RTS seen after entry (see below)
}
local active, nactive = {}, 0
local W, R, wrote = {}, {}, {}
for i, r in ipairs(REGIONS) do W[i] = {}; R[i] = {}; wrote[i] = {} end
local in_nmi = false
local dirty, L = {}, {}
local outer = false
emu.addMemoryCallback(function() in_nmi = true end, emu.callbackType.exec, 0x80D1FE, 0x80D1FE, C, M)
emu.addMemoryCallback(function() in_nmi = false end, emu.callbackType.exec, 0x80D31B, 0x80D31B, C, M)
for i, r in ipairs(REGIONS) do
  emu.addMemoryCallback(function() if not active[i] then active[i] = true; nactive = nactive + 1; wrote[i] = {}; if i == 1 then outer = true end end end,
    emu.callbackType.exec, r[2], r[2], C, M)
  if r[3] then
    emu.addMemoryCallback(function() if active[i] then active[i] = false; nactive = nactive - 1; if i == 1 then outer = false end end end,
      emu.callbackType.exec, r[3], r[3], C, M)
  end
end
-- the referee routine has several exits: end the region when the object loop gets control back
emu.addMemoryCallback(function() for i, r in ipairs(REGIONS) do if not r[3] and active[i] then active[i] = false; nactive = nactive - 1 end end end,
  emu.callbackType.exec, 0xC11884, 0xC11884, C, M)

emu.addMemoryCallback(function(addr, value)
  addr = addr & 0x1FFF
  if in_nmi then dirty[addr] = nil; return end
  if nactive > 0 then
    for i = 1, #REGIONS do if active[i] then W[i][addr] = (W[i][addr] or 0) + 1; wrote[i][addr] = true end end
  end
  if outer then dirty[addr] = true else dirty[addr] = nil end
end, emu.callbackType.write, 0x0000, 0x1FFF, C, emu.memType.snesWorkRam)
emu.addMemoryCallback(function(addr, value)
  if in_nmi then
    addr = addr & 0x1FFF
    if dirty[addr] then
      local pc = 0x80D1FE
      if addr < 0x100 then local s = emu.getState(); pc = (s["cpu.k"] << 16) | s["cpu.pc"] end
      local k = addr * 16777216 + pc; L[k] = (L[k] or 0) + 1
    end
    return
  end
  addr = addr & 0x1FFF
  if nactive > 0 then
    for i = 1, #REGIONS do if active[i] and not wrote[i][addr] then R[i][addr] = (R[i][addr] or 0) + 1 end end
  end
  if not outer and dirty[addr] then
    local s = emu.getState()
    local pc = (s["cpu.k"] << 16) | s["cpu.pc"]
    local k = addr * 16777216 + pc; L[k] = (L[k] or 0) + 1
  end
end, emu.callbackType.read, 0x0000, 0x1FFF, C, emu.memType.snesWorkRam)

function on_end()
  local f = io.open(RW_PATH or (OUT .. "/rw.txt"), "w")
  for i, r in ipairs(REGIONS) do
    local ks = {}; for a in pairs(W[i]) do ks[#ks + 1] = a end; table.sort(ks)
    for _, a in ipairs(ks) do f:write(string.format("W %s %04X %d\n", r[1], a, W[i][a])) end
    ks = {}; for a in pairs(R[i]) do ks[#ks + 1] = a end; table.sort(ks)
    for _, a in ipairs(ks) do f:write(string.format("R %s %04X %d\n", r[1], a, R[i][a])) end
  end
  local ks = {}; for k in pairs(L) do ks[#ks + 1] = k end; table.sort(ks)
  for _, k in ipairs(ks) do f:write(string.format("L %04X %06X %d\n", k // 16777216, k % 16777216, L[k])) end
  f:close()
end
