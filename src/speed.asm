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

; ---- tables in bank $81 (data bank while the sprite code runs)
!SlotAttr = $A91E             ; word per sprite of a figure: its tile number
!SlotUp   = $A93E             ; word per sprite: offset of its entry in the upload list
!GfxOffs  = $A99A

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
else
  org !HookSingle
      JSR FastSingle
  org !HookPair
      JSR FastPair
endif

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
?out: JMP <bail>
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
endmacro

; The loop over a figure's sprites.  Ends at <done> with X = table pointer.
; d: 0 or !B (which figure's variables), count: its count variable, layered: 1 = only the
; sprites of layer !Layer (a pair), 0 = all of them.
macro SpriteLoop(flip, done, bail, d, count, layered)
?next:
      LDA [!Tiles+<d>],Y
      TCS
    if <layered>
      AND #$3000
      CMP !Layer
      BEQ ?hit
      INY                     ; not this layer's: on to the next
      INY
      CPY <count>
      BNE ?next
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

; The tile upload list entries for a figure's sprites (all of them, or those of !Layer).
; Clobbers X, Y and S.  The arithmetic is the original's.
macro UploadList(d, count, layered)
      LDY #$0000
?next:
      LDA [!Tiles+<d>],Y
    if <layered>
      AND #$3000
      CMP !Layer
      BNE ?step
      LDA [!Tiles+<d>],Y
    endif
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
      LDA !Upload
      BEQ +
      %UploadList(0, !Count2, 0)
+     %FigConsts(0)
      LDX !OamPtr
      LDY #$0000
      BIT !Flip
      BVC +
      JMP .mirrored
+     %SpriteLoop(0, .done, .bail, 0, !Count2, 0)
.mirrored:
      %SpriteLoop(1, .done, .bail, 0, !Count2, 0)
.done:
      STX !OamPtr
      LDA !SaveS
      TCS
      RTS
.bail:                        ; the original takes the figure from this sprite on
      STX !OamPtr
      JMP !ObjSingleLoop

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
+     STZ $81
      TSC
      STA !SaveS
      LDA $5B,X
      STA $B8
      %FigSetup(0, !Count2)
      LDX $B8
      %FigSetup(!B, !CountB2)
      STZ !Layer
.layer:
      LDA !Upload
      BEQ +
      %UploadList(0, !Count2, 1)
+     %FigConsts(0)
      LDX !OamPtr
      LDY #$0000
      BIT !Flip
      BVC +
      JMP .mirA
+     %SpriteLoop(0, .doneA, .bailA, 0, !Count2, 1)
.mirA:
      %SpriteLoop(1, .doneA, .bailA, 0, !Count2, 1)
.doneA:
      STX !OamPtr
      LDA !Upload+!B
      BEQ +
      %UploadList(!B, !CountB2, 1)
+     %FigConsts(!B)
      LDX !OamPtr
      LDY #$0000
      BIT !Flip+!B
      BVC +
      JMP .mirB
+     %SpriteLoop(0, .doneB, .bailB, !B, !CountB2, 1)
.mirB:
      %SpriteLoop(1, .doneB, .bailB, !B, !CountB2, 1)
.doneB:
      STX !OamPtr
      LDA !Layer
      CLC
      ADC #$1000
      STA !Layer
      CMP #$3000
      BEQ +
      JMP .layer
+     LDA !SaveS
      TCS
      RTS
.bailA:                       ; the original takes over in the same loop, at the same sprite
      STX !OamPtr
      LDA !Layer
      BNE +
      JMP !PairLoopA0
+     CMP #$1000
      BNE +
      JMP !PairLoopA1
+     JMP !PairLoopA2
.bailB:
      STX !OamPtr
      LDA !Layer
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
macro ShadowLoop(mirror, neg)
?next:
      DEX
      DEX
      LDA $2600,X
      CMP #$0100
      BEQ ?blank
    if <mirror>
      LDA #$0100
      SEC
      SBC $2600,X
      XBA
    endif
      SEP #$20
      CLC
      ADC !ShOff8             ; right edge
    if <neg>
      BCC ?none               ; left of the screen: no shadow on this line
    else
      BCC +
      LDA #$FF                ; past the right side: stop at it
+
    endif
      XBA
      CLC
      ADC !ShOff8             ; left edge
    if <neg>
      BCS +
      LDA #$00                ; left of the screen: start at the side
+
    else
      BCS ?none               ; past the right side: no shadow on this line
    endif
      REP #$20
?put: STA $0000,Y
      DEY
      DEY
      CPY !ShTable
      BCS ?next
      RTS
?blank:
      LDA !ShBlank
      BRA ?put
?none:
      REP #$20
      LDA #$0001
      BRA ?put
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
      JSR .plain
      BRA .ok
+     JSR .mirror
      BRA .ok
.neg:
      STA !ShOff8
      LDA #$0001
      STA !ShBlank
      BIT !ShFlip
      BVS +
      JSR .plainNeg
      BRA .ok
+     JSR .mirrorNeg
.ok:  PLB
      CLC
      RTS
.plain:
      %ShadowLoop(0, 0)
.mirror:
      %ShadowLoop(1, 0)
.plainNeg:
      %ShadowLoop(0, 1)
.mirrorNeg:
      %ShadowLoop(1, 1)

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

SpeedEnd2:
assert SpeedEnd2 <= $C20000
