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
!OamPtr   = $DA               ; next free entry of the sprite table ($017E up)
; scratch the original code owns and nothing reads afterwards
!W        = $B6
!KX       = $88
!KY       = $8A
!P92      = $B8
!P30      = $BE

; ---- tables in bank $81 (data bank while the sprite code runs)
!SlotAttr = $A91E             ; word per sprite of a figure: its tile number
!SlotUp   = $A93E             ; word per sprite: offset of its entry in the upload list
!GfxOffs  = $A99A

; =========================================================================================
if !TEST
  org !HookSingle
      JSR TestSingle
else
  org !HookSingle
      JSR FastSingle
endif

org $C16F03
; -----------------------------------------------------------------------------------------
; One sprite, written straight into the table.  X = table pointer, Y = list index.
; kind: 0 = 16x16, 1 = 16x16 with the extra palette bit (kinds 5 and 6), 2 = 8x8 (kind 8).
; flip: figure mirrored left to right.  Falls out of the bottom with the sprite stored.
; Anything unusual (off the screen's edge) goes to ?bail with nothing stored for this sprite.
macro Sprite(kind, flip, bail)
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
      LDA [!Offs],Y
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
      LDA [!Offs],Y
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

; The loop over a figure's sprites.  Ends at .done with X = table pointer.
macro SpriteLoop(flip, done, bail)
?next:
      LDA [!Tiles],Y
      TCS
      AND #$0F00
      CMP #$0500
      BCS ?other
?norm:
      %Sprite(0, <flip>, <bail>)
?step:
      INY
      INY
      CPY !Count2
      BNE ?next
      JMP <done>
?other:
      CMP #$0700
      BCC ?pal
      BEQ ?norm
      CMP #$0800
      BEQ ?small
      JMP <bail>
?pal:
      %Sprite(1, <flip>, <bail>)
      JMP ?step
?small:
      %Sprite(2, <flip>, <bail>)
      JMP ?step
endmacro

; -----------------------------------------------------------------------------------------
; A figure on its own.  In: X = figure record.  Replaces $C1:18E7.
FastSingle:
      LDA $B4,X
      BPL +
      JMP !ObjSingle          ; mirrored top to bottom: rare, the original can do it
+
      ; the original's setup, unchanged
      STZ $81
      TSC
      STA !SaveS
      TXA
      CLC
      ADC #$00C6
      STA !UpBase
      LDA $A6,X
      STA !Upload
      LDA $AA,X
      STA !Attr
      LDA $B2,X
      STA !Prio
      LDA $B4,X
      STA !Flip
      LDA $B6,X
      SEC
      SBC $0FA3
      STA !FigX
      LDA $B8,X
      SEC
      SBC $0FA5
      STA !FigY
      TXY
      LDA $B0,X
      ASL A
      ASL A
      TAX
      LDA $DB8005,X
      AND #$00FF
      ASL A
      STA !Count2
      ADC $00AC,Y
      TAY
      LDA $DB8002,X
      STA !Tiles
      ADC $A8BC,Y
      STA !Offs
      SEP #$20
      LDA $DB8004,X
      STA !Tiles+2
      ADC #$00
      STA !Offs+2
      REP #$20

      ; the tile upload list, when the figure's pose is new
      LDA !Upload
      BEQ .noUpload
      LDY #$0000
-     LDA [!Tiles],Y
      STA !W
      LDA !W+1
      AND #$000F
      ASL A
      TAX
      LDA !Upload
      CLC
      ADC !SlotUp,Y
      TCS
      TXA
      ADC !UpBase
      TAX
      LDA $00,X
      STA $82
      LDA !W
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
      INY
      INY
      CPY !Count2
      BNE -
.noUpload:
      ; what is the same for every sprite of the figure
      LDA !FigY
      SEC
      SBC #$0080
      STA !KY
      LDA !Flip
      AND #$3FFF
      ORA !Attr
      TAX
      ORA !Prio
      STA !P92
      TXA
      ORA #$3000
      STA !P30
      LDX !OamPtr
      LDY #$0000
      BIT !Flip
      BVC +
      JMP .mirrored
+     LDA !FigX
      SEC
      SBC #$0080
      STA !KX
      %SpriteLoop(0, .done, .bail)
.mirrored:
      LDA !FigX
      CLC
      ADC #$0071
      STA !KX
      %SpriteLoop(1, .done, .bail)
.done:
      STX !OamPtr
      LDA !SaveS
      TCS
      RTS
.bail:                        ; the original takes the figure from this sprite on
      STX !OamPtr
      JMP !ObjSingleLoop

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
endif

SpeedEnd:
assert SpeedEnd <= $C18000
