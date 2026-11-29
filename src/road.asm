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
        lda rowLo+12,x
        sta rowPtr
        sta edgeL.smcF+1
        sta edgeR.smcF+1
        lda rowHi+12,x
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
//  The map (sprite 6, top right) with a dot for the kart, and the start
//  light (sprite 7, before the start and at GO). Alone on the track only:
//  in a network game the multiplexer needs sprites 4-7.
// =====================================================================
.const MAPSX    = 24+320-48-6   // the map sprite (expanded): screen position
.const MAPSY    = 70
.const LIGHTX   = 24+160-24
.const LIGHTY   = 68
mapSprites: {
        lda netMode
        beq !+
        rts
!:      ldx shBase
        lda #<MAPSX
        sta shadow+12,x
        lda #MAPSY
        sta shadow+13,x
        lda #15
        sta shadow+26,x
        lda #MAPPTR
        sta shadow+30,x
        lda msb
        ora #$40
        sta msb
        lda expo
        ora #$40
        sta expo
        lda ena
        ora #$c0
        sta ena
        // sprite 7: the start light, or the kart's dot on the map
        lda gameMode
        beq dot
        lda raceState
        bne green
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
        bne dot
        lda timeS               // the first second after GO: all green
        bne dot
        ldy #4
        lda #5
light:  sta shadow+27,x
        lda #<LIGHTX
        sta shadow+14,x
        lda #LIGHTY
        sta shadow+15,x
        lda msb
        and #$7f
        sta msb
        lda expo
        ora #$80
        sta expo
        jmp frame
dot:    lda zLo                 // the kart's step: (z + CAMOFS) >> 6
        clc
        adc #CAMOFS
        sta tLo
        lda zHi
        adc #0
        sta tHi
        lda tLo
        asl
        rol tHi
        asl
        rol tHi
        lda tHi
        and #127
        tay
mx:     lda mapX,y              // (the current track: set by mapTrack)
        clc
        adc #<[MAPSX-2]
        sta shadow+14,x
        lda #0
        adc #>[MAPSX-2]
        beq !+
        lda msb
        ora #$80
        sta msb
!:
my:     lda mapY,y
        clc
        adc #MAPSY-2
        sta shadow+15,x
        lda #7                  // yellow: it stands out on the grey map
        sta shadow+27,x
        ldy #5
frame:  lda #LIGHTPTR
        sta shadow+31,x
        cpy lightNow            // a new picture: copy it into the sprite
        beq !+
        sty lightNow
        lda lightLo,y
        sta src+1
        lda lightHi,y
        sta src+2
        ldy #62
src:    lda $ffff,y
        sta LIGHTSPR,y
        dey
        bpl src
!:      rts
}
lightNow:    .byte $ff
lightLo:     .fill 6, <[lightFrames+63*i]
lightHi:     .fill 6, >[lightFrames+63*i]

// the track's map into the map sprite, and the tables for the dot
mapTrack: {
        ldx trackNo
        lda mapSL,x
        sta src+1
        lda mapSH,x
        sta src+2
        ldy #62
src:    lda $ffff,y
        sta MAPSPR,y
        dey
        bpl src
        lda mapXL,x
        sta mapSprites.mx+1
        lda mapXH,x
        sta mapSprites.mx+2
        lda mapYL,x
        sta mapSprites.my+1
        lda mapYH,x
        sta mapSprites.my+2
        lda #$ff
        sta lightNow
        rts
}
mapSL:       .fill NTRACKS, <[mapSpr+63*i]
mapSH:       .fill NTRACKS, >[mapSpr+63*i]
mapXL:       .fill NTRACKS, <[mapX+128*i]
mapXH:       .fill NTRACKS, >[mapX+128*i]
mapYL:       .fill NTRACKS, <[mapY+128*i]
mapYH:       .fill NTRACKS, >[mapY+128*i]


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
        cmp #NLINES
        bcs out                 // too near (under the kart) or too far
        cmp cutL
        bcc out                 // behind a hill crest
        sta zx0                 // first road line of the band
        tya
        sec
        sbc #SLDEEP/4
        bcc bottom
        tay
        lda lnD4,y
        cmp #NLINES
        bcc !+
bottom: lda #NLINES             // to the bottom of the screen
!:      cmp zx0
        bne !+
        adc #0                  // (C set) at least one line
!:      sta zx1
        // the end first: colours as they are at that line
        cmp #NLINES
        bcs top
        tax
        lda lineRas,x
        jsr insert
        lda L22-1,y             // the road colour from the entry before
        sta L22,y
top:    ldx zx0
        lda lineRas,x
        jsr insert
        sty mL                  // the band's first entry
        lda #1                  // white road, the ground as it is
        sta L22,y
        // entries inside the band: white road too
        ldx zx1
        lda lineRas,x
        sta mR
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
        rts
}
