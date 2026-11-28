-- Does video memory hold the right graphics for every sprite of a wrestler whose pose changed?
-- For any ROM (the original, or one with the speed patch, which leaves out uploads of graphics
-- it takes to be there already).  Independent of the patch's bookkeeping: when the object loop
-- starts, this works out from the wrestler's record and the ROM's tables where each sprite's
-- graphics come from (the original's arithmetic); right after the vblank handler has sent his
-- list, it compares the 64 bytes of each half-sprite in video memory with the 64 bytes at
-- that source.
-- A list that was assigned but not made (the wrestler wasn't drawn) is left out: the original
-- sends whatever an earlier pose left in it.  Prints a summary; first mismatches go to OUT/vram.txt.
local C, M, V = emu.cpuType.snes, emu.memType.snesMemory, emu.memType.snesVideoRam
local RECS = {0x0A79, 0x0B7D, 0x0C81, 0x0D85}
local LISTS = {[0x10CA] = 0xC13ABD, [0x112C] = 0xC13C75}     -- list -> the instruction after its last transfer
local function rw(a) return emu.readWord(a, M) end
local pending = {}
local st = {lists = 0, notmade = 0, pieces = 0, wrong = 0, leftout = 0}
local log
emu.addMemoryCallback(function()
  for _, rec in ipairs(RECS) do
    local list = rw(rec + 0xA6)
    if LISTS[list] then
      local e = 0xDB8002 + rw(rec + 0xB0) * 4
      local ptr = rw(e) | (emu.read(e + 2, M) << 16); local cnt = emu.read(e + 3, M)
      local items = {}
      for i = 0, cnt - 1 do
        local w = rw(ptr + 2 * i)
        local base = rw(rec + 0xC6 + 2 * ((w >> 8) & 0xF))
        local src = ((base << 8) + rw(0xC1A99A + 2 * (w & 0xFF))) & 0xFFFFFF
        local k = i < 8 and i or 16 + (i - 8)
        items[#items + 1] = {k, src, i, w}
        items[#items + 1] = {k + 8, (src & 0xFF0000) | ((src & 0xFFFF) | 0x0200), i, w}
      end
      pending[list] = {rec = rec, vbase = rw(rec + 0xA8), items = items, pose = rw(rec + 0xB0)}
    end
  end
end, emu.callbackType.exec, 0xC11830, 0xC11830, C, M)
for list, after in pairs(LISTS) do
  emu.addMemoryCallback(function()
    local p = pending[list]; pending[list] = nil
    if not p then return end
    -- was the list made for this pose?  every entry is the source worked out above, or zero
    local zeros = 0
    for _, it in ipairs(p.items) do
      local a = list + 3 * it[1]
      local e = rw(a) | (emu.read(a + 2, M) << 16)
      if e == 0 then zeros = zeros + 1 elseif e ~= it[2] then st.notmade = st.notmade + 1; return end
    end
    st.lists = st.lists + 1; st.leftout = st.leftout + zeros
    for _, it in ipairs(p.items) do
      st.pieces = st.pieces + 1
      local va = (p.vbase + 32 * it[1]) * 2
      for b = 0, 63 do
        if emu.read((va + b) & 0xFFFF, V) ~= emu.read(it[2] + b, M) then
          st.wrong = st.wrong + 1
          if st.wrong <= 40 then
            log = log or io.open(OUT .. "/vram.txt", "w")
            log:write(string.format("vblank %d wrestler %04X pose %04X sprite %d (word %04X) entry %d: video memory at %04X is not the graphics at %06X\n", FRAME, p.rec, p.pose, it[3], it[4], it[1], va // 2, it[2])); log:flush()
          end
          break
        end
      end
    end
  end, emu.callbackType.exec, after, after, C, M)
end
local prev = on_end
function on_end()
  if prev then prev() end
  print(string.format("VRAM: %d lists sent, %d half-sprites checked against their graphics, %d wrong; %d of them had been left out of the list; %d lists not made", st.lists, st.pieces, st.wrong, st.leftout, st.notmade))
  if log then log:close() end
end
