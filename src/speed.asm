; Speed patch for Super Fire Pro Wrestling X Premium: faster sprite table building.
; Assembled with asar over the original ROM or the translated one (tools/build.py).
;
; Rule for everything in here: the game's output must not change.  A fast routine either
; produces exactly what the original would have, or hands the work to the original.
;
; -DTEST=1 builds the checking ROM: each fast routine is followed by the original one on the
; same input, and tools/equiv.lua compares what the two wrote.

hirom

if not(defined("TEST"))
  !TEST = 0
endif

; ---- the original code this hooks into or falls back on
!ObjSingle      = $18E7       ; one figure (addresses in bank $C1, where all of this runs)
!ObjSingleLoop  = $1943       ; ... its per-sprite loop: Y = index into the figure's lists
!HookSingle     = $C11894     ; JSR $18E7 in the object loop
!ObjPair        = $1CB8       ; two figures in a hold, drawn interleaved by layer
!HookPair       = $C118A0     ; JSR $1CB8 in the object loop
; the original's six loops in $1CB8 (figure A then B, for layers 0, 1, 2): Y = list index
!PairLoopA0     = $1D6E
!PairLoopB0     = $1E7C
!PairLoopA1     = $1F8A
!PairLoopB1     = $2098
!PairLoopA2     = $21A6
!PairLoopB2     = $22B4

