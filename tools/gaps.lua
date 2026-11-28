-- The sprite size bits are staged a word per sprite at $039E + 4n; this looks at the two
-- bytes after each of those words ($03A0 + 4n, $03A1 + 4n), which the sprite code never
-- sets: does anything read or write them?  Writes OUT/gaps.txt: R or W, the address of the
-- instruction, how often, and the first address and vblank it happened at.
local C, W = emu.cpuType.snes, emu.memType.snesWorkRam
local seen = {}
local function note(kind, addr)
  addr = addr & 0x1FFF
  if (addr - 0x039E) % 4 < 2 then return end
  local s = emu.getState(); local pc = (s["cpu.k"] << 16) | s["cpu.pc"]
  local k = kind .. string.format(" %06X", pc)
  local e = seen[k]; if not e then e = {0, addr, FRAME}; seen[k] = e end
  e[1] = e[1] + 1
end
emu.addMemoryCallback(function(a) note("R", a) end, emu.callbackType.read, 0x039E, 0x059D, C, W)
emu.addMemoryCallback(function(a) note("W", a) end, emu.callbackType.write, 0x039E, 0x059D, C, W)
local prev = on_end
function on_end()
  if prev then prev() end
  local f = io.open(OUT .. "/gaps.txt", "w")
  for k, e in pairs(seen) do f:write(string.format("%s %d times, first $%04X at vblank %d\n", k, e[1], e[2], e[3])) end
  f:close()
end
