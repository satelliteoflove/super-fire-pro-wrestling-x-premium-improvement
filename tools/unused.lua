-- Which low RAM ($0000-$1FFF) does the game never use?  Records, for every address, which
-- instructions read or write it.  An instruction that touches more than 1,024 different
-- addresses is taken for a clearing loop and its accesses don't count as use.
-- Writes OUT/unused.txt: the ranges nothing but clearing loops touched, 8 bytes or longer.
local C, W = emu.cpuType.snes, emu.memType.snesWorkRam
local by_pc, addr_pcs = {}, {}
local function note(addr)
  addr = addr & 0x1FFF
  local s = emu.getState(); local pc = (s["cpu.k"] << 16) | s["cpu.pc"]
  local t = addr_pcs[addr]; if not t then t = {}; addr_pcs[addr] = t end
  if not t[pc] then
    t[pc] = true
    by_pc[pc] = (by_pc[pc] or 0) + 1
  end
end
emu.addMemoryCallback(note, emu.callbackType.read, 0x0000, 0x1FFF, C, W)
emu.addMemoryCallback(note, emu.callbackType.write, 0x0000, 0x1FFF, C, W)
local prev = on_end
function on_end()
  if prev then prev() end
  local f = io.open(OUT .. "/unused.txt", "w")
  local start
  for a = 0, 0x2000 do
    local used = false
    if a < 0x2000 and addr_pcs[a] then for pc in pairs(addr_pcs[a]) do if by_pc[pc] <= 1024 then used = true; break end end end
    if a == 0x2000 then used = true end
    if not used and not start then start = a end
    if used and start then if a - start >= 8 then f:write(string.format("%04X-%04X %d\n", start, a - 1, a - start)) end; start = nil end
  end
  f:close()
end
