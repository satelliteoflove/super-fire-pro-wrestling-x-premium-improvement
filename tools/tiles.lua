-- Does skipping empty tile uploads ever show?  For a ROM with the patch's vblank routine.
--
-- When a wrestler's pose changes, the vblank handler sends 32 pieces of 64 bytes (two 8x8
-- tiles each) to his part of video memory.  The patch skips the pieces whose list entry is
-- zero, so those tiles keep what they had, where the original would have written something
-- else to them.  That is only right if no sprite on screen uses such a tile.  This script
-- marks the tiles of every skipped piece as "not what the original has", unmarks them when a
-- piece is sent there, and after each upload looks at every sprite in the table for a marked
-- tile.  Writes OUT/tiles.txt and prints the counts.
local C, M, W = emu.cpuType.snes, emu.memType.snesMemory, emu.memType.snesWorkRam
local marked = {}                 -- by tile (video memory word address / 16)
local skipped, sent, uploads, looks, bad = 0, 0, 0, 0, 0
local log = io.open(OUT .. "/tiles.txt", "w")
local function list(vbase_addr, first)
  local base = emu.readWord(vbase_addr, M)
  if base == 0 then return end
  uploads = uploads + 1
  for k = 0, 31 do
    local a = first + 3 * k
    local zero = emu.read(a, M) == 0 and emu.read(a + 1, M) == 0 and emu.read(a + 2, M) == 0
    local t = ((base + 32 * k) & 0x7FFF) >> 4
    if zero then skipped = skipped + 1 else sent = sent + 1 end
    marked[t] = zero or nil; marked[t + 1] = zero or nil
  end
end
local function on(addr, fn) emu.addMemoryCallback(fn, emu.callbackType.exec, addr, addr, C, M) end
on(0xC1390C, function() list(0x10C8, 0x10CA) end)
on(0xC13ABF, function() list(0x112A, 0x112C) end)
-- after the uploads: every sprite in the table that can be on screen
on(0xC143CD, function()
  local st = emu.getState()
  local base, off = st["ppu.oamBaseAddress"], st["ppu.oamAddressOffset"]
  looks = looks + 1
  for n = 0, 127 do
    local a = 0x017E + 4 * n
    local y = emu.read(a + 1, M)
    if not (y >= 224 and y <= 240) then
      local tile, attr = emu.read(a + 2, M), emu.read(a + 3, M)
      local hi = (emu.read(0x037E + (n >> 2), M) >> ((n & 3) * 2)) & 3
      local big = hi & 2 ~= 0
      local cells = big and {0, 1, 16, 17} or {0}
      for _, d in ipairs(cells) do
        local t = ((tile & 0xF0) + (d & 0xF0)) & 0xF0 | ((tile + d) & 0x0F)
        local w = (base + (t << 4) + ((attr & 1) ~= 0 and off or 0)) & 0x7FFF
        if marked[w >> 4] then
          bad = bad + 1
          if bad <= 40 then log:write(string.format("vblank %d: sprite %d (x %d, y %d, tile %02X, attr %02X) uses a tile that was skipped\n", FRAME, n, emu.read(a, M), y, tile, attr)) end
        end
      end
    end
  end
end)
local prev = on_end
function on_end()
  if prev then prev() end
  local l = string.format("%d uploads: %d pieces sent, %d skipped; sprite tables looked at: %d; sprites using a skipped tile: %d", uploads, sent, skipped, looks, bad)
  print(l); log:write(l .. "\n"); log:close()
end
