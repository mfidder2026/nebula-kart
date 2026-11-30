// =====================================================================
//  The road, built the way OutRun builds it
//
//  Geometry: the track is a list of 64-unit steps, each with a curve.
//  roadCurve holds that curve smoothed over four steps, so a bend fades in
//  and out. Going up the screen from the kart (row boundary 13) to the
//  horizon, every road row adds the curve found at its own distance to a
//  slope, and the slope to a sideways shift (x += dx; dx += curve). So a
//  bend first shows at the horizon and comes towards the kart, and the
//  road under the kart always points straight ahead.
//
//  Drawing: every road row that changed is drawn into the back buffer in
//  every frame, so the screen always shows one whole road. When a frame
//  needs more time, the swap simply waits; rows are never left behind.
//  Every row has slanted edges (pre-built slope characters, 4 steps of
//  2 raster lines per row): grass, a thin white line, asphalt.
// =====================================================================
.label gxL      = $c8           // shift * 512 at the current boundary (16-bit signed)
.label gxH      = $c9
.label gdL      = $ca           // its change per row (16-bit signed)
.label gdH      = $cb
.label gk       = $cc           // the curve of the current row (signed)
.label gt       = $cd

// --- road centre and edges at the 14 row boundaries -------------------
roadGeom: {
        // the camera's sideways position: ps[b] = camX * scale(b)
        lda camX                // camX/2 + 32, 0..63
        cmp #$80
        ror
        clc
        adc #32
        bpl !+
        lda #0
!:      cmp #64
        bcc !+
        lda #63
!:      ldx #0
        stx ptrP+1
        .for (var i=0; i<4; i++) { asl; rol ptrP+1 }
        sta ptrP
        sta ptrH
        lda ptrP+1
        clc
        adc #>psHiT
        sta ptrH+1
        lda ptrP+1
        adc #>psLoT
        sta ptrP+1
        lda #0
        sta gxL
        sta gxH
        sta gdL
        sta gdH
        ldx #13                 // the boundary at the kart: no shift
        jsr setB
        ldx #NROWS-1
row:    // D = z + the distance of this row's middle
        lda zLo
        clc
        adc rowDL,x
        sta tLo
        lda zHi
        adc rowDH,x
        asl tLo
        rol
        asl tLo
        rol
        and #127
        tay                     // the step: D >> 6
        lda tLo                 // eighths of the step: bits 5-3 of D, now bits 7-5
        sta gt
        lda roadCurve,y
        sta gk
        iny
        tya
        and #127
        tay
        lda roadCurve,y
        sec
        sbc gk                  // towards the next step's curve:
        beq kOk                 // k += (next - k) * eighths / 8
        cmp #$80
        ror                     // d/2 for bit 7 of gt, d/4 for bit 6, d/8 for bit 5
        asl gt
        bcc !+
        tay
        clc
        adc gk
        sta gk
        tya
!:      cmp #$80
        ror
        asl gt
        bcc !+
        tay
        clc
        adc gk
        sta gk
        tya
!:      cmp #$80
        ror
        asl gt
        bcc kOk
        clc
        adc gk
        sta gk
kOk:    // over the 8 lines of the row: x += 8*dx + 36*k, dx += 8*k
        // (x is kept / 8: x += dx + 4.5*k)
        lda gk                  // (-32..32)
        clc
        adc #32
        tay
        lda gxL
        clc
        adc gdL
        sta gxL
        lda gxH
        adc gdH
        sta gxH
        lda gxL
        clc
        adc k45L,y
        sta gxL
        lda gxH
        adc k45H,y
        sta gxH
        lda gdL
        clc
        adc k8L,y
        sta gdL
        lda gdH
        adc k8H,y
        sta gdH
        jsr setB                // the row's top boundary
        dex
        bmi !+
        jmp row
!:      rts
}

// boundary X: centre = 80 + x/256 - ps[X];
// bChg = changed since this buffer showed the road
setB: {
        lda gxH                 // x / 256: the shift in multicolour pixels
        ldy #0
        ora #0
        bpl !+
        dey
!:      clc
        adc #80
        sta cLo
        tya
        adc #0
        sta cHi
        txa
        tay
        lda cLo
        sec
        sbc (ptrP),y
        sta cLo
        sta bCLo,x
        lda cHi
        sbc (ptrH),y
        sta cHi
        sta bCHi,x
        txa
        ora oBase
        tay
        lda #0
        sta bChg,x
        lda cLo
        cmp oCBlo,y
        bne ch
        lda cHi
        cmp oCBhi,y
        beq same
ch:     lda cLo
        sta oCBlo,y
        lda cHi
        sta oCBhi,y
        inc bChg,x
same:   rts
}

