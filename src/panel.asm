// =====================================================================
//  The panel below the road (char rows 17-24): the race data on the left,
//  a map of the whole track on the right with the four karts on it.
//
//  The VIC bank $4000-$7FFF is full, so the panel lives in bank 3: at the
//  end of the road's last raster line the IRQ switches the bank ($dd00),
//  the screen and charset ($d018) and the background ($d021). The frame
//  IRQ switches back. The CPU sees RAM at $F000-$FFFF (the KERNAL is off).
//    $F000  panel screen (only rows 17-24 are shown), sprite pointers
//    $F400  sprites for the panel: the kart icon, an empty one
//    $F800  charset: 0-63 the HUD font, 64-252 the map (made when a race
//           starts), 253 a block for the big digit, 254 the map's empty
//           ground. 255 is not used: its last bytes are the CPU vectors.
//  The map's multicolour pixels: %01 ground ($d022), %10 asphalt ($d023),
//  %11 the edge (colour RAM: the track's edge colour), %00 black: the
//  start/finish line. The kart icons are sprites 0-3, used again below the
//  player's kart.
// =====================================================================
// fixed texts: character, place
.function scr(c) {
    .if (c >= 'A' && c <= 'Z') .return c - 'A' + 1
    .return c
}
.var pt = List()
.function ptxt(row, col, s) {
    .for (var i=0; i<s.size(); i++) .eval pt.add(List().add(PSCR+row*40+col+i, scr(s.charAt(i))))
    .return 0
}
.eval ptxt(PROW, 1, "LAP")
.eval ptxt(PROW, 6, "/3")
.eval ptxt(PROW+1, 2, "'")
.eval ptxt(PROW+1, 5, @"\"")
.eval ptxt(PROW+2, 6, "POS")
.eval ptxt(PROW+4, 6, "/4")
.eval ptxt(PROW+7, 5, "KMH")
pTxt:   .fill pt.size(), pt.get(i).get(1)
pTxtL:  .fill pt.size(), <pt.get(i).get(0)
pTxtH:  .fill pt.size(), >pt.get(i).get(0)
.const NPTXT = pt.size()

// the panel for this track: font, map, texts, colours, sprites
panelInit: {
        // (the font, 64 ROM characters, was copied at the start)
        // the block and the ground
        ldx #7
!:      lda #$ff
        sta PANELCS+CH_BLOCK*8,x
        lda #$55
        sta PANELCS+CH_FILL*8,x
        dex
        bpl !-
        // rows 17-24: spaces, white text; the map area: ground, multicolour
        ldx #0
!:      lda #$20
        sta PSCR+PROW*40,x
        sta PSCR+PROW*40+64,x
        lda #1
        sta $d800+PROW*40,x
        sta $d800+PROW*40+64,x
        inx
        bne !-
        ldx #MAPH-1
mr:     lda pRowL,x
        sta dst
        lda pRowH,x
        sta dst+1
        lda pRowL,x
        sta psrc
        lda pRowH,x
        and #3
        ora #$d8
        sta psrc+1
        ldy #MAPW-1
!:      lda #CH_FILL
        sta (dst),y
        lda edgeColM
        sta (psrc),y
        dey
        bpl !-
        dex
        bpl mr
        // the texts that stay
        ldx #NPTXT-1
!:      lda pTxtL,x
        sta dst
        lda pTxtH,x
        sta dst+1
        lda pTxt,x
        ldy #0
        sta (dst),y
        dex
        bpl !-
        // sprites in the panel: 0-3 the icons, 4-7 empty
        ldx #3
!:      lda #ICONPTR
        sta PSCR+$3f8,x
        lda #PEMPTYPTR
        sta PSCR+$3fc,x
        dex
        bpl !-
        ldx #63
!:      lda iconSpr,x
        sta PANELSPR,x
        lda #0
        sta PANELSPR+64,x
        dex
        bpl !-
        lda #0
        sta timeM
        sta pIcE
        lda fix21+5             // the map's ground and asphalt: the track's
        sta pC22
        lda fix22+6
        sta pC23
        // the map: the edge first, then the asphalt over it, then the line
        lda #CH_MAP0
        sta pNext
        lda #3
        sta pVal
        lda #2
        sta pBX
        lda #3
        sta pBY
        jsr track
        lda #2
        sta pVal
        lda #1
        sta pBX
        sta pBY
        jsr track
        lda #0                  // the start/finish line: black across the track
        sta pVal
        lda #0
        sta pBX
        lda #1
        sta pBY
        ldy #0
        jsr point
        jmp drawHud

// every step and the point halfway to the next one
track:  ldy #0
tl:     sty pStep
        jsr point
        ldy pStep
        iny
        tya
        and #127
        tay
        lda (mapXp),y
        ldy pStep
        clc
        adc (mapXp),y
        lsr
        sta pX
        ldy pStep
        iny
        tya
        and #127
        tay
        lda (mapYp),y
        ldy pStep
        clc
        adc (mapYp),y
        lsr
        sta pY
        jsr brush
        ldy pStep
        iny
        bpl tl
        rts

point:  lda (mapXp),y
        sta pX
        lda (mapYp),y
        sta pY
// a block of (2*pBX+1) x (2*pBY+1) pixels of pVal around pX, pY
brush:  lda pY
        sec
        sbc pBY
        sta pyy
        lda pBY
        asl
        sta pny
by:     lda pX
        sec
        sbc pBX
        sta pxx
        lda pBX
        asl
        sta pnx
bx:     jsr plot
        inc pxx
        dec pnx
        bpl bx
        inc pyy
        dec pny
        bpl by
        rts
}
pVal:   .byte 0
pBX:    .byte 0
pBY:    .byte 0
pStep:  .byte 0
pX:     .byte 0
pY:     .byte 0
pxx:    .byte 0
pyy:    .byte 0
pnx:    .byte 0
pny:    .byte 0

