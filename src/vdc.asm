// =====================================================================
//  NEBULA KART - C128 race monitor on the 80-column screen (8563 VDC)
//  Runs in C64 mode: on a C128 the VDC stays at $D600/$D601. The game
//  checks for a C128 first ($D030 reads $FF on a C64), because on a C64
//  $D600 is a mirror of the SID.
//  VDC RAM: screen $0000, attributes $0800, font $2000 (from the C64 ROM).
//  The screen shows the track map with all four karts, the standings,
//  the time, the score and the speed.
//
//  Assembled for $E000 but stored at $5000 (block A) and $6000 (block B)
//  in the program file; start copies both up before anything else.
// =====================================================================

.const MAPC0   = 1              // map area: columns 1-54, rows 3-23
.const MAPR0   = 3
.const PANEL   = 57             // info panel from column 57
// VDC attribute: bit 6 reverse, bits 0-3 colour (RGBI)
.const VA_REV  = $40

*=VSTAGEA "VDC code (runs at $E000)"
.pseudopc VHIGHA {

// --- register write: X = register, A = value
vdcW: {
        stx $d600
!:      bit $d600
        bpl !-
        sta $d601
        rts
}
// update address = A (hi) / Y (lo)
vdcAddr: {
        ldx #18
        jsr vdcW
        tya
        ldx #19
        jmp vdcW
}
// data byte A at the update address (which then moves on)
vdcPut: {
        ldx #31
        stx $d600
!:      bit $d600
        bpl !-
        sta $d601
        rts
}
// A = value, Y = count (0 = 256): repeat at the update address
vdcFill: {
!:      pha
        jsr vdcPut
        pla
        dey
        bne !-
        rts
}

// once at the start: a C128? then set up the 80-column screen
vdcStart: {
        lda #0
        sta hasVdc
        lda $d030               // C64: $FF, C128 in C64 mode: the 2 MHz register
        cmp #$ff
        bne !+
        rts
!:      lda #1
        sta hasVdc
        ldx #0
!:      cpx #30
        beq skip
        cpx #31
        beq skip
        lda vdcTab,x
        jsr vdcW
skip:   inx
        cpx #37
        bne !-
        // the C64 ROM font, 8 bytes used of every 16
        lda #$31                // font ROM at $D000; KERNAL stays out (this code runs at $E000)
        sta $01
        ldx #0
!:      .for (var p=0; p<8; p++) {
            lda $d000+p*256,x
            sta VSTAGEA+p*256,x
        }
        inx
        bne !-
        lda #$35
        sta $01
        lda #$20
        ldy #$00
        jsr vdcAddr
        lda #<VSTAGEA
        sta vp
        lda #>VSTAGEA
        sta vp+1
        ldx #0                  // 256 characters
ch:     txa
        pha
        ldy #0
!:      lda (vp),y
        jsr vdcPut
        iny
        cpy #8
        bne !-
        lda #0
        ldy #8
        jsr vdcFill
        lda vp
        clc
        adc #8
        sta vp
        bcc !+
        inc vp+1
!:      pla
        tax
        inx
        bne ch
        jmp vdcClear
}

// whole screen: spaces, white
vdcClear: {
        lda #$00
        tay
        jsr vdcAddr
        ldx #8                  // 8 x 256 = $800 characters
!:      txa
        pha
        lda #$20
        ldy #0
        jsr vdcFill
        pla
        tax
        dex
        bne !-
        lda #$08
        ldy #$00
        jsr vdcAddr
        ldx #8
!:      txa
        pha
        lda #15
        ldy #0
        jsr vdcFill
        pla
        tax
        dex
        bne !-
        rts
}

// text: string at vp (length vl) at screen row/column vr/vc, attribute va
vdcText: {
        jsr vdcRC
        ldy #0
!:      lda (vp),y
        sty vt
        jsr vdcPut
        ldy vt
        iny
        cpy vl
        bne !-
        // attributes
        lda vAdr+1
        clc
        adc #8
        ldy vAdr
        jsr vdcAddr
        lda va
        ldy vl
        jmp vdcFill
}
// vAdr = vr*80 + vc, set as the update address
vdcRC: {
        ldx vr
        lda rowLo80,x
        clc
        adc vc
        sta vAdr
        lda rowHi80,x
        adc #0
        sta vAdr+1
        ldy vAdr
        jmp vdcAddr
}
// one cell: char A, attribute X at screen address vAdr
vdcCell: {
        sta vt
        stx vt2
        lda vAdr+1
        ldy vAdr
        jsr vdcAddr
        lda vt
        jsr vdcPut
        lda vAdr+1
        clc
        adc #8
        ldy vAdr
        jsr vdcAddr
        lda vt2
        jmp vdcPut
}

.macro vtext(row, col, adr, len, attr) {
        lda #row
        sta vr
        lda #col
        sta vc
        lda #<adr
        sta vp
        lda #>adr
        sta vp+1
        lda #len
        sta vl
        lda #attr
        sta va
        jsr vdcText
}

// --- the title: the 40-column line about the monitor, a page on the VDC
vdcTitle: {
        lda hasVdc
        bne !+
        rts
!:      ldx #39
!:      lda c128Line,x
        sta TSCR+24*40,x
        dex
        bpl !-
        jsr vdcClear
        vtext(6, 26, vtLogo, 28, 7)
        vtext(9, 22, vtSub, 36, 15)
        vtext(14, 24, vtWait, 32, 14)
        rts
}

// --- a race starts: header, map, panel
vdcTrack: {
        lda hasVdc
        bne !+
        rts
!:      jsr vdcClear
        vtext(0, 0, vtHead, 80, VA_REV+3)
        // track name: the HUD message of this track
        ldx trackNo
        lda trkMsg,x
        tax
        lda msgLo,x
        sta vp
        lda msgHi,x
        sta vp+1
        lda #2
        sta vr
        lda #PANEL
        sta vc
        lda #22
        sta vl
        lda #7
        sta va
        jsr vdcText
        vtext(4, PANEL, vtPos, 22, 14)
        vtext(10, PANEL, vtTime, 22, 15)
        vtext(11, PANEL, vtScore, 22, 15)
        vtext(12, PANEL, vtSpeed, 22, 15)
        vtext(16, PANEL, vtKey1, 22, 13)
        vtext(17, PANEL, vtKey2, 22, 12)
        vtext(18, PANEL, vtKey3, 22, 15)
        // the map: 256 points of this track
        ldx trackNo
        lda mapPLo,x
        sta vm
        lda mapPHi,x
        sta vm+1
        lda vm
        clc
        adc #0
        sta vm2
        lda vm+1
        adc #1
        sta vm2+1               // hi bytes follow the 256 lo bytes
        ldy #0
mp:     sty vi
        lda (vm),y
        sta vAdr
        tya                     // the high byte: a nibble, two per byte
        lsr
        tay
        lda (vm2),y
        bcc !+
        lsr
        lsr
        lsr
        lsr
!:      and #$0f
        sta vAdr+1
        lda vi
        lsr                     // odd points: between two steps
        bcs half
        tya
        jsr cellOf
        jmp put
half:   lda #$20
        ldx #VA_REV+1
put:    jsr vdcCell
        ldy vi
        iny
        bne mp
        lda #$ff
        ldx #3
!:      sta vLast,x
        dex
        bpl !-
        rts
}

// A = track step: char in A, attribute in X (gate, crest, start, road)
cellOf: {
        tax
        beq start
        and #31
        beq gate
        cmp #CRESTS
        beq crest
        lda #$20
        ldx #VA_REV+1
        rts
start:  lda #$20
        ldx #VA_REV+15
        rts
gate:   lda #$20
        ldx #VA_REV+13
        rts
crest:  lda #$1e                // arrow up
        ldx #VA_REV+12
        rts
}

// --- every frame in a race: the karts on the map, the panel by turns
vdcUpdate: {
        lda hasVdc
        bne !+
        rts
!:      // track steps: player (z + CAMOFS) and the opponents
        lda zLo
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
        sta vStep
        ldx #2
!:      lda oZl,x
        asl
        lda oZh,x
        rol
        sta vt
        lda oZl,x
        asl
        asl
        lda vt
        rol
        and #127
        sta vStep+1,x
        dex
        bpl !-
        // a kart that moved: its old place gets the track back
        ldx #3
mv:     lda vStep,x
        cmp vLast,x
        beq same
        lda vLast,x
        cmp #$ff
        beq new
        stx vk
        lda vLast,x
        jsr pointAdr
        lda vt
        jsr cellOf
        jsr vdcCell
        ldx vk
new:    lda #1
        sta vMoved
same:   dex
        bpl mv
        lda vMoved
        beq panel
        lda #0
        sta vMoved
        // all karts at their new places, the player last (on top)
        ldx #3
dr:     stx vk
        lda vStep,x
        sta vLast,x
        jsr pointAdr
        ldx vk
        lda kartChr,x
        pha
        lda kartAtt,x
        tax
        pla
        jsr vdcCell
        ldx vk
        dex
        bpl dr
panel:  lda frameCnt
        and #15
        beq standings
        cmp #8
        beq numbers
        rts

numbers:
        // time, score, speed
        lda #10
        sta vr
        lda #PANEL+8
        sta vc
        jsr vdcRC
        lda overT
        beq !+
        lda #$15
        jsr vdcPut
        lda #$10
        jsr vdcPut
        jmp sc
!:      lda timeS
        jsr putBcd
sc:     lda #11
        sta vr
        jsr vdcRC
        lda score+1
        jsr putBcd
        lda score
        jsr putBcd
        lda #$30
        jsr vdcPut
        lda #12
        sta vr
        jsr vdcRC
        lda spdHi
        jsr putDec3
        rts

standings:
        // progress = lap<<13 + z; rank = racers ahead
        lda lap
        asl
        asl
        asl
        asl
        asl
        ora zHi
        sta pHi
        lda zLo
        clc
        adc #CAMOFS
        sta pLo
        bcc !+
        inc pHi
!:      ldx #2
!:      lda oLap,x
        asl
        asl
        asl
        asl
        asl
        ora oZh,x
        sta pHi+1,x
        lda oZl,x
        sta pLo+1,x
        dex
        bpl !-
        ldx #3
rk:     lda #0
        sta vt
        ldy #3
cmpo:   sty vt2
        cpx vt2
        beq nxt
        lda pHi,y
        cmp pHi,x
        bcc nxt
        bne ahead
        lda pLo,y
        cmp pLo,x
        bcc nxt
        bne ahead
        cpx vt2                 // equal: the lower index is ahead
        bcc nxt
ahead:  inc vt
nxt:    dey
        bpl cmpo
        lda vt
        sta vRank,x
        dex
        bpl rk
        // one line per kart: "1  NOVA      LAP 2"
        ldx #3
ln:     stx vk
        lda vRank,x
        clc
        adc #5
        sta vr
        lda #PANEL
        sta vc
        jsr vdcRC
        ldx vk
        lda vRank,x
        clc
        adc #$31
        jsr vdcPut
        lda #$20
        jsr vdcPut
        jsr vdcPut
        ldx vk
        lda nameOfs,x
        tax
        ldy #6
!:      lda kartName,x
        sty vt
        stx vt2
        jsr vdcPut
        ldx vt2
        ldy vt
        inx
        dey
        bne !-
        lda #$20
        jsr vdcPut
        jsr vdcPut
        ldx vk                  // lap (1-3)
        lda #0
        cpx #0
        bne !+
        lda lap
        jmp gl
!:      lda oLap-1,x
gl:     cmp #3
        bcc !+
        lda #2
!:      clc
        adc #$31
        jsr vdcPut
        lda #$2f
        jsr vdcPut
        lda #$33
        jsr vdcPut
        // colour of the line: the kart's
        lda vAdr+1
        clc
        adc #8
        ldy vAdr
        jsr vdcAddr
        ldx vk
        lda kartAtt,x
        and #15
        ldy #14
        jsr vdcFill
        ldx vk
        dex
        bmi !+
        jmp ln
!:
        rts
}

// A = track step: vAdr = the screen address of its point, vt = the step
pointAdr: {
        sta vt
        asl
        tay
        lda (vm),y
        sta vAdr
        ldy vt                  // even point: the low nibble of byte "step"
        lda (vm2),y
        and #$0f
        sta vAdr+1
        rts
}

// two BCD digits
putBcd: {
        pha
        lsr
        lsr
        lsr
        lsr
        ora #$30
        jsr vdcPut
        pla
        and #15
        ora #$30
        jmp vdcPut
}
// speed: spdHi * 32 as three digits
putDec3: {
        asl
        asl
        asl
        asl
        asl
        ldx #$2f
!:      inx
        sec
        sbc #100
        bcs !-
        adc #100
        pha
        txa
        jsr vdcPut
        pla
        ldx #$2f
!:      inx
        sec
        sbc #10
        bcs !-
        adc #10
        pha
        txa
        jsr vdcPut
        pla
        ora #$30
        jmp vdcPut
}

.macro pad(t, n) {
    .text t
    .fill n - t.size(), $20
}
// VDC registers 0-36 (PAL, 80 x 25 text, attributes at $0800, font at $2000)
vdcTab:      .byte $7e, $50, $66, $49, $26, $00, $19, $20
             .byte $00, $07, $20, $07, $00, $00, $00, $00
             .byte $00, $00, $00, $00, $08, $00, $78, $08
             .byte $00, $47, $f0, $00, $20, $07, $00, $00
             .byte $00, $00, $7d, $64, $05
rowLo80:     .fill 25, <[i*80]
rowHi80:     .fill 25, >[i*80]
kartChr:     .byte $0e, $1a, $16, $07           // N, Z, V, G
kartAtt:     .byte VA_REV+3, VA_REV+5, VA_REV+11, VA_REV+7
nameOfs:     .byte 0, 6, 12, 18
.encoding "screencode_upper"
kartName:    .text "NOVA  ZEK-9 VARA  GLORB "
c128Line:    pad("  C128: RACE MONITOR ON THE 80 COLUMNS", 40)
vtLogo:      .text "N E B U L A     K A R T   "
             .text "  "
vtSub:       .text "RACE MONITOR FOR THE COMMODORE 128  "
vtWait:      .text "START A RACE ON THE 40 COLUMNS  "
vtHead:      .text " NEBULA KART  RACE MONITOR"
             .fill 40, $20
             .text "COMMODORE 128 "
vtPos: pad("POS RACER       LAP", 22)
vtTime: pad("TIME", 22)
vtScore: pad("SCORE", 22)
vtSpeed: pad("SPEED", 22)
vtKey1: pad("  TIME GATE", 22)
vtKey2: pad("  HILL CREST", 22)
vtKey3: pad("  START AND FINISH", 22)
vLast:       .fill 4, $ff
vStep:       .fill 4, 0
vRank:       .fill 4, 0
pHi:         .fill 4, 0
pLo:         .fill 4, 0
vMoved:      .byte 0
vk:          .byte 0
vi:          .byte 0
vt:          .byte 0
vt2:         .byte 0
vl:          .byte 0
va:          .byte 0
vr:          .byte 0
vc:          .byte 0
vAdr:        .word 0
}
.assert "VDC code fits its block", * <= VSTAGEA+$800, true