// --- the road rows of the back buffer ---------------------------------
roadRows: {
        ldx #NROWS-1
rl:     stx rowI
        lda bChg,x
        ora bChg+1,x
        bne doRow
        jmp next
doRow:
#if PROF
        inc profRows
        bne !+
        inc profRows+1
!:
#endif
        lda rowLo+4,x
        sta rowPtr
        sta edgeL.smcF+1
        sta edgeR.smcF+1
        lda rowHi+4,x
        clc
        adc backAdd
        sta rowPtr+1
        sta edgeL.smcF+2
        sta edgeR.smcF+2
        txa
        ora oBase
        sta oi
        // left edge (grass|rumble): a = c - half - rumble, d = its change over the row
        lda bCLo+1,x
        sec
        sbc bCLo,x
        sta gt                  // the centre's change over the row
        sec
        sbc dHalf,x
        sta dd
        lda bCLo,x
        sec
        sbc halfW,x
        sta aLo
        lda bCHi,x
        sbc #0
        sta aHi
        txa
        asl
        tay
edgeL:  slopeEdge()
        lda ncs
        sta nLs
        lda nce
        sta nLe
        // right edge (road|rumble): a = c + half, d = its change over the row
        ldx rowI
        lda gt
        clc
        adc dHalf,x
        sta dd
        lda bCLo,x
        clc
        adc halfB,x
        sta aLo
        lda bCHi,x
        adc #0
        sta aHi
        txa
        asl
        tay
        iny
edgeR:  slopeEdge()
        lda ncs
        sta nRs
        lda nce
        sta nRe
        // Only the cells that differ from what this buffer shows are written:
        // grass that was edge or road: [oLs, nLs)
        ldx oi
        lda #0
        ldy oLs,x
        cpy nLs
        bcs g1
!:      sta (rowPtr),y
        iny
        cpy nLs
        bne !-
g1:     // road between the edges, except cells that were road already
        lda oLe,x
        cmp nLe
        bcs !+
        lda nLe
!:      sta mL                  // max(oLe, nLe)
        lda oRs,x
        cmp nRs
        bcc !+
        lda nRs
!:      sta mR                  // min(oRs, nRs)
        ldy nLe
        lda mL
        cmp mR
        bcs r2
        lda #$55
        cpy mL
        bcs r1
!:      sta (rowPtr),y
        iny
        cpy mL
        bne !-
r1:     ldy mR
r2:     lda #$55
        cpy nRs
        bcs g2
!:      sta (rowPtr),y
        iny
        cpy nRs
        bne !-
g2:     // grass right of the edge: [nRe, oRe)
        lda oRe,x
        sta zx1
        lda #0
        ldy nRe
        cpy zx1
        bcs g3
!:      sta (rowPtr),y
        iny
        cpy zx1
        bne !-
g3:     lda nLs
        sta oLs,x
        lda nLe
        sta oLe,x
        lda nRs
        sta oRs,x
        lda nRe
        sta oRe,x
next:   ldx rowI
        dex
        bmi !+
        jmp rl
!:      rts
}

halfW:       .fill 13, round(HALFW*bScale(i)) + rowW(i)   // half road + edge line at the top of row i
dHalf:       .fill 13, round(HALFW*bScale(i+1)) - round(HALFW*bScale(i))
// distance of the middle of each road row: KZ / (line + 1)
rowDL:       .fill NROWS, <round(KZ/[8*i+5])
rowDH:       .fill NROWS, >round(KZ/[8*i+5])