// one multicolour pixel pVal at pxx, pyy (0-111, 0-55) of the map
plot: {
        lda pxx
        cmp #MAPW*4
        bcs out
        lda pyy
        cmp #MAPH*8
        bcs out
        lsr
        lsr
        lsr
        tax
        lda pRowL,x
        sta dst
        lda pRowH,x
        sta dst+1
        lda pxx
        lsr
        lsr
        tay
        lda (dst),y             // this cell's character: a new one if still ground
        cmp #CH_FILL
        bne have
        lda pNext
        cmp #CH_LAST+1
        bcs out                 // no characters left
        inc pNext
        sta (dst),y
        jsr chAdr
        ldy #7
        lda #$55
!:      sta (psrc),y
        dey
        bpl !-
        bmi set
have:   jsr chAdr
set:    lda pyy
        and #7
        tay
        lda pxx
        and #3
        tax
        lda (psrc),y
        and pMask,x
        sta plTmp
        lda pVal
        beq !+
        txa
        asl
        asl
        ora pVal
        tax
        lda pBits-1,x
!:      ora plTmp
        sta (psrc),y
out:    rts
chAdr:  ldx #0                  // psrc = PANELCS + A*8
        stx psrc+1
        asl
        rol psrc+1
        asl
        rol psrc+1
        asl
        rol psrc+1
        sta psrc
        lda psrc+1
        ora #>PANELCS
        sta psrc+1
        rts
}
plTmp:   .byte 0
pMask:  .byte $3f, $cf, $f3, $fc
pBits:  .byte $40, $80, $c0, 0      // per x & 3: the value in its two bits (value 1-3)
        .byte $10, $20, $30, 0
        .byte $04, $08, $0c, 0
        .byte $01, $02, $03
pRowL:  .fill MAPH, <[PSCR+[MAPROW+i]*40+MAPCOL]
pRowH:  .fill MAPH, >[PSCR+[MAPROW+i]*40+MAPCOL]
edgeColM: .byte 9               // colour RAM of the map: multicolour + the edge colour

// a kart icon: a 4 x 4 dot with a dark rim is too fine; a solid 4 x 4 block
iconSpr: .byte $f0, 0, 0, $f0, 0, 0, $f0, 0, 0, $f0, 0, 0
         .fill 64-12, 0

// big digits 3 x 5 (bits: 3 per row, 5 rows)
bigDig: .byte %111, %101, %101, %101, %111
        .byte %010, %110, %010, %010, %111
        .byte %111, %001, %111, %100, %111
        .byte %111, %001, %011, %001, %111
        .byte %101, %101, %111, %001, %001
        .byte %111, %100, %111, %001, %111
        .byte %111, %100, %111, %101, %111
        .byte %111, %001, %010, %010, %010
        .byte %111, %101, %111, %101, %111
        .byte %111, %101, %111, %001, %111