// --- block B: the track maps (256 screen addresses per track, lo then hi)
.function mapOf(cl) {
    .var k = 0.0125
    .var sumc = 0
    .for (var s=0; s<128; s++) .eval sumc = sumc + cl.get(s)
    .var c0 = [2*PI - k*sumc] / 128
    .var th = 0
    .var x = 0
    .var y = 0
    .var px = List()
    .var py = List()
    .for (var s=0; s<128; s++) {
        .eval px.add(x)
        .eval py.add(y)
        .eval th = th + k*cl.get(s) + c0
        .eval x = x + cos(th)
        .eval y = y + sin(th)
    }
    // close the loop: take the drift out step by step
    .var minx = 9999
    .var maxx = -9999
    .var miny = 9999
    .var maxy = -9999
    .for (var s=0; s<128; s++) {
        .eval px.set(s, px.get(s) - x*s/128)
        .eval py.set(s, py.get(s) - y*s/128)
        .eval minx = min(minx, px.get(s))
        .eval maxx = max(maxx, px.get(s))
        .eval miny = min(miny, py.get(s))
        .eval maxy = max(maxy, py.get(s))
    }
    // a cell is about 2.4 times as high as it is wide
    .var sy = min(20/[maxy-miny], 53/[[maxx-minx]*2.4])
    .var sx = 2.4*sy
    .var adr = List()
    .for (var p=0; p<256; p++) {
        .var s0 = floor(p/2)
        .var s1 = [s0+1] & 127
        .var f = [p & 1] * 0.5
        .var xx = px.get(s0) + [px.get(s1)-px.get(s0)]*f
        .var yy = py.get(s0) + [py.get(s1)-py.get(s0)]*f
        .var col = MAPC0 + round([xx-minx]*sx)
        .var row = MAPR0 + round([yy-miny]*sy)
        .eval adr.add(row*80 + col)
    }
    .return adr
}
*=VSTAGEB "VDC maps (run at $E800)"
.pseudopc VHIGHB {
// per track: 256 low bytes, then the high bytes (0-7) as nibbles, two per byte
vMaps:
.for (var t=0; t<NTRACKS; t++) {
    .var a = mapOf(curveList(trackSegs.get(t)))
    .fill 256, <a.get(i)
    .fill 128, floor(a.get(2*i)/256) + 16*floor(a.get(2*i+1)/256)
}
mapPLo:      .fill NTRACKS, <[vMaps+384*i]
mapPHi:      .fill NTRACKS, >[vMaps+384*i]
}
.assert "VDC maps fit their block", * <= VSTAGEB+$800, true