// =====================================================================
//  The starter: an alien on a hover saucer (sprite 4) holds a rod (sprite
//  5) with the start light on its line: the housing in sprite 7
//  (multicolour), the lit lamps over it in sprite 6 (hires). It comes down
//  in the countdown's first second, shows red, red, red, green, and flies
//  up and away a second after GO. Alone on the track only: in a network
//  game the multiplexer needs sprites 4-7. While it is there, slots 0 and
//  1 take rivals only below it.
// =====================================================================
mapSprites: {
        lda #0
        sta lightOn
        lda netMode
        beq !+
        rts
!:      lda gameMode            // the demo has no starter
        bne !+
        rts
!:      ldx shBase
        lda raceState
        bne green
        lda cntT                // coming down: 1 line per tick above 150 ticks
        sec
        sbc #150
        bcs !+
        lda #0
!:      sta sDy
        ldy #0                  // lamps lit: 0 above 150 ticks, then 1, 2, 3
        lda cntT
        cmp #151
        bcs lamps
        iny
        cmp #101
        bcs lamps
        iny
        cmp #51
        bcs lamps
        iny
lamps:  lda #2                  // red
        bne light
green:  cmp #1
        bne gOff
        lda timeM               // only in the race's first minute (the seconds
        bne gOff                // come round to 0 again every minute)
        lda #0
        sta sDy
        lda timeS               // GO: green; a second later it flies away
        beq gGo
        cmp #1
        bne gOff
        lda #50
        sec
        sbc timeF
        asl
        sta sDy
gGo:    ldy #4
        lda #5
        bne light
gOff:   rts
light:  sta shadow+26,x         // sprite 6: the lit lamps
        lda #1
        sta lightOn
        lda #11                 // sprite 7: the housing, dark grey
        sta shadow+27,x
        lda #5                  // the alien: green; its rod: light grey
        sta shadow+24,x
        lda #15
        sta shadow+25,x
        lda #FIGX
        sta shadow+8,x
        lda #RODX
        sta shadow+10,x
        lda #LIGHTX
        sta shadow+12,x
        sta shadow+14,x
        lda #FIGY
        sec
        sbc sDy
        bcs !+
        lda #0
!:      sta shadow+9,x
        lda #RODY
        sec
        sbc sDy
        bcs !+
        lda #0
!:      sta shadow+11,x
        lda #LIGHTY
        sec
        sbc sDy
        bcs !+
        lda #0
!:      sta shadow+13,x
        sta shadow+15,x
        lda msb
        and #$0f
        sta msb
        lda expo
        ora #$f0
        sta expo
        lda ena
        ora #$f0
        sta ena
        lda #FIGPTR
        sta shadow+28,x
        lda #RODPTR
        sta shadow+29,x
        lda #LIGHTPTR
        sta shadow+30,x
        lda #HOUSEPTR
        sta shadow+31,x
        cpy lightNow            // a new picture: copy it into the sprite
        beq off
        sty lightNow
        lda lightLo,y
        sta src+1
        lda lightHi,y
        sta src+2
        ldy #62
src:    lda $ffff,y
        sta LIGHTSPR,y
        lda houseData,y         // (the housing never changes)
        sta HOUSESPR,y
        dey
        bpl src
off:    rts
}
sDy:         .byte 0            // the starter's height above its place
lightNow:    .byte $ff
lightOn:     .byte 0            // 1: the start light uses slot 1 (sprites 6, 7) at the top
lightLo:     .fill 5, <[lightFrames+63*i]
lightHi:     .fill 5, >[lightFrames+63*i]

// this track's map points for the panel (panelInit draws the map)
mapTrack: {
        ldx trackNo
        lda mapXL,x
        sta mapXp
        sta panelIcons.mx+1
        lda mapXH,x
        sta mapXp+1
        sta panelIcons.mx+2
        lda mapYL,x
        sta mapYp
        sta panelIcons.my+1
        lda mapYH,x
        sta mapYp+1
        sta panelIcons.my+2
        lda lineCol,x           // the map's edge: the track's edge colour
        ora #8
        sta edgeColM
        lda #$ff
        sta lightNow
        rts
}
mapXL:       .fill NTRACKS, <[mapX+128*i]
mapXH:       .fill NTRACKS, >[mapX+128*i]
mapYL:       .fill NTRACKS, <[mapY+128*i]
mapYH:       .fill NTRACKS, >[mapY+128*i]


// =====================================================================
//  Red and white stripes on the edges: $d023 (the edge colour) changes at
//  the raster line where a stripe begins. A stripe is 32 units long; from
//  road line STRIPEL on (where a stripe is at least 3 lines tall), above it
//  the edge keeps the track's colour. Every list entry carries all colours,
//  so a stripe's colour goes into each entry below its start. In: gt = the
//  end of the list.
// =====================================================================
.const STRIPEA  = 2             // red
.const STRIPEB  = 1             // white
stripes: {
#if NOSTRIPES
        rts
#endif
        lda zHi                 // zh = z / 2 (only its low 5 bits count)
        lsr
        lda zLo
        ror
        sta zh
        // from road line STRIPEL: the colour there
        lda hD2+STRIPEL
        clc
        adc zh
        jsr colOf
        lda #HORIZON+STRIPEL
        jsr stripeAt
        // the stripes' starts below it: h + zh a multiple of 16
        lda hD2+STRIPEL
        clc
        adc zh
        and #15
        sta hb
        lda hD2+STRIPEL
        sec
        sbc hb
        ldx hb
        bne sl
        sec
        sbc #16
sl:     sta hb
        cmp hD2+LCOLMAX         // below the last line with colour changes: done
        bcc done
        beq done
        tax
        lda firstBelow2,x
        cmp #$ff
        beq done
        clc
        adc #HORIZON
        tax                     // not on a badline: the CPU may get no cycle
        and #7                  // there (with sprites), so one line later
        cmp #3
        bne !+
        inx
!:      txa
        pha
        lda hb                  // the colour just below the start
        sec
        sbc #1
        clc
        adc zh
        jsr colOf
        pla
        jsr stripeAt
        lda hb
        sec
        sbc #16
        bcs sl
done:   rts
colOf:  and #$10
        beq !+
        lda #STRIPEA
        .byte $2c               // (bit: skips the next lda)
!:      lda #STRIPEB
        sta sCol
        rts
}
zh:          .byte 0
hb:          .byte 0
sCol:        .byte 0