// the race data: lap, time, position (big), speed, score
drawHud: {
        // lap
        lda lap                 // 1-3 (0 on the grid: 1)
        bne !+
        lda #1
!:      cmp #4
        bcc !+
        lda #3
!:      ora #$30
        sta PSCR+PROW*40+5
        // time M'SS"HH (alone: minutes; in a network game the seconds left)
        lda timeM
        and #15
        ora #$30
        sta PSCR+[PROW+1]*40+1
        lda timeS
        lsr
        lsr
        lsr
        lsr
        ora #$30
        sta PSCR+[PROW+1]*40+3
        lda timeS
        and #15
        ora #$30
        sta PSCR+[PROW+1]*40+4
        lda #50                 // hundredths = (50 - timeF) * 2
        sec
        sbc timeF
        asl
        ldx #$2f
!:      inx
        sec
        sbc #10
        bcs !-
        adc #$3a
        stx PSCR+[PROW+1]*40+6
        sta PSCR+[PROW+1]*40+7
        // time colour: green after a gate, red below 10 s (network game)
        ldx #1
        lda gateFl
        beq !+
        ldx #13
        bne tc
!:      lda netMode
        beq tc
        lda overT
        bne red
        lda timeS
        cmp #$10
        bcs tc
red:    ldx #2
tc:     txa
        ldx #6
!:      sta $d800+[PROW+1]*40+1,x
        dex
        bpl !-
        // position = 1 + racers ahead (player progress = lap<<13 + z + CAMOFS)
        lda #1
        sta numV
        lda lap
        asl
        asl
        asl
        asl
        asl
        ora zHi
        sta tHi
        lda zLo
        clc
        adc #CAMOFS
        sta tLo
        bcc !+
        inc tHi
!:      ldx #2
pl:     lda oLap,x
        asl
        asl
        asl
        asl
        asl
        ora oZh,x
        cmp tHi
        bcc behind
        bne ahead
        lda oZl,x
        cmp tLo
        bcc behind
ahead:  inc numV
behind: dex
        bpl pl
        // the big digit (rows 19-23, columns 1-3)
        lda numV
        asl
        asl
        adc numV                // * 5
        tax
        ldy #0
bd:     lda bigDig,x
        sta tmp
        lda #CH_BLOCK
        lsr tmp
        bcs !+
        lda #$20
!:      sta PSCR+[PROW+2]*40+3,y
        lda #CH_BLOCK
        lsr tmp
        bcs !+
        lda #$20
!:      sta PSCR+[PROW+2]*40+2,y
        lda #CH_BLOCK
        lsr tmp
        bcs !+
        lda #$20
!:      sta PSCR+[PROW+2]*40+1,y
        inx
        tya
        clc
        adc #40
        tay
        cpy #200
        bne bd
        lda numV                // its colour: yellow when leading
        ldx #7
        cmp #1
        beq !+
        ldx #1
!:      txa
        ldy #0
pc:     sta $d800+[PROW+2]*40+1,y
        sta $d800+[PROW+2]*40+2,y
        sta $d800+[PROW+2]*40+3,y
        pha
        tya
        clc
        adc #40
        tay
        pla
        cpy #200
        bne pc
        // speed = spdHi*32 + spdLo/8 (row 24: 3 digits at column 1)
        lda spdLo
        lsr
        lsr
        lsr
        sta tmp
        lda spdHi
        asl
        asl
        asl
        asl
        asl
        ora tmp
        ldx #$2f
!:      inx
        sec
        sbc #100
        bcs !-
        adc #100
        stx PSCR+[PROW+7]*40+1
        ldx #$2f
!:      inx
        sec
        sbc #10
        bcs !-
        adc #$3a
        stx PSCR+[PROW+7]*40+2
        sta PSCR+[PROW+7]*40+3
        rts
}