; ---- the list of objects to draw ($C1:17E1): up to five (four wrestlers and the referee) from
;      the pointers at $0FF5, those in use, sorted by depth ($AE of the record), deepest first
!ObjSort        = $17E1
!HookSort       = $C10C01     ; JSR $17E1
!ObjList  = $10BC
!SortKey  = $B8               ; (the original's scratch too)

; ---- the same two routines for figures outside the ring ($6F of the record, bit 6)
!ObjSingleOut   = $1A47
!ObjSingleOutLoop = $1A9F
!HookSingleOut  = $C118AE     ; JSR $1A47 in the object loop
!ObjPairOut     = $23C3
!HookPairOut    = $C118BE     ; JSR $23C3 in the object loop
!PairOutLoopA0  = $2471
!PairOutLoopB0  = $2554
!PairOutLoopA1  = $2637
!PairOutLoopB1  = $2748
!PairOutLoopA2  = $2859
!PairOutLoopB2  = $296A

; ---- direct page variables of the original sprite code (names are ours)
!SaveS    = $2C               ; stack pointer, kept here while S is used as a spare register
!LastX    = $28               ; x and y of the sprite last worked on
!LastY    = $2A
!RopeXR   = $1C               ; the four numbers the ropes' priority test uses
!RopeXL   = $1E
!RopeYR   = $20
!RopeYL   = $22
!UpBase   = $8C               ; figure record + $C6
!Upload   = $8E               ; where to write the figure's tile upload list, or 0
!Attr     = $90
!Prio     = $92
!Flip     = $94
!FigX     = $96               ; figure position on screen
!FigY     = $98
!Tiles    = $9A               ; long pointer: one word per sprite (tile, kind, layer, flips)
!Offs     = $9D               ; long pointer: one word per sprite (x and y offsets, signed bytes)
!Count2   = $BA               ; sprites in the figure, times 2
; the second figure of a pair has the same set $14 higher, and its count at $BC
!B        = $14
!CountB2  = $BC
!OamPtr   = $DA               ; next free entry of the sprite table ($017E up)
; scratch the original code owns and nothing reads afterwards
!W        = $B6
!Layer    = $B6               ; pair only: the layer being drawn ($0000, $1000, $2000)
!KX       = $88
!KY       = $8A
!P92      = $B8
!P30      = $BE

; ---- memory of what was drawn on the pass before, to skip drawing a figure again when nothing
;      about it has changed.  It lives in the two unused bytes after each staged size word
;      ($03A0 + 4n): 32 words for each of the four wrestlers, a word every four bytes.
!Cache    = $03A0
!Gen      = !Cache+(31*4)     ; counts passes of the game loop (in the first wrestler's block, past what it uses)
!C_gen    = !Cache            ; the pass this was drawn on
!C_mode   = !Cache+4          ; 0 = drawn alone; else the other figure of the hold (its record + $C6)
!C_start  = !Cache+8          ; where in the sprite table it started; 0 = nothing usable here
!C_key    = !Cache+12         ; 8 words: $90-$9F as the figure setup left them
!C_rope   = !Cache+44         ; 4 words: the ropes' numbers
!C_end    = !Cache+60         ; what drawing it left: the table pointer, and the last sprite's x and y
!C_lastx  = !Cache+64
!C_lasty  = !Cache+68
!C_pend   = !Cache+72         ; the table pointer it started at, while it is being drawn
!EdgeRet  = $82               ; where the off-screen sprite code goes back to (scratch, free once the upload list is done)
!C_first  = !Cache+92         ; 3 words: the figure's first table entry and its staged size
; tile uploads: what is in video memory for the wrestler, as far as is known
!C_utiles = !Cache+104        ; the sprite list (address) of the pose his tiles were last listed for
!C_ubc    = !Cache+108        ; low byte: that list's bank.  High byte: twice its sprite count, with bit 7
                              ; set until the list has been sent; 0 = nothing known
!DrawHist = !Cache+112        ; bit 0: the match's drawing code has run this pass; bit 1: and on the pass before
!PlainA   = !Cache+116        ; not 0: every sprite of the figure is wholly on the screen and gets the figure's
!PlainB   = !Cache+120        ; own priority (BoxCheck), so the short loop will do.  B: the second figure of a hold
!FarA     = !Cache+$100+124   ; not 0: every sprite of the figure is off the screen's left or right side
!OutMode  = !Cache+$100+112   ; the hold routine: 0 = in the ring, 1 = a hold outside it, 2 = one figure outside it
!SaveP1   = !Cache+$100+116   ; what the two priority words held before a hold outside the ring
!SaveP2   = !Cache+$100+120
!OldTiles = $88               ; (long pointer and count while a list is being made)
!OldCount2 = $B6
; a hold being drawn (words past what the second wrestler's block uses)
!SortA    = !Cache+$80+112    ; not 0: the figure's sprite list is in layer order (LayerOrder, below)
!SortB    = !Cache+$80+116
!IdxA     = !Cache+$80+120    ; how far into its list each figure has got
!IdxB     = !Cache+$80+124
!C_sgen   = !Cache+76         ; shadows: the pass the wrestler's shadow table was last filled on,
!C_sshape = !Cache+80         ; and from what: the shape, the flip, the place on screen
!C_sflip  = !Cache+84
!C_soff   = !Cache+88

; ---- tables in bank $81 (data bank while the sprite code runs)
!SlotAttr = $A91E             ; word per sprite of a figure: its tile number
!SlotUp   = $A93E             ; word per sprite: offset of its entry in the upload list
!GfxOffs  = $A99A

; ---- the referee ($C1:3794: his own routine, his sprite list is in RAM)
!ObjRef         = $3794
!ObjRefLoop     = $37D0       ; ... its per-sprite loop: Y = list pointer, $B8 = sprites left, $BA = slot index
!HookRef        = $C11881     ; JSR $3794 in the object loop
!RefLeft  = $B8
!RefSlot  = $BA
!RefAttr  = $8A               ; the original leaves the last sprite's attribute word here
!RefKX    = $88               ; ours
!RefKY    = $B6
!RefY     = $BE
!RefKX8   = $82               ; x constant for 8x8 sprites
!RefXE    = $8A               ; what turns an x offset byte into a number to add (until the end, when !RefAttr is set)

; ---- end of a pass ($80:DCFC): the sprites' size bits, a word each at $039E up, packed
;      four to a byte into the table the PPU gets ($037E-$039D)
!HookPack       = $C0DD15     ; LDX #$059E : LDY #$0020, then the loop
!PackLoop       = $80DD1B
!PackAfter      = $80DD38     ; its RTS

; ---- vblank: new tiles for a wrestler whose pose changed ($C1:38F3 on).  Two wrestlers a
;      vblank at most, each with a list of 32 sources (3 bytes each: address, bank) for 32
;      transfers of 64 bytes, one after another in video memory.
!HookUp1        = $C13914     ; STA $2116 : LDA #$10C9 : TCS : SEP #$20, then the 32 transfers
!UpAfter1       = $C13ABD
!HookUp2        = $C13AC7     ; the same for the second list ($112B)
!UpAfter2       = $C13C75

; ---- $C1:0B1E works out where a wrestler's graphics are (a word per sprite kind at $C6-$D7
;      of his record) and leaves $104C not 0 if any of them changed
!HookBases      = $C10BEF     ; LDA #$EE88 : STA $D6,X : RTS, its end

; ---- shadows ($C5:6AAD builds one wrestler's window table, 32 lines)
!HookShadow     = $C56AC5     ; LDA $B4,X : STA $90, then the loop over the lines
!ShadowLoop     = $C56AC9     ; ... the original loop
!ShadowAfter    = $C56B2A     ; ... and what follows it
!ShOff    = $8C               ; wrestler's x on screen, less $80
!ShFlip   = $90
!ShTable  = $8A               ; where the table goes (bank $7E)
!ShBlank  = $92               ; ours: the table entry for a line with no shadow on it
!ShOff8   = $96               ; ours: !ShOff as a byte

; =========================================================================================
org !HookShadow
if !TEST
      JML TestShadow
else
      JML FastShadow
endif
org !ShadowAfter
T_shadow_after:

if !TEST
  org !HookSingle
      JSR TestSingle
  org !HookPair
      JSR TestPair
  org !HookRef
      JSR TestRef
  org !HookSingleOut
      JSR TestSingleOut
  org !HookPairOut
      JSR TestPairOut
  org !HookPack
      JML TestPack
else
  org !HookSingle
      JSR FastSingle
  org !HookPair
      JSR FastPair
  org !HookRef
      JSR FastRef
  org !HookSingleOut
      JSR FastSingleOut
  org !HookPairOut
      JSR FastPairOut
  org !HookPack
      JML FastPack
endif
org !HookSort
if !TEST
      JSR TestSort
else
      JSR FastSort
endif
org !PackAfter
T_pack_after:
org !HookBases
      JMP BasesHook
org !HookUp1
      JML FastUp1
org !HookUp2
      JML FastUp2

org $C16F03
; -----------------------------------------------------------------------------------------
; One sprite, written straight into the table.  X = table pointer, Y = list index.
; kind: 0 = 16x16, 1 = 16x16 with the extra palette bit (kinds 5 and 6), 2 = 8x8 (kind 8).
; flip: figure mirrored left to right.  Falls out of the bottom with the sprite stored.
; Anything unusual (off the screen's edge) goes to ?bail with nothing stored for this sprite.
macro Sprite(kind, flip, bail, d)
      TSC                     ; the sprite's word from the tile list: keep its own flip bits,
      AND #$C000              ; add the tile number that goes with its place in the figure
    if <flip>
      EOR #$4000
    endif
      ORA !SlotAttr,Y
    if <kind> == 1
      ORA #$0200
    endif
      TCS
      LDA [!Offs+<d>],Y
      XBA
      AND #$00FF
      EOR #$0080
      CLC
      ADC !KY
    if <kind> == 2
      CLC
      ADC #$0004
    endif
      CMP #$00F0
      BCS ?out
      STA !LastY
      LDA [!Offs+<d>],Y
      AND #$00FF
    if <flip>
      EOR #$FF7F
    else
      EOR #$0080
    endif
      ADC !KX                 ; carry is clear: the compare above
    if <kind> == 2
      CLC
      ADC #$0004
    endif
      CMP #$0100
      BCC ?in
?out: LDA.w #?ret             ; partly or wholly off the screen: the long way, then back here
      STA !EdgeRet
    if <d> == 0
      JMP EdgeA<flip>
    else
      JMP EdgeB<flip>
    endif
?in:  STA !LastX
      STA $00,X
      ADC #$0010              ; carry clear again
      LSR A
      ; in front of the ropes or behind them: the original's test, instruction for instruction
      CMP !RopeXR
      BCC ?left
      SBC !LastY
      ADC !RopeYR
      BMI ?p92
?p30: LDA !LastY
      STA $01,X
      TSC
      ORA !P30
      BRA ?attr
?left:
      CMP !RopeXL
      BCS ?p92
      ADC !LastY
      CMP !RopeYL
      BCC ?p30
?p92: LDA !LastY
      STA $01,X
      TSC
      ORA !P92
?attr:
      STA $02,X
    if <kind> == 2
      STZ $0220,X
    else
      LDA #$0002
      STA $0220,X
    endif
      INX
      INX
      INX
      INX
?ret:
endmacro

; The loop over a figure's sprites.  Ends at <done> with X = table pointer.
; d: 0 or !B (which figure's variables), count: its count variable, layered: 1 = only the
; sprites of layer !Layer (a pair), 0 = all of them.  sort: for a pair, the word that says
; the list is in layer order.  In: Y = where in the list to begin.
macro SpriteLoop(flip, done, bail, d, count, layered, sort)
?next:
      LDA [!Tiles+<d>],Y
      TCS
    if <layered>
      AND #$3000
      CMP !Layer
      BEQ ?hit
      LDA.w <sort>            ; not this layer's.  A list in layer order has no more of this
      BNE ?stop               ; layer; the next layer takes up from here
      INY
      INY
      CPY <count>
      BNE ?next
?stop:
      JMP <done>
?hit: TSC
    endif
      AND #$0F00
      CMP #$0500
      BCS ?other
?norm:
      %Sprite(0, <flip>, <bail>, <d>)
?step:
      INY
      INY
      CPY <count>
    if <layered>
      BEQ ?fin
      JMP ?next
?fin:
    else
      BNE ?next
    endif
      JMP <done>
?other:
      CMP #$0700
      BCC ?pal
      BEQ ?norm
      CMP #$0800
      BEQ ?small
      JMP <bail>
?pal:
      %Sprite(1, <flip>, <bail>, <d>)
      JMP ?step
?small:
      %Sprite(2, <flip>, <bail>, <d>)
      JMP ?step
endmacro

; The original's setup for a figure.  In: X = figure record.  Leaves Y = 0 undefined, X free.
macro FigSetup(d, count)
      TXA
      CLC
      ADC #$00C6
      STA !UpBase+<d>
      LDA $A6,X
      STA !Upload+<d>
      LDA $AA,X
      STA !Attr+<d>
      LDA $B2,X
      STA !Prio+<d>
      LDA $B4,X
      STA !Flip+<d>
      LDA $B6,X
      SEC
      SBC $0FA3
      STA !FigX+<d>
      LDA $B8,X
      SEC
      SBC $0FA5
      STA !FigY+<d>
      TXY
      LDA $B0,X
      ASL A
      ASL A
      TAX
      LDA $DB8005,X
      AND #$00FF
      ASL A
      STA <count>
      ADC $00AC,Y
      TAY
      LDA $DB8002,X
      STA !Tiles+<d>
      ADC $A8BC,Y
      STA !Offs+<d>
      SEP #$20
      LDA $DB8004,X
      STA !Tiles+2+<d>
      ADC #$00
      STA !Offs+2+<d>
      REP #$20
endmacro

; The tile upload list for a figure whose pose changed (UploadA / UploadB, further down).
; In: Y = the figure's block.  Clobbers X, Y, S and the sprite scratch.
macro Upload(routine)
      LDA.w #?ret
      STA !P30
      JMP <routine>
?ret:
endmacro

; What is the same for every sprite of a figure: !KX, !KY, !P92, !P30.  Keeps X and Y.
macro FigConsts(d)
      LDA !FigY+<d>
      SEC
      SBC #$0080
      STA !KY
      LDA !Flip+<d>
      AND #$3FFF
      ORA !Attr+<d>
      STA !P30
      ORA !Prio+<d>
      STA !P92
      LDA !P30
      ORA #$3000
      STA !P30
      LDA !FigX+<d>
      BIT !Flip+<d>
      BVS ?mir
      SEC
      SBC #$0080
      BRA ?set
?mir: CLC
      ADC #$0071
?set: STA !KX
endmacro

; -----------------------------------------------------------------------------------------
; Skipping a figure that hasn't changed.  A figure's sprites are a function of what the setup
; leaves in $90-$9F, the ropes' numbers and the place in the table it starts at.  When all of
; those are what they were on the pass before, and the figure was drawn in full then, its
; entries are still in the table from last time and only the pointer has to move on.
; Y = offset of the block for the figure whose record + $C6 is in !UpBase+d.
macro CacheBase(d)
      LDA !UpBase+<d>
      LDY #$0000
      CMP.w #$0B7D+$C6
      BCC ?ok
      LDY #$0080
      CMP.w #$0C81+$C6
      BCC ?ok
      LDY #$0100
      CMP.w #$0D85+$C6
      BCC ?ok
      LDY #$0180
?ok:
endmacro

macro KeyCmp(d, miss)
      LDA.b $96+<d> : CMP.w !C_key+12,Y : BNE <miss>
      LDA.b $98+<d> : CMP.w !C_key+16,Y : BNE <miss>
      LDA.b $9A+<d> : CMP.w !C_key+20,Y : BNE <miss>
      LDA.b $9C+<d> : CMP.w !C_key+24,Y : BNE <miss>
      LDA.b $9E+<d> : CMP.w !C_key+28,Y : BNE <miss>
      LDA.b $94+<d> : CMP.w !C_key+8,Y : BNE <miss>
      LDA.b $90+<d> : CMP.w !C_key,Y : BNE <miss>
      LDA.b $92+<d> : CMP.w !C_key+4,Y : BNE <miss>
endmacro

macro KeyPut(d)
      LDA.b $90+<d> : STA.w !C_key,Y
      LDA.b $92+<d> : STA.w !C_key+4,Y
      LDA.b $94+<d> : STA.w !C_key+8,Y
      LDA.b $96+<d> : STA.w !C_key+12,Y
      LDA.b $98+<d> : STA.w !C_key+16,Y
      LDA.b $9A+<d> : STA.w !C_key+20,Y
      LDA.b $9C+<d> : STA.w !C_key+24,Y
      LDA.b $9E+<d> : STA.w !C_key+28,Y
endmacro

; The first (or only) figure: drawn last pass, from the same place in the table, same ropes.
macro CacheCmpA(miss)
      LDA.w !Gen
      DEC A
      CMP.w !C_gen,Y
      BNE <miss>
      LDA !OamPtr
      CMP.w !C_start,Y
      BNE <miss>
      %KeyCmp(0, <miss>)
      LDA !RopeXR : CMP.w !C_rope,Y : BNE <miss>
      LDA !RopeXL : CMP.w !C_rope+4,Y : BNE <miss>
      LDA !RopeYR : CMP.w !C_rope+8,Y : BNE <miss>
      LDA !RopeYL : CMP.w !C_rope+12,Y : BNE <miss>
endmacro

macro CachePutA()
      LDA #$0000
      STA.w !C_start,Y        ; not usable until the figure has been drawn in full
      LDA !OamPtr
      STA.w !C_pend,Y
      %KeyPut(0)
      LDA !RopeXR : STA.w !C_rope,Y
      LDA !RopeXL : STA.w !C_rope+4,Y
      LDA !RopeYR : STA.w !C_rope+8,Y
      LDA !RopeYL : STA.w !C_rope+12,Y
endmacro

; What is known of a wrestler's tiles in video memory holds only while every pass since has
; come through here: any other routine may have listed new ones.  Y = his block.
macro Chain()
      LDA.w !Gen
      DEC A
      CMP.w !C_gen,Y
      BEQ ?ok
      LDA #$0000
      STA.w !C_ubc,Y
?ok:
endmacro

; Drawn in full: make the block usable.  Not if no sprite came of it, for then the last
; sprite's x and y are whatever they were before.
macro CacheDone()
      %CacheBase(0)
      LDA !OamPtr
      CMP.w !C_pend,Y
      BEQ ?no
      STA.w !C_end,Y
      LDA.w !C_pend,Y
      STA.w !C_start,Y
      TAX
      LDA $00,X
      STA.w !C_first,Y
      LDA $02,X
      STA.w !C_first+4,Y
      LDA.w $0220,X
      STA.w !C_first+8,Y
      LDA !LastX
      STA.w !C_lastx,Y
      LDA !LastY
      STA.w !C_lasty,Y
      LDA.w !Gen
      STA.w !C_gen,Y
?no:
endmacro

; The first entry is put back: the figure drawn before this one may have left the makings
; of a sprite there that it then dropped (they go where the next figure starts).
macro CacheHit()
      LDX !OamPtr
      LDA.w !C_first,Y
      STA $00,X
      LDA.w !C_first+4,Y
      STA $02,X
      LDA.w !C_first+8,Y
      STA.w $0220,X
      LDA.w !C_end,Y
      STA !OamPtr
      LDA.w !C_lastx,Y
      STA !LastX
      LDA.w !C_lasty,Y
      STA !LastY
      LDA.w !Gen              ; and it stands for the next pass too
      STA.w !C_gen,Y
endmacro

; A = pose number in, A = not 0 out if the pose's sprite list is in layer order.  Clobbers X, Y.
macro LayerOrder()
      TAY
      LSR A
      LSR A
      LSR A
      TAX
      TYA
      AND #$0007
      ASL A
      TAY
      LDA.l LayerOrderBits,X
      AND.w BitWords,Y
endmacro

; -----------------------------------------------------------------------------------------
; A figure on its own.  In: X = figure record.  Replaces $C1:18E7.
FastSingle:
      LDA $B4,X
      BPL +
.orig:
      JMP !ObjSingle          ; mirrored top to bottom: rare, the original can do it
+     STZ $81
      TSC
      STA !SaveS
      %FigSetup(0, !Count2)
      %CacheBase(0)
      LDA !Upload
      ORA.w !C_mode,Y         ; new tiles to list: that has to be done, and the sprites with it
      BEQ +
      JMP .miss
+     %CacheCmpA(.miss)
      JMP .hit
.miss:
      %Chain()
      %CachePutA()
      LDA #$0000
      STA.w !C_mode,Y
      JSL BoxCheckA
      LDA !Upload
      BEQ +
      %Upload(UploadA)
+     %FigConsts(0)
      LDX !OamPtr
      LDY #$0000
      LDA.w !PlainA
      BEQ +
      JML PlainSingle
+     LDA.w !FarA
      BEQ +
      LDY !Count2             ; wholly off to one side: only the last sprite leaves anything
      DEY
      DEY
+     BIT !Flip
      BVC +
      JMP .mirrored
+     %SpriteLoop(0, .done, .bail, 0, !Count2, 0, 0)
.mirrored:
      %SpriteLoop(1, .done, .bail, 0, !Count2, 0, 0)
.done:
      STX !OamPtr
      %CacheDone()
      LDA !SaveS
      TCS
      RTS
.bail:                        ; the original takes the figure from this sprite on
      STX !OamPtr
      JMP !ObjSingleLoop
.hit:
      %CacheHit()
      RTS

; -----------------------------------------------------------------------------------------
; Two figures in a hold.  In: X = one figure's record; $5B,X = the other's.  Replaces $C1:1CB8.
; The original goes through both sprite lists once per layer and draws the sprites of that
; layer: A's layer 0, B's layer 0, A's 1, B's 1, A's 2, B's 2.  Same order here, with a much
; shorter test for the sprites that aren't in the layer.
FastPair:
      LDA $B4,X
      BMI .orig
      LDY $5B,X
      LDA $00B4,Y
      BPL +
.orig:
      JMP !ObjPair
+     LDA #$0000
.go:  STA.w !OutMode          ; (FastPairOut comes in here)
      STZ $81
      TSC
      STA !SaveS
      LDA $5B,X
      STA $B8
      %FigSetup(0, !Count2)
      LDX $B8
      %FigSetup(!B, !CountB2)
      STZ !Layer
      %CacheBase(0)
      LDA !Upload
      ORA !Upload+!B
      BNE .missA
      LDA !UpBase+!B
      CLC
      ADC.w !OutMode
      CMP.w !C_mode,Y
      BNE .missA
      %CacheCmpA(.missA)
      BRA +
.missA:
      JMP .miss
+     %CacheBase(!B)          ; and the other figure: drawn with this one last pass, and the same now
      LDA.w !Gen
      DEC A
      CMP.w !C_gen,Y
      BNE .miss
      LDA !UpBase
      CLC
      ADC.w !OutMode
      CMP.w !C_mode,Y
      BNE .miss
      %KeyCmp(!B, .miss)
.hit:
      LDA.w !Gen
      STA.w !C_gen,Y
      JMP .hit2
.miss:
      %CacheBase(0)
      %Chain()
      %CachePutA()
      LDA !UpBase+!B
      CLC
      ADC.w !OutMode
      STA.w !C_mode,Y
      %CacheBase(!B)
      %Chain()
      LDA #$0000
      STA.w !C_start,Y
      LDA !UpBase
      CLC
      ADC.w !OutMode
      STA.w !C_mode,Y
      LDA.w !Gen
      STA.w !C_gen,Y
      %KeyPut(!B)
      JSL BoxCheckA
      JSL BoxCheckB
      ; The tile upload lists, whole.  (The original adds to them sprite by sprite as it draws.)
      LDA !Upload
      BEQ +
      %CacheBase(0)
      %Upload(UploadA)
+     LDA !Upload+!B
      BEQ +
      %CacheBase(!B)
      %Upload(UploadB)
+     STZ !Layer
      ; Most poses have their sprites in layer order already.  Such a list is gone through
      ; once, a layer's worth at a time; any other is searched from the top for each layer.
      LDA !UpBase
      SEC
      SBC #$00C6
      TAX
      LDA $B0,X
      %LayerOrder()
      STA.w !SortA
      LDX $B8
      LDA $B0,X
      %LayerOrder()
      STA.w !SortB
      STZ.w !IdxA
      STZ.w !IdxB
.layer:
      LDA.w !OutMode
      BEQ .in
      CMP #$0002
      BEQ .one
      LDA #$3000              ; a hold outside the ring: layer 0 goes in front of everything;
      LDX !Layer              ; on the other two the ropes decide between that and $2000
      BEQ +
      LDA #$2000
+     STA !Prio
      STA !Prio+!B
      BRA .in
.one: LDA #$3000              ; one figure outside the ring: $3000, $2000, $1000 by layer
      SEC                     ; (FastSingleOut has seen to the ropes)
      SBC !Layer
      STA !Prio
.in:  LDY.w !IdxA
      BEQ +
      CPY !Count2
      BNE +
      JMP .figB               ; all of its sprites are drawn
+     %FigConsts(0)
      LDX !OamPtr
      LDA.w !PlainA
      BEQ +
      JML PlainPairA
+     BIT !Flip
      BVC +
      JMP .mirA
+     %SpriteLoop(0, .doneA, .bailA, 0, !Count2, 1, !SortA)
.mirA:
      %SpriteLoop(1, .doneA, .bailA, 0, !Count2, 1, !SortA)
.doneA:
      STX !OamPtr
      LDA.w !SortA
      BEQ .figB
      STY.w !IdxA
.figB:
      LDA.w !OutMode
      CMP #$0002
      BNE +
      JMP .nextL              ; a figure on its own
+     LDY.w !IdxB
      BEQ +
      CPY !CountB2
      BNE +
      JMP .nextL
+     %FigConsts(!B)
      LDX !OamPtr
      LDA.w !PlainB
      BEQ +
      JML PlainPairB
+     BIT !Flip+!B
      BVC +
      JMP .mirB
+     %SpriteLoop(0, .doneB, .bailB, !B, !CountB2, 1, !SortB)
.mirB:
      %SpriteLoop(1, .doneB, .bailB, !B, !CountB2, 1, !SortB)
.doneB:
      STX !OamPtr
      LDA.w !SortB
      BEQ .nextL
      STY.w !IdxB
.nextL:
      LDA !Layer
      CLC
      ADC #$1000
      STA !Layer
      CMP #$3000
      BEQ +
      JMP .layer
+     %CacheDone()
      LDA.w !OutMode
      BEQ +
      JMP OutEnd
+     LDA !SaveS
      TCS
      RTS
.hit2:
      %CacheBase(0)
      %CacheHit()
      LDA.w !OutMode
      BEQ +
      JMP OutHit
+     RTS
.bailA:                       ; the original takes over in the same loop, at the same sprite
      STX !OamPtr
      LDA.w !OutMode
      BEQ +
      STY !EdgeRet
      JMP OutBailA
+     LDA !Layer
      BNE +
      JMP !PairLoopA0
+     CMP #$1000
      BNE +
      JMP !PairLoopA1
+     JMP !PairLoopA2
.bailB:
      STX !OamPtr
      LDA.w !OutMode
      BEQ +
      JMP OutBailB
+     LDA !Layer
      BNE +
      JMP !PairLoopB0
+     CMP #$1000
      BNE +
      JMP !PairLoopB1
+     JMP !PairLoopB2

if !TEST
; The checking ROM: fast routine first, then the original on the same input.  tools/equiv.lua
; takes a copy of low RAM at each T_ label, puts the first copy back before the original runs,
; and compares the other two.
TestSingle:
      PHX
T_single_before:
      NOP
      JSR FastSingle
T_single_mid:
      NOP
      LDA $01,S
      TAX
      JSR !ObjSingle
T_single_after:
      NOP
      PLX
      RTS
TestPair:
      PHX
T_pair_before:
      NOP
      JSR FastPair
T_pair_mid:
      NOP
      LDA $01,S
      TAX
      JSR !ObjPair
T_pair_after:
      NOP
      PLX
      RTS
TestRef:
      PHX
T_ref_before:
      NOP
      JSR FastRef
T_ref_mid:
      NOP
      LDA $01,S
      TAX
      JSR !ObjRef
T_ref_after:
      NOP
      PLX
      RTS
endif

SpeedEnd:
assert SpeedEnd <= $C18000

; =========================================================================================
org $C1E4D6
; One line of a shadow.  The shape table has a word per line: right edge in the low byte,
; left edge in the high byte, $0100 for a line with nothing on it.  The original adds the
; wrestler's position to each edge as a 16-bit number and tests the result for the screen's
; edges.  Here the position is known to be 0..255 (neg = 0) or -255..-1 (neg = 1) before the
; loop starts, so both edges are done as bytes and the carry says which side of an edge they fell.
; One line: the shape's two edges (a byte each; a word of $0100 marks a line with no shadow)
; plus the wrestler's place, clipped to the screen, into the table.  8-bit A; X and Y point 16
; bytes below where the last group of lines left them.  v: a name for the variant's labels,
; o: the line's offset in the group.  The rarer cases are in ShCold, placed within reach.
macro ShHot(v, mirror, neg, o)
      LDA.w $2600+<o>,X
      BEQ Sh<v>_<o>_z
    if <mirror>
      LDA #$00
      SEC
      SBC.w $2601+<o>,X
    endif
Sh<v>_<o>_r:
    if <mirror> == 0 && <neg> == 0
      ADC !ShOff8             ; right edge.  (This variant, the usual one, keeps the carry clear
      BCC +                   ; from line to line and so has no CLC of its own.)
      LDA #$FF                ; past the right side: stop at it
      CLC
+
    else
      CLC
      ADC !ShOff8             ; right edge
    if <neg>
      BCC Sh<v>_<o>_none      ; left of the screen: no shadow on this line
    else
      BCC +
      LDA #$FF                ; past the right side: stop at it
+
    endif
    endif
      STA.w <o>+1,Y
    if <mirror>
      LDA #$00
      SEC
      SBC.w $2600+<o>,X
    else
      LDA.w $2601+<o>,X
    endif
    if <mirror> != 0 || <neg> != 0
      CLC
    endif
      ADC !ShOff8             ; left edge
    if <neg>
      BCS +
      LDA #$00                ; left of the screen: start at the side
+
    else
      BCS Sh<v>_<o>_none      ; past the right side: no shadow on this line
    endif
      STA.w <o>,Y
Sh<v>_<o>_end:
endmacro

macro ShCold(v, mirror, neg, o)
Sh<v>_<o>_z:                  ; first byte 0: the mark of a line without shadow, if the second is 1
      LDA.w $2601+<o>,X
      CMP #$01
      BEQ ?blank
    if <mirror>
      LDA #$01                ; (mirrored, the edges are $0100 less the word, bytes swapped)
      SEC
      SBC.w $2601+<o>,X
    else
      LDA #$00
      CLC
    endif
      JMP Sh<v>_<o>_r
?blank:
      LDA !ShBlank
      STA.w <o>,Y
      LDA !ShBlank+1
      STA.w <o>+1,Y
      CLC
      JMP Sh<v>_<o>_end
Sh<v>_<o>_none:
      LDA #$01
      STA.w <o>,Y
      LDA #$00
      STA.w <o>+1,Y
      CLC
      JMP Sh<v>_<o>_end
endmacro

; The 32 lines of a shape, last line first, four to a turn of the loop.
; In: X = just past the shape's last line, Y = the table's last entry, 16-bit A.
macro ShadowLoop(v, mirror, neg)
      INY
      INY
?next:
      TXA
      SEC
      SBC #$0008
      TAX
      TYA
      SEC
      SBC #$0008
      TAY
      SEP #$20
      CLC
      %ShHot(<v>, <mirror>, <neg>, 6)
      %ShHot(<v>, <mirror>, <neg>, 4)
      JMP ?on
      %ShCold(<v>, <mirror>, <neg>, 6)
      %ShCold(<v>, <mirror>, <neg>, 4)
      %ShCold(<v>, <mirror>, <neg>, 2)
      %ShCold(<v>, <mirror>, <neg>, 0)
?on:
      %ShHot(<v>, <mirror>, <neg>, 2)
      %ShHot(<v>, <mirror>, <neg>, 0)
      REP #$20
      CPY !ShTable
      BEQ ?done
      JMP ?next
?done:
      RTS
endmacro

; Fill a wrestler's shadow table.  In: X = wrestler record, !ShOff, !ShTable, $81 set as the
; original has them at $C5:6AC5.  Carry set on return = not done (position out of range),
; with X untouched.
ShadowFill:
      LDA !ShOff
      CLC
      ADC #$00FF
      CMP #$01FF
      BCC +
      RTS                     ; further off than a screen's width: the original's business
+     LDA $B4,X
      STA !ShFlip
      LDY $B0,X
      LDA [$81],Y
      AND #$00FF
      INC A
      XBA
      LSR A
      LSR A
      TAX
      ; A wrestler's table is filled every other pass.  If it was filled two passes ago from
      ; the same shape, flip and place, it is right as it stands.
      LDA !ShTable
      LDY #$0000
      CMP #$3600
      BEQ +
      LDY #$0080
      CMP #$3684
      BEQ +
      LDY #$0100
      CMP #$3642
      BEQ +
      LDY #$0180
+     LDA.w !Gen
      SEC
      SBC #$0002
      CMP.w !C_sgen,Y
      BNE .fill
      TXA
      CMP.w !C_sshape,Y
      BNE .fill
      LDA !ShOff
      CMP.w !C_soff,Y
      BNE .fill
      LDA !ShFlip
      EOR.w !C_sflip,Y
      AND #$4000
      BNE .fill
.same:
      LDA.w !Gen
      STA.w !C_sgen,Y
      CLC
      RTS
.fill:
      LDA.w !Gen
      STA.w !C_sgen,Y
      TXA
      STA.w !C_sshape,Y
      LDA !ShOff
      STA.w !C_soff,Y
      LDA !ShFlip
      STA.w !C_sflip,Y
      PHB
      PEA $7E00
      PLB
      PLB
      LDA !ShTable
      CLC
      ADC #$003E
      TAY
      LDA !ShOff
      BMI .neg
      ; a line with no shadow comes out as left = position + 1, right = position
      CMP #$00FF
      BNE +
      LDA #$0001
      BRA ++
+     XBA
      ORA !ShOff
      INC A
++    STA !ShBlank
      LDA !ShOff
      STA !ShOff8
      BIT !ShFlip
      BVS +
      JSR ShLoopP
      BRA .ok
+     JSR ShLoopM
      BRA .ok
.neg:
      STA !ShOff8
      LDA #$0001
      STA !ShBlank
      BIT !ShFlip
      BVS +
      JSR ShLoopPN
      BRA .ok
+     JSR ShLoopMN
.ok:  PLB
      CLC
      RTS
ShLoopP:
      %ShadowLoop(P, 0, 0)
ShLoopM:
      %ShadowLoop(M, 1, 0)
ShLoopPN:
      %ShadowLoop(PN, 0, 1)
ShLoopMN:
      %ShadowLoop(MN, 1, 1)

FastShadow:
      JSR ShadowFill
      BCS .orig
      PHB                     ; the original has the data bank at $7E from here on
      PEA $7E00
      PLB
      PLB
      JML !ShadowAfter
.orig:
      LDA $B4,X
      STA !ShFlip
      JML !ShadowLoop

if !TEST
TestShadow:
      PHX
T_shadow_before:
      NOP
      JSR ShadowFill
      BCS +
T_shadow_mid:
      NOP
+     PLX
      LDA $B4,X
      STA !ShFlip
      JML !ShadowLoop
endif

; -----------------------------------------------------------------------------------------
; The referee.  Up to 12 sprites; the list is in RAM (bank $7E): a word of x and y offsets
; and a word of tile and flags per sprite ($2000 = 16x16, else 8x8).  Sprite k's tile number
; goes by its place: slots 0-7 then 16-19, two apart.  The fast path is for a referee the
; right way up with no tiles to upload, and for sprites wholly on the screen; anything else
; goes to the original (its loop, at the sprite in question, with the loop's variables as it
; would have them).  Mirrored or not is a matter of three numbers set up beforehand.
function refslot(k) = select(less(k, 8), k*2, k*2+$10)

macro RefSprite(k)
      LDA.w $0002+(<k>*4),Y
      BIT #$2000
      BNE ?big
      LDA.w $0001+(<k>*4),Y   ; 8x8
      AND #$00FF
      EOR #$0080
      CLC
      ADC !RefKY
      CMP #$00E8
      BCS ?bail
      STA !RefY
      LDA.w $0000+(<k>*4),Y
      AND #$00FF
      EOR !RefXE
      ADC !RefKX8             ; carry clear from the compare
      CMP #$0100
      BCS ?bail
      STA.b <k>*4,X
      STZ.w $0220+(<k>*4),X
      BRA ?rest
?bail:
      LDA.w #<k>*4
      JMP FastRef_bailk
?big: LDA.w $0001+(<k>*4),Y
      AND #$00FF
      EOR #$0080
      CLC
      ADC !RefKY
      CMP #$00F0
      BCS ?bail
      STA !RefY
      LDA.w $0000+(<k>*4),Y
      AND #$00FF
      EOR !RefXE
      ADC !RefKX
      CMP #$0100
      BCS ?bail
      STA.b <k>*4,X
      LDA #$0002
      STA.w $0220+(<k>*4),X
?rest:
      LDA !RefY
      STA.b <k>*4+1,X
      LDA.w $0002+(<k>*4),Y
      AND #$C000
      ORA.w #$2E00+refslot(<k>)
      EOR !Flip
      STA.b <k>*4+2,X
      DEC !RefLeft
      BNE ?more
      LDA.w #<k>*4
      JMP FastRef_done
?more:
endmacro

FastRef:
      LDA $A6,X
      BNE .orig               ; tiles to upload
      LDA $B4,X
      BPL +                   ; upside down
.orig:
      JMP !ObjRef
+     PHB
      PEA $7E00
      PLB
      PLB
      STZ !Upload
      STA !Flip
      LDA $B8,X
      SEC
      SBC $0FA5
      STA !FigY
      SEC
      SBC #$0080
      STA !RefKY
      LDA $B6,X
      SEC
      SBC $0FA3
      STA !FigX
      BIT !Flip
      BVS .mir
      SEC
      SBC #$0080
      STA !RefKX
      STA !RefKX8
      LDA #$0080
      BRA .set
.mir: CLC
      ADC #$0071              ; a mirrored 16x16 sprite is at -(offset + 15), an 8x8 one at -(offset + 7)
      STA !RefKX
      CLC
      ADC #$0008
      STA !RefKX8
      LDA #$FF7F
.set: STA !RefXE
      LDA $B0,X
      ASL A
      TAY
      LDA $3C98,Y
      ADC #$3C98
      TAY
      LDA $0000,Y
      AND #$00FF
      INY
      CMP #$000D
      BCC +
      LDA #$000C
+     STA !RefLeft
      STZ !RefSlot
      CMP #$0000
      BNE +
      JMP !ObjRefLoop         ; no sprites: the original's loop does not expect it either
+
      LDX !OamPtr
      %RefSprite(0)
      %RefSprite(1)
      %RefSprite(2)
      %RefSprite(3)
      %RefSprite(4)
      %RefSprite(5)
      %RefSprite(6)
      %RefSprite(7)
      %RefSprite(8)
      %RefSprite(9)
      %RefSprite(10)
      %RefSprite(11)
.bail:
      JMP !ObjRefLoop
.bailk:                       ; A = 4 * the number of the sprite to hand over at
      STA !RefY
      TYA
      CLC
      ADC !RefY
      TAY
      TXA
      CLC
      ADC !RefY
      STA !OamPtr
      LDA !RefY
      LSR A
      CMP #$0010
      BCC +
      ADC #$000F
+     STA !RefSlot
      JMP !ObjRefLoop
.done:                        ; A = 4 * the number of the last sprite
      STA !RefY
      TXA
      CLC
      ADC !RefY
      TAX
      LDA $02,X
      EOR !Flip
      STA !RefAttr
      TXA
      CLC
      ADC #$0004
      STA !OamPtr
      LDA !RefY
      CLC
      ADC #$0004
      LSR A
      CMP #$0010
      BCC +
      ADC #$000F
+     STA !RefSlot
      PLB
      RTS

; -----------------------------------------------------------------------------------------
; Zero the upload list entries of sprite slots <i> and up.  Y = the list, A = 0; goes back
; through the address in !P30 (there is no stack here).  A slot has two entries, for the
; top and bottom halves of its 16x16 tile, $18 apart.
function slotup(i) = select(less(i, 8), i*3, i*3+24)
; -----------------------------------------------------------------------------------------
; The tile upload list for a figure whose pose changed: for each sprite, where its graphics
; are (the arithmetic is the original's), in the list's entries for its top and bottom halves.
;
; The original lists every sprite, and the vblank handler sends them all.  But about four
; sprites in ten have the same tile of the same kind as the sprite in that place had in the
; pose before, so their graphics are in video memory already.  Those get entries of zero,
; which the handler (FastUp) skips.  What "the pose before" was is kept in the wrestler's
; block, and is trusted only if
;   - the list made for it was sent (FastUp marks that),
;   - every pass since has come through the fast routines (Chain),
;   - none of the wrestler's graphics addresses has changed since (BasesHook),
; and never for kind 7, whose graphics are in RAM and may have been redrawn.
; In: Y = the figure's block, !P30 = where to go back to.  Clobbers X, Y, S.
macro UploadRoutine(d, count)
      STZ !OldCount2
      LDA.w !C_ubc,Y
      BMI ?new                ; listed, but never sent
      STA !OldTiles+2
      XBA
      AND #$00FF
      STA !OldCount2
      LDA.w !C_utiles,Y
      STA !OldTiles
?new: LDA !Tiles+<d>
      STA.w !C_utiles,Y
      LDA <count>
      CMP #$0021
      BCC ?fits
      LDA #$0000              ; (no pose has more than 16 sprites)
      STA.w !C_ubc,Y
      STZ !OldCount2
      BRA ?go
?fits:
      SEP #$20
      ORA #$80
      STA.w !C_ubc+1,Y
      LDA !Tiles+2+<d>
      STA.w !C_ubc,Y
      REP #$20
?go:  LDY #$0000
?next:
      CPY !OldCount2
      BCS ?send
      LDA [!Tiles+<d>],Y
      EOR [!OldTiles],Y
      AND #$0FFF
      BNE ?send
      LDA [!Tiles+<d>],Y
      AND #$0F00
      CMP #$0700
      BEQ ?send
      LDA !Upload+<d>         ; in video memory already
      CLC
      ADC !SlotUp,Y
      TCS
      LDA #$0000
      STA $00,S
      STA $01,S
      STA $18,S
      STA $19,S
      BRA ?step
?send:
      LDA [!Tiles+<d>],Y
      XBA
      AND #$000F
      ASL A
      TAX
      LDA !Upload+<d>
      CLC
      ADC !SlotUp,Y
      TCS
      TXA
      ADC !UpBase+<d>
      TAX
      LDA $00,X
      STA $82
      LDA [!Tiles+<d>],Y
      AND #$00FF
      ASL A
      TAX
      LDA !GfxOffs,X
      ADC $81
      STA $00,S
      ORA #$0200
      STA $18,S
      SEP #$20
      TDC
      ADC $83
      STA $02,S
      STA $1A,S
      REP #$20
?step:
      INY
      INY
      CPY <count>
      BNE ?next
      ; The list has room for 16 sprites and the vblank handler sends all 32 of its entries
      ; every time, the ones this pose has no sprite for with whatever an earlier pose (of any
      ; wrestler) left in them.  No sprite shows those tiles.  Zero them too.
      LDA <count>
      CMP #$0021
      BCS ?ret
      TAX
      LDA !Upload+<d>
      TCS
      LDA #$0000
      JMP (ZeroTab,X)
?ret: JMP (!P30)
endmacro

; The same for the first figure, which is nearly always the one with new tiles: the loop
; written out for each of the 16 slots, last slot first, with the list's base in S throughout.
; A slot's entry is used to hold its tile word until its addresses are worked out.
macro UpSlot(i, d)
UpSlot<i>:
      LDY.w #<i>*2
      CPY !OldCount2
      BCS ?new
      LDA [!Tiles+<d>],Y
      STA.b slotup(<i>),S
      EOR [!OldTiles],Y
      AND #$0FFF
      BNE ?send
      LDA.b slotup(<i>),S
      AND #$0F00
      CMP #$0700
      BEQ ?send
      TDC                     ; in video memory already
      STA.b slotup(<i>),S
      STA.b slotup(<i>)+1,S
      STA.b slotup(<i>)+$18,S
      STA.b slotup(<i>)+$19,S
      BRA ?end
?new: LDA [!Tiles+<d>],Y
      STA.b slotup(<i>),S
?send:
      LDA.b slotup(<i>)+1,S
      AND #$000F
      ASL A
      ADC !UpBase+<d>
      TAX
      LDA $00,X
      STA $82
      LDA.b slotup(<i>),S
      AND #$00FF
      ASL A
      TAX
      LDA !GfxOffs,X
      ADC $81
      STA.b slotup(<i>),S
      ORA #$0200
      STA.b slotup(<i>)+$18,S
      SEP #$20
      TDC
      ADC $83
      STA.b slotup(<i>)+2,S
      STA.b slotup(<i>)+$1A,S
      REP #$20
?end:
endmacro

macro UploadUnrolled(d, count)
      STZ !OldCount2
      LDA.w !C_ubc,Y
      BMI ?new                ; listed, but never sent
      STA !OldTiles+2
      XBA
      AND #$00FF
      STA !OldCount2
      LDA.w !C_utiles,Y
      STA !OldTiles
?new: LDA !Tiles+<d>
      STA.w !C_utiles,Y
      LDA <count>
      CMP #$0021
      BCC ?fits
      LDA #$0020              ; (no pose has more than 16 sprites: tools/build.py makes sure)
?fits:
      TAX
      SEP #$20
      ORA #$80
      STA.w !C_ubc+1,Y
      LDA !Tiles+2+<d>
      STA.w !C_ubc,Y
      REP #$20
      LDA !Upload+<d>
      TCS
      JMP (UpSlotTab,X)
    !i = 15
    while !i >= 0
      %UpSlot(!i, <d>)
      !i #= !i-1
    endwhile
UpSlotNone:
      LDA <count>             ; the slots this pose has no sprite for, as in the loop above
      CMP #$0021
      BCS ?ret
      TAX
      LDA #$0000
      JMP (ZeroTab,X)
?ret: JMP (!P30)
UpSlotTab:
      dw UpSlotNone, UpSlot0, UpSlot1, UpSlot2, UpSlot3, UpSlot4, UpSlot5, UpSlot6, UpSlot7
      dw UpSlot8, UpSlot9, UpSlot10, UpSlot11, UpSlot12, UpSlot13, UpSlot14, UpSlot15
endmacro

UploadA:
      %UploadUnrolled(0, !Count2)
UploadB:
      %UploadRoutine(!B, !CountB2)

; -----------------------------------------------------------------------------------------
; Figures outside the ring.  The originals ($C1:1A47 for one, $C1:23C3 for a hold) differ from
; the ones for the ring only in the priority a sprite gets.
;   A hold: layer 0 always gets $3000; on layers 1 and 2 the test against the ropes picks
;   between $3000 and $2000.  That is the hold routine with the priority word set per layer.
;   One figure: no test against the ropes, $3000, $2000 or $1000 by the sprite's layer, drawn
;   in list order.  That is the hold routine too, as a hold of one, with the ropes' numbers
;   set so that its test always comes out the same way.  Going layer by layer only gives the
;   original's order for a list in layer order (nearly all are); the rest go to the original.

; The priority of the last sprite in the list: the original for one figure leaves it behind.
macro LastPrio()
      LDY !Count2
      DEY
      DEY
      LDA [!Tiles],Y
      AND #$3000
      EOR #$FFFF
      SEC
      ADC #$3000
      STA !Prio
endmacro

FastSingleOut:
      LDA $B4,X
      BMI .orig               ; upside down: rare, the original can do it
      LDA $B0,X
      PHX
      %LayerOrder()
      PLX
      TAY
      BNE +
.orig:
      JMP !ObjSingleOut
+     STZ $81
      TSC
      STA !SaveS
      %FigSetup(0, !Count2)
      LDA #$0002
      STA.w !OutMode
      %CacheBase(0)
      LDA !Upload
      BNE .miss
      LDA.w !C_mode,Y
      CMP #$0001
      BNE .miss
      %CacheCmpA(.miss)
      JMP .hit
.miss:
      %Chain()
      %CachePutA()
      LDA #$0001
      STA.w !C_mode,Y
      LDA #$FFFF              ; with the ropes' numbers like this the test always picks the
      STA !RopeXR             ; priority word.  OutEnd puts them back.
      STZ !RopeXL
      JSL BoxCheckA
      LDA !Upload
      BEQ +
      %Upload(UploadA)
+     LDA #$0001
      STA.w !SortA
      STZ.w !IdxA
      LDA.w !FarA
      BEQ +
      LDA !Count2             ; wholly off to one side: only the last sprite leaves anything
      DEC A                   ; (the list is in layer order, so the last is the last drawn)
      DEC A
      STA.w !IdxA
+     STZ !Layer
      JMP FastPair_layer
.hit:
      %CacheHit()
      %LastPrio()
      RTS

FastPairOut:
      LDA $B4,X
      BMI .orig
      LDY $5B,X
      LDA $00B4,Y
      BPL +
.orig:
      JMP !ObjPairOut
+     LDA !Prio               ; the original for a hold outside the ring leaves these two alone
      STA.w !SaveP1
      LDA !Prio+!B
      STA.w !SaveP2
      LDA #$0001
      JMP FastPair_go

; the end of the hold routine for the two above.  Y = the first figure's block.
OutEnd:
      LDA.w !OutMode
      CMP #$0002
      BEQ +
      LDA.w !SaveP1
      STA !Prio
      LDA.w !SaveP2
      STA !Prio+!B
      BRA ++
+     LDA.w !C_rope,Y
      STA !RopeXR
      LDA.w !C_rope+4,Y
      STA !RopeXL
      %LastPrio()
++    LDA !SaveS
      TCS
      RTS
OutHit:                       ; (a hold: one figure doesn't come this way)
      LDA.w !SaveP1
      STA !Prio
      LDA.w !SaveP2
      STA !Prio+!B
      RTS
; a sprite the fast code doesn't do: on to the original's loop, at that sprite
OutBailA:
      LDA.w !OutMode
      CMP #$0002
      BNE OutBail2
      %CacheBase(0)
      LDA.w !C_rope,Y
      STA !RopeXR
      LDA.w !C_rope+4,Y
      STA !RopeXL
      LDY !EdgeRet            ; (Y was the list index; kept here over CacheBase)
      JMP !ObjSingleOutLoop
OutBail2:
      LDA.w !SaveP1
      STA !Prio
      LDA.w !SaveP2
      STA !Prio+!B
      LDA !Layer
      BNE +
      JMP !PairOutLoopA0
+     CMP #$1000
      BNE +
      JMP !PairOutLoopA1
+     JMP !PairOutLoopA2
OutBailB:
      LDA.w !SaveP1
      STA !Prio
      LDA.w !SaveP2
      STA !Prio+!B
      LDA !Layer
      BNE +
      JMP !PairOutLoopB0
+     CMP #$1000
      BNE +
      JMP !PairOutLoopB1
+     JMP !PairOutLoopB2

if !TEST
TestSingleOut:
      PHX
T_singleout_before:
      NOP
      JSR FastSingleOut
T_singleout_mid:
      NOP
      LDA $01,S
      TAX
      JSR !ObjSingleOut
T_singleout_after:
      NOP
      PLX
      RTS
TestPairOut:
      PHX
T_pairout_before:
      NOP
      JSR FastPairOut
T_pairout_mid:
      NOP
      LDA $01,S
      TAX
      JSR !ObjPairOut
T_pairout_after:
      NOP
      PLX
      RTS
endif

; -----------------------------------------------------------------------------------------
; The list of objects to draw, in drawing order.  The original gathers the ones in use and
; then bubble-sorts them, swapping neighbours only when the first has the smaller depth; that
; leaves equal depths in the order they were gathered.  Putting each one in its place as it
; is gathered, after everything of the same or greater depth, gives the same list.
macro SortIn(c)
      LDX.w $0FF5+(<c>*2)
      LDA $12,X
      BEQ ?skip               ; not in use
      LDA $AE,X
      STA !SortKey
      PHY
      PHX
      CPY #$0000
      BEQ ?place
?shift:
      LDX.w !ObjList-2,Y      ; the one before: smaller depth, then it moves up one
      LDA $AE,X
      CMP !SortKey
      BCS ?place
      TXA
      STA.w !ObjList,Y
      DEY
      DEY
      BNE ?shift
?place:
      PLA
      STA.w !ObjList,Y
      PLY
      INY
      INY
?skip:
endmacro

FastSort:
      LDA #$0001              ; (for PackAll)
      TSB.w !DrawHist
      LDY #$0000
      %SortIn(0)
      %SortIn(1)
      %SortIn(2)
      %SortIn(3)
      %SortIn(4)
      CPY #$0004
      BCS +
      JMP !ObjSort            ; fewer than two: the original's loop isn't made for it, let it do what it does
+     LDA #$FFFF
      STA.w !ObjList,Y
      RTS

if !TEST
TestSort:
T_sort_before:
      NOP
      JSR FastSort
T_sort_mid:
      NOP
      JSR !ObjSort
T_sort_after:
      NOP
      RTS
endif

; A wrestler's graphics addresses were just worked out again ($C1:0B1E, X = his record).  If
; one changed, his tiles in video memory are no longer what the next list would say they are.
BasesHook:
      LDA #$EE88
      STA $D6,X
      LDA $104C
      BEQ .ret
      CPX #$0A79
      BNE +
      STZ.w !C_ubc
      BRA .ret
+     CPX #$0B7D
      BNE +
      STZ.w !C_ubc+$80
      BRA .ret
+     CPX #$0C81
      BNE +
      STZ.w !C_ubc+$100
      BRA .ret
+     CPX #$0D85
      BNE .ret
      STZ.w !C_ubc+$180
.ret: LDA #$EE88
      RTS

macro ZeroSlot(i)
Zero<i>:
      STA.b slotup(<i>),S
      STA.b slotup(<i>)+1,S
      STA.b slotup(<i>)+$18,S
      STA.b slotup(<i>)+$19,S
endmacro
    !i = 0
    while !i < 16
      %ZeroSlot(!i)
      !i #= !i+1
    endwhile
Zero16:
      JMP (!P30)
ZeroTab:
      dw Zero0, Zero1, Zero2, Zero3, Zero4, Zero5, Zero6, Zero7
      dw Zero8, Zero9, Zero10, Zero11, Zero12, Zero13, Zero14, Zero15, Zero16

; -----------------------------------------------------------------------------------------
; A sprite that is partly or wholly off the screen, done as the original does it, step for
; step: the size word is staged first (with the ninth bit of x), then x is stored, then y,
; and a sprite that turns out to be wholly off is dropped at whichever step finds it out,
; leaving what was stored.  In: X = table pointer, Y = list index, !EdgeRet = where to go
; back to.  Out: X moved on if the sprite was kept.
; A figure that had a sprite dropped isn't remembered for the next pass: what a dropped
; sprite leaves behind lies past the figure's last entry, where the next figure draws.
macro EdgeSprite(d, flip)
      STX !OamPtr
      LDA [!Tiles+<d>],Y
      XBA
      AND #$000F
      ASL A
      TAX                     ; sprite kind * 2
      LDA [!Offs+<d>],Y
      AND #$00FF
    if <flip>
      EOR #$FF7F
    else
      EOR #$0080
    endif
      CLC
      ADC !KX
      CLC
      ADC.w $A982,X
      STA !LastX
      LDA [!Offs+<d>],Y
      XBA
      AND #$00FF
      EOR #$0080
      CLC
      ADC !KY
      CLC
      ADC.w $A982,X
      STA !LastY
      LDA.w $A970,X
      LDX !OamPtr
      BIT !LastX
      BPL +
      ORA #$0001
+     STA.w $0220,X
      LDA !LastX
      CMP #$0100
      BCC ?xok
      CMP #$FFF1
      BCC ?rej
?xok: STA $00,X
      ADC #$0010
      LSR A
      TCS
      LDA !LastY
      CMP #$00F0
      BCC ?yok
      CMP #$FFF1
      BCC ?rej
?yok: STA $01,X
      TSC
      CMP !RopeXR
      BCC ?left
      SBC !LastY
      ADC !RopeYR
      BMI ?p92
?p30: LDA #$3000
      BRA ?attr
?left:
      CMP !RopeXL
      BCS ?p92
      ADC !LastY
      CMP !RopeYL
      BCC ?p30
?p92: LDA !Prio+<d>
?attr:
      ORA !Attr+<d>
      ORA.w !SlotAttr,Y
      STA $02,X
      LDA [!Tiles+<d>],Y
      AND #$C000
      EOR !Flip+<d>
      ORA $02,X
      STA $02,X
      LDA [!Tiles+<d>],Y
      AND #$0F00
      CMP #$0500
      BCC ?done
      CMP #$0700
      BCS ?done
      LDA $02,X
      ORA #$0200
      STA $02,X
?done:
      INX
      INX
      INX
      INX
      JMP (!EdgeRet)
?rej: LDA !UpBase             ; (the first figure's block, also for the second figure of a hold)
      LDX #$0000
      CMP.w #$0B7D+$C6
      BCC ?blk
      LDX #$0080
      CMP.w #$0C81+$C6
      BCC ?blk
      LDX #$0100
      CMP.w #$0D85+$C6
      BCC ?blk
      LDX #$0180
?blk: STZ.w !C_pend,X
      LDX !OamPtr
      JMP (!EdgeRet)
endmacro

EdgeA0:
      %EdgeSprite(0, 0)
EdgeA1:
      %EdgeSprite(0, 1)
EdgeB0:
      %EdgeSprite(!B, 0)
EdgeB1:
      %EdgeSprite(!B, 1)

BitWords:
      dw $0001,$0002,$0004,$0008,$0010,$0020,$0040,$0080
SpeedEnd2:
assert SpeedEnd2 <= $C20000

; =========================================================================================
org $C544F4
; -----------------------------------------------------------------------------------------
; Size bits, packed: the original's arithmetic for each of the 32 bytes, last byte first as
; it does them, without the loop around it.  A is 8 bits wide here.
macro PackByte(g)
      LDA.w $039E+(<g>*16)+12
      ASL A
      ASL A
      ORA.w $039E+(<g>*16)+8
      ASL A
      ASL A
      ORA.w $039E+(<g>*16)+4
      ASL A
      ASL A
      ORA.w $039E+(<g>*16)
      STA.w $037E+<g>
endmacro

; In a match, the staged size words are written as sprites are, from the start of the table
; up to where the pass's last sprite ended ($E0 by now; the object loop also clears the word
; just past it).  Words further up are as they were when they were last packed, and so are
; their bytes.  So only the bytes up to that point are packed again.  Other screens stage
; sizes in other ways: everything is packed unless the match's drawing code has run on this
; pass and the one before.
macro PackAll()
      REP #$20
      LDA.w !DrawHist
      TAX
      ASL A
      AND #$0002
      STA.w !DrawHist
      CPX #$0003
      BNE Pack31
      LDA $E0
      SEC
      SBC #$017E
      BCC Pack31              ; (not in the table: pack it all)
      LSR A
      LSR A
      LSR A
      LSR A
      CMP #$0020
      BCS Pack31
      ASL A
      TAX
      SEP #$20
      JMP (PackTab,X)
PackTab:
    !g = 0
    while !g < 32
      dw Pack!g
      !g #= !g+1
    endwhile
    !g = 31
    while !g >= 0
Pack!g:
    if !g == 31
      SEP #$20
    endif
      %PackByte(!g)
      !g #= !g-1
    endwhile
endmacro

; Once a pass, on every screen: the count that says how old a remembered drawing is.  When
; it comes round to zero (every 18 minutes) everything remembered is thrown away, so that
; nothing can be taken for last pass's that is 65,536 passes old.
macro GenTick()
      REP #$20
      INC.w !Gen
      BNE ?ok
      STZ.w !C_start
      STZ.w !C_start+$80
      STZ.w !C_start+$100
      STZ.w !C_start+$180
      STZ.w !C_ubc
      STZ.w !C_ubc+$80
      STZ.w !C_ubc+$100
      STZ.w !C_ubc+$180
      LDA #$FFFF              ; (no shape has this number)
      STA.w !C_sshape
      STA.w !C_sshape+$80
      STA.w !C_sshape+$100
      STA.w !C_sshape+$180
?ok:  SEP #$20
endmacro

if !TEST
TestPack:
      %GenTick()
T_pack_before:
      NOP
      %PackAll()
T_pack_mid:
      NOP
      LDX #$059E
      LDY #$0020
      JML !PackLoop
else
FastPack:
      %GenTick()
      %PackAll()
      LDX #$039E              ; the registers as the loop leaves them
      LDY #$0000
      JML !PackAfter
endif

; -----------------------------------------------------------------------------------------
; The short way to draw a figure.  Most of the work per sprite above is finding out whether
; it is on the screen and which side of the ropes' lines it is on.  For most figures that can
; be settled once: tools/boxes.py gives every pose a box that holds all its sprites, and if
; the box is wholly on the screen, and its corners are where the ropes' test gives the
; figure's own priority, then so is every sprite in it.  (BoxCheck has the reasoning.)
; Such a figure is drawn by the loops here, which only place the sprites.

; In: the figure's variables as the setup left them, the ropes' numbers.  Sets !PlainA/B, and
; for the first figure !FarA: every sprite is off the screen's left or right side.  (Such
; sprites leave nothing but a staged size word, at the table pointer, which doesn't move; so
; all that is left of the figure is what its last sprite does, and one figure on its own is
; then drawn from its last sprite on.)  Keeps Y.  Called with JSL while S is still the stack.
macro BoxCheck(d, flag, count, far)
      PHY
    if <far>
      STZ.w !FarA
    endif
      LDA !UpBase+<d>
      SEC
      SBC #$00C6
      TAX
      LDA $B0,X               ; the pose
      TAX
      LDA.l BoxKind,X
      AND #$00FF
      ASL A
      ASL A
      ASL A
      TAX
      ; The box's left and right sides on screen.  A sprite with offset s is at x + s, or
      ; mirrored at x - s - 16; an 8x8 one 4 further (the box's far sides have that 4 in them).
      BIT !Flip+<d>
      BVS ?mir
      LDA.l BoxTab,X
      CLC
      ADC !FigX+<d>
      STA !KX
      LDA.l BoxTab+2,X
      CLC
      ADC !FigX+<d>
      BRA ?x
?mir: LDA !FigX+<d>
      SEC
      SBC.l BoxTab+2,X
      SEC
      SBC #$000C
      STA !KX
      LDA !FigX+<d>
      SEC
      SBC.l BoxTab,X
      SEC
      SBC #$000C
?x:   CMP #$0100              ; sprites' x have to be from 0 to 255
      BCS ?off
      STA !KY
      LDA !KX
      BMI ?no
      LDA.l BoxTab+4,X        ; top and bottom: sprites' y from 0 to 239
      CLC
      ADC !FigY+<d>
      BMI ?no
      TAY
      LDA.l BoxTab+6,X
      CLC
      ADC !FigY+<d>
      CMP #$00F0
      BCS ?no
      LDA !KX
      ADC #$0010              ; (carry clear)
      LSR A
      STA !KX                 ; the ropes' test works on (x + 16) / 2: this is the least it can be
      LDA !KY
      CLC
      ADC #$0010
      LSR A                   ; and the most
      BRA ?ropes
?off:
    if <far>
      ; The right side is not on the screen.  A sprite is dropped for its x when that is from
      ; $0100 to $FFF0; every sprite's is, if both sides of the box are and the left side is
      ; the lesser number (the box doesn't go round the end of the numbers).
      CMP #$FFF1
      BCS ?no
      CMP !KX
      BCC ?no
      LDA !KX
      CMP #$0100
      BCC ?no
      LDA <count>
      BEQ ?no
      LDA #$0001
      STA.w !FarA
    endif
?no:  LDA #$0000
      STA.w <flag>
      PLY
      RTL
      ; The ropes' test, for a sprite with t = (x + 16) / 2 and y:
      ;   t >= !RopeXR:  own priority if t - y + !RopeYR (+ 1 if t >= y) is negative
      ;   else t >= !RopeXL:  own priority
      ;   else:  own priority if t + y >= !RopeYL
      ; The first sum is never more than (most t) - (top) + !RopeYR + 1, the last never less
      ; than (least t) + (top).  So if those two pass, or no sprite can be in that part of
      ; the test at all, every sprite gets the figure's own priority.
?ropes:
      CMP !RopeXR
      BCC ?rok
      STY !KY
      SEC
      SBC !KY
      SEC
      ADC !RopeYR
      BPL ?no
      LDA !RopeYR             ; (the sums have to be free of overflow for that to hold)
      CLC
      ADC #$4000
      BMI ?no
?rok: LDA !KX
      CMP !RopeXL
      BCS ?yes
      TYA
      CLC
      ADC !KX
      CMP !RopeYL
      BCC ?no
?yes: LDA #$0001
      STA.w <flag>
      PLY
      RTL
endmacro

BoxCheckA:
      %BoxCheck(0, !PlainA, !Count2, 1)
BoxCheckB:
      %BoxCheck(!B, !PlainB, !CountB2, 0)

; One sprite: X = table pointer, Y = list index, S = its word from the tile list.
; clc: 1 = the carry may be set on the way in.
macro PlainSprite(kind, flip, d, clc)
      LDA [!Offs+<d>],Y
      AND #$00FF
    if <flip>
      EOR #$FF7F
    else
      EOR #$0080
    endif
    if <clc>
      CLC
    endif
      ADC !KX
    if <kind> == 2
      CLC
      ADC #$0004
    endif
      STA $00,X
      LDA [!Offs+<d>],Y
      XBA
      AND #$00FF
      EOR #$0080
      CLC
      ADC !KY
    if <kind> == 2
      CLC
      ADC #$0004
    endif
      STA $01,X
      TSC
      AND #$C000
    if <flip>
      EOR #$4000
    endif
      ORA !SlotAttr,Y
    if <kind> == 1
      ORA #$0200
    endif
      ORA !P92
      STA $02,X
    if <kind> == 2
      STZ $0220,X
    else
      LDA #$0002
      STA $0220,X
    endif
      INX
      INX
      INX
      INX
endmacro

; The loop, as SpriteLoop.
macro PlainLoop(flip, done, bail, d, count, layered, sort)
?next:
      LDA [!Tiles+<d>],Y
      TCS
    if <layered>
      AND #$3000
      CMP !Layer
      BEQ ?hit
      LDA.w <sort>
      BNE ?stop
      INY
      INY
      CPY <count>
      BNE ?next
?stop:
      JMP <done>
?hit: TSC
    endif
      AND #$0F00
      CMP #$0500
      BCS ?other
?norm:
      %PlainSprite(0, <flip>, <d>, 0)
?step:
      INY
      INY
      CPY <count>
      BNE ?next
      JMP <done>
?other:
      CMP #$0700
      BCC ?pal
      BEQ ?ram
      CMP #$0800
      BEQ ?small
      JMP <bail>
?ram: CLC
      JMP ?norm
?pal: %PlainSprite(1, <flip>, <d>, 0)
      JMP ?step
?small:
      %PlainSprite(2, <flip>, <d>, 1)
      JMP ?step
endmacro

; The original leaves the last sprite's x and y behind.  X = table pointer after the loop.
macro PlainLast()
      CPX !OamPtr
      BEQ ?none
      DEX
      DEX
      DEX
      DEX
      LDA $00,X
      AND #$00FF
      STA !LastX
      LDA $01,X
      AND #$00FF
      STA !LastY
      INX
      INX
      INX
      INX
?none:
endmacro

PlainSingle:                  ; from FastSingle: X = table pointer, Y = 0
      BIT !Flip
      BVC +
      JMP .mir
+     %PlainLoop(0, .done, .bail, 0, !Count2, 0, 0)
.mir: %PlainLoop(1, .done, .bail, 0, !Count2, 0, 0)
.done:
      %PlainLast()
      JML FastSingle_done
.bail:
      JML FastSingle_bail

PlainPairA:                   ; from the hold routine: X = table pointer, Y = where in the list
      BIT !Flip
      BVC +
      JMP .mir
+     %PlainLoop(0, .done, .bail, 0, !Count2, 1, !SortA)
.mir: %PlainLoop(1, .done, .bail, 0, !Count2, 1, !SortA)
.done:
      %PlainLast()
      JML FastPair_doneA
.bail:
      JML FastPair_bailA

PlainPairB:
      BIT !Flip+!B
      BVC +
      JMP .mir
+     %PlainLoop(0, .done, .bail, !B, !CountB2, 1, !SortB)
.mir: %PlainLoop(1, .done, .bail, !B, !CountB2, 1, !SortB)
.done:
      %PlainLast()
      JML FastPair_doneB
.bail:
      JML FastPair_bailB

LayerOrderBits:
      incsrc "../build/layerorder.asm"
SpeedEnd3:
assert SpeedEnd3 <= $C544F4+5207

; =========================================================================================
org $C533DB
; -----------------------------------------------------------------------------------------
; Vblank: a wrestler's new tiles.  As the original, entry by entry, except that an entry
; that is all zero is skipped (the original would send 64 bytes of the direct page to tiles
; no sprite uses).  Two copies of each entry's code: V for when video memory's address is
; where this entry's tiles go (the entry before was sent), S for when it isn't (the entry
; before was skipped) and has to be set first.
; In: A = the wrestler's address in video memory, X = $0040, D = $4300, 16-bit A.
macro UpEntry(n, vbase, k, k1)
Up<n>_V<k>:
      PLY
      BNE ?vdo
      PLA
      BEQ Up<n>_S<k1>
      BRA ?vgo
?vdo: PLA
?vgo: STY $02
      STA $04
      STX $05
      LDA #$01
      STA $420B
      BRA Up<n>_V<k1>
Up<n>_S<k>:
      PLY
      BNE ?sdo
      PLA
      BEQ Up<n>_S<k1>
      BRA ?sgo
?sdo: PLA
?sgo: STA $04
      REP #$20
      LDA.w <vbase>
      CLC
      ADC.w #<k>*32
      STA $2116
      SEP #$20
      STY $02
      STX $05
      LDA #$01
      STA $420B
endmacro

macro UpList(n, vbase, list, after)
      STA $2116
      ; whose tiles these are: his list is being sent
      CMP.w $0A79+$A8
      BNE ?b
      LDA #$8000
      TRB.w !C_ubc
      BRA ?z
?b:   CMP.w $0B7D+$A8
      BNE ?c
      LDA #$8000
      TRB.w !C_ubc+$80
      BRA ?z
?c:   CMP.w $0C81+$A8
      BNE ?d
      LDA #$8000
      TRB.w !C_ubc+$100
      BRA ?z
?d:   CMP.w $0D85+$A8
      BNE ?z
      LDA #$8000
      TRB.w !C_ubc+$180
?z:
      LDA.w #<list>-1
      TCS
      SEP #$20
    !k = 0
    while !k < 32
      !k1 #= !k+1
      %UpEntry(<n>, <vbase>, !k, !k1)
      !k #= !k+1
    endwhile
Up<n>_V32:
Up<n>_S32:
      JML <after>
endmacro

FastUp1:
      %UpList(1, $10C8, $10CA, !UpAfter1)
FastUp2:
      %UpList(2, $112A, $112C, !UpAfter2)

SpeedEnd4:
assert SpeedEnd4 <= $C533DB+3745

; -----------------------------------------------------------------------------------------
; The poses' boxes (tools/boxes.py): a byte per pose saying which kind of box it has, and
; four words per kind: least x offset, most (+ 4), least y offset, most (+ 4).
org $D5C220
      incsrc "../build/boxes.asm"
SpeedEnd5:
assert SpeedEnd5 <= $D60000