// the stripe colour sCol from raster line A on: an entry within one line
// of it (the interrupt needs two lines between two of them), or a new one
stripeAt: {
        sta tmp2
        ldx back
        lda listBaseTab,x
        tay
!:      lda Lline,y
        beq new
        sec
        sbc tmp2
        clc
        adc #2
        cmp #5                  // line - A in -2..2
        bcc set
        iny
        bne !-
new:    lda tmp2
        jsr insert
set:    lda sCol
!:      sta L23,y               // this entry and all below it
        iny
        ldx Lline,y
        bne !-
        rts
}

// =====================================================================
//  The start/finish line: a white band across the asphalt, made with the
//  colour list ($d022 = white between two raster lines). In: X = the end
//  of this buffer's colour list (its terminator).
// =====================================================================
.const SLDEEP   = 24            // how deep the line is (units of distance)
startLine: {
        stx gt                  // the end of the list
        // distance to the line: (CAMOFS - z) & $1fff (the kart crosses it at the lap)
        lda #<CAMOFS
        sec
        sbc zLo
        sta tLo
        lda #>CAMOFS
        sbc zHi
        and #$1f
        cmp #4                  // only nearer than 1024
        bcs out
        sta tHi
        lda tLo
        lsr tHi
        ror
        lsr tHi
        ror
        tay                     // D / 4
        lda lnD4,y
        cmp #LCOLMAX+1
        bcs out                 // too near (under the kart) or too far
        sta zx0                 // first road line of the band
        tya
        sec
        sbc #SLDEEP/4
        bcc bottom
        tay
        lda lnD4,y
        cmp #LCOLMAX+1
        bcs bottom
        sta zx1
        // the IRQ needs 3 raster lines between two colour changes
        sec
        sbc zx0
        cmp #3
        bcs !+
        lda zx0
        adc #3                  // (C clear)
        cmp #LCOLMAX+1
        bcs bottom
        sta zx1
!:      // the end first: the road colour again
        ldx zx1
        lda lineRas,x
        jsr nearEntry
        lda fix22+FX_ROAD+2
        sta L22,y
        lda Lline,y
        sta mR
        jmp top
bottom: lda #$ff                // the band goes on to the bottom of the screen
        sta mR
top:    ldx zx0
        lda lineRas,x
        jsr nearEntry
        lda #1                  // white road, the ground as it is
        sta L22,y
        // entries inside the band: white road too
!:      iny
        lda Lline,y
        beq out
        cmp mR
        bcs out
        lda #1
        sta L22,y
        bne !-
out:    rts
}

// the list entry for a colour change at raster line A: an entry within one
// line of it (the IRQ needs two lines between two changes), or a new one.
// Out: Y = its index
nearEntry: {
        sta tmp2
        ldx back
        lda listBaseTab,x
        tay
!:      lda Lline,y
        beq new
        sec
        sbc tmp2
        clc
        adc #1
        cmp #3                  // line - A in -1..1
        bcc found
        iny
        bne !-
new:    lda tmp2
        jmp insert
found:  rts
}

// a new list entry at raster line A (sorted in): copies the colours of the
// entry before it, out: Y = its index; gt = the end of the list
insert: {
        sta tmp2
        ldx back
        lda listBaseTab,x
        tay
!:      lda Lline,y             // the first entry below the line
        beq found
        cmp tmp2
        beq !+
        bcs found
!:      iny
        bne !--
found:  sty tmp
        ldx gt                  // move [Y, end] up by one
!:      lda Lline,x
        sta Lline+1,x
        lda L21,x
        sta L21+1,x
        lda L22,x
        sta L22+1,x
        lda L23,x
        sta L23+1,x
        lda L18,x
        sta L18+1,x
        lda L16,x
        sta L16+1,x
        cpx tmp
        beq !+
        dex
        bne !-
!:      inc gt
        ldy tmp
        lda tmp2
        sta Lline,y
        lda L21-1,y
        sta L21,y
        lda L22-1,y
        sta L22,y
        lda L23-1,y
        sta L23,y
        lda #0
        sta L18,y
        lda Lline-1,y           // after the horizon entry (its first two road
        cmp #HORIZON            // lines in the ground's colours): the road's
        bcs !+
        lda fix22+6
        sta L22,y
        lda fix23+6
        sta L23,y
!:      rts
}