// every frame: the kart icons on the map (sprites 0-3 in the panel)
panelIcons: {
        lda #0
        sta pIcM
        lda #1                  // the player always
        sta pIcE
        lda zLo
        clc
        adc #CAMOFS
        sta tLo
        lda zHi
        adc #0
        ldx #0
        jsr icon
        lda myCol
        sta pIcC
        ldx #2
ol:     stx kNext2
        lda oZl,x
        sta tLo
        lda oZh,x
        inx
        jsr icon
        ldx kNext2
        lda oCol,x
        sta pIcC+1,x
        lda oDh,x               // far away (alone, no rivals): no icon
        cmp #$40
        bcs !+
        lda pIcE
        ora bitT+1,x
        sta pIcE
!:      dex
        bpl ol
        rts
// A:tLo = position on the lap, X = icon: its place on the map
icon:   asl tLo
        rol
        asl tLo
        rol
        and #127
        tay
mx:     lda mapX,y              // (the current track: set by mapTrack)
        asl
        adc #<[24+MAPCOL*8-2]
        sta pIcX,x
        bcc !+
        lda pIcM
        ora bitT,x
        sta pIcM
!:
my:     lda mapY,y
        clc
        adc #51+MAPROW*8-1
        sta pIcY,x
        rts
}
kNext2: .byte 0

// the split: at the end of the road's last line the panel's bank, screen
// and background; then its colours and the icons (sprites 0-3 are free
// below the player's kart)
irqPanel: {
        sta zsa
        stx zsx
        sty zsy
        asl $d019
body:   lda $dd00
        and #$fc                // bank 3
        sta zc
        lda #PLINE-1
        cmp $d012
        bcc late
        beq late
w:      cmp $d012               // 7-cycle loop: r = 0-6 when it saw the line
        bne w
        ldx #8                  // to the end of the line: $d021 at r+56
d:      dex
        bne d
        nop
late:   ldx zc
        ldy #D018P
        lda #0
psw:    sta $d021
        stx $dd00
        sty $d018
        lda #$08                // the message row hires: the kart names have
        sta $d016               // colours 8-15, which multicolour would turn to blocks
#if PANELCHK
        lda $d012               // test build: count the splits that missed the badline
        cmp #PLINE
        beq !+
        inc chkPan
        bne !+
        inc chkPan+1
!:      inc chkPanN
        bne !+
        inc chkPanN+1
!:
#endif
        .assert "the timed panel split stays in one page", >w, >d
        lda pC22
        sta $d022
        lda pC23
        sta $d023
        lda $d015
        and #$f0
        ora pIcE
        sta $d015
        lda $d01c
        and #$f0
        sta $d01c
        lda $d017
        and #$f0
        sta $d017
        lda $d01d
        and #$f0
        sta $d01d
        lda $d010
        and #$f0
        ora pIcM
        sta $d010
        .for (var i=0; i<4; i++) {
            lda pIcX+i
            sta $d000+2*i
            lda pIcY+i
            sta $d001+2*i
            lda pIcC+i
            sta $d027+i
        }
        lda $d012               // multicolour again for the map, from row 18
        cmp #MCLINE-1
        bcc !+
        jmp irqMc.body          // (already there)
!:      lda #MCLINE-1
        sta $d012
        lda #<irqMc
        sta $fffe
        lda #>irqMc
        sta $ffff
        lda zsa
        ldx zsx
        ldy zsy
        rti
}

// multicolour on at the end of the message row's last line: written at
// cycle 61-68, after its last character and before the map's first pixel
// (row 18 is a badline, so the CPU must be done by cycle 14). No sprite is
// on these lines: the road's end above them, the map icons start lower.
irqMc: {
        sta zsa
        stx zsx
        sty zsy
        asl $d019
body:   lda #MCLINE
w:      cmp $d012
        beq go
        bcs w
        bcc wr                  // (past it already: at once)
go:     ldx #10
d:      dex
        bne d
wr:     lda #$18
        sta $d016
        .assert "the timed multicolour switch stays in one page", >w, >d
        lda #FRAMELINE
        sta $d012
        lda #<irqFrame
        sta $fffe
        lda #>irqFrame
        sta $ffff
        lda zsa
        ldx zsx
        ldy zsy
        rti
}
#if PANELCHK
chkPan:  .word 0                // splits after the panel's first line
chkPanN: .word 0                // all splits
#endif
pC22:   .byte 8                 // the map: ground, asphalt
pC23:   .byte 12
