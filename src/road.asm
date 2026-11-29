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
//  Rows 1-12 have slanted edges (pre-built slope characters, 4 steps of
//  2 raster lines per row); row 0, at the horizon, is flat.
// =====================================================================
.label gxL      = $c8           // shift * 512 at the current boundary (16-bit signed)
.label gxH      = $c9
.label gdL      = $ca           // its change per row (16-bit signed)
.label gdH      = $cb
.label gk       = $cc           // the curve of the current row (signed)
.label gt       = $cd
.const H0       = 3             // row 0: half the road and the rumble strip
.const W0       = 1

// --- road centre and edges at the 14 row boundaries -------------------
roadGeom: {
        // the camera's sideways position: ps[b] = camX * scale(b)
        lda camX
        cmp #$80
        ror
        clc
        adc #64
        ldx #0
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

// boundary X: centre = 80 + x/512 - ps[X];
// bChg = changed since this buffer showed the road
setB: {
        lda gxH
        cmp #$80
        ror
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
        lda bChg
        ora bChg+1
        beq !+
        jsr row0
!:      ldx #NROWS-1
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
        // dashed centre line: a stripe in the rumble colour, so it moves
        // with the bands; only inside the road, from row 3 on
        ldx rowI
        lda bCLo,x
        clc
        adc bCLo+1,x
        sta tLo
        lda bCHi,x
        adc bCHi+1,x
        cmp #$80
        ror
        ror tLo                 // centre of the row (multicolour pixels)
        cmp #0
        bne clNone
        lda tLo
        lsr
        lsr
        sta zx1                 // its cell
        cmp nLe
        bcc clNone
        cmp nRs
        bcs clNone
        txa
        asl
        asl
        sta tmp
        lda tLo
        and #3
        ora tmp
        tay
        lda clCode,y
        cmp #$ff
        beq clNone
        ldy zx1
        sta (rowPtr),y
        jmp clOld
clNone: lda #$ff
        sta zx1
clOld:  ldx oi                  // the old one back to road
        ldy oCl,x
        cpy zx1
        beq next
        cpy nLe
        bcc clSet
        cpy nRs
        bcs clSet
        lda #$55
        sta (rowPtr),y
clSet:  lda zx1
        sta oCl,x
next:   ldx rowI
        dex
        beq !+
        jmp rl
!:      rts
}

// row 0 (the horizon): flat edges at the middle of the row, drawn whole
row0: {
        lda rowLo+12
        sta rowPtr
        lda rowHi+12
        clc
        adc backAdd
        sta rowPtr+1
        lda bCLo
        clc
        adc bCLo+1
        sta cLo
        lda bCHi
        adc bCHi+1
        cmp #$80
        ror
        sta cHi
        ror cLo
        ldx #3
eg:     lda cLo
        clc
        adc r0Ofs,x
        sta eLo
        lda cHi
        adc r0OfsH,x
        sta eHi
        jsr clamp
        sta r0E,x               // L0, L1, R0, R1 (then 160)
        dex
        bpl eg
        lda #0
        sta zx0
        ldx #0
sp:     stx gt
        lda r0E,x
        sta zx1
        lda r0Pat,x
        sta pat
        jsr span                // (uses X)
        lda zx1
        sta zx0
        ldx gt
        inx
        cpx #5
        bne sp
        rts
}
r0Ofs:       .byte <[-H0-W0], <[-H0], H0, H0+W0
r0OfsH:      .byte $ff, $ff, 0, 0
r0Pat:       .byte $00, $aa, $55, $aa, $00
r0E:         .byte 0, 0, 0, 0, 160

// centre line character per row*4 + pixel: 1 pixel wide far, 2 nearer
.function clCodeOf(r, p) {
    .if (r < 3) .return $ff
    .if (rowBand(r) == 0) .return CL0 + p
    .return [rowBand(r) == 1 ? CL1 : CL2] + min(p, 2)
}
clCode:      .fill 13*4, clCodeOf(floor(i/4), mod(i, 4))
halfW:       .fill 13, round(64*bScale(i)) + rowW(i)   // half road + rumble at the top of row i
dHalf:       .fill 13, round(64*bScale(i+1)) - round(64*bScale(i))
// distance of the middle of each road row: KZ / (line + 1)
rowDL:       .fill NROWS, <round(KZ/[8*i+5])
rowDH:       .fill NROWS, >round(KZ/[8*i+5])
