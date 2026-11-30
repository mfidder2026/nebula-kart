// =====================================================================
//  NEBULA KART - title music: init, play and the tune (see music.asm)
// =====================================================================

// ---------------------------------------------------------------------
//  musicInit: silence; the first time also from the top of the tune,
//  later it carries on where the title, demo or menu left it.
//  musicPlay: once a frame.
// ---------------------------------------------------------------------
musicInit: {
        ldx #$18
        lda #0
!:      sta $d400,x
        dex
        bpl !-
        lda mStart
        bne sid
        inc mStart
        ldx #2
!:      lda #0
        sta vOrd,x
        sta vTr,x
        sta vIns,x
        lda #1
        sta vTk,x
        sta vDur,x
        lda #<mEndPat           // first fetch reads the order list
        sta vPl,x
        lda #>mEndPat
        sta vPh,x
        dex
        bpl !-
        lda #MSPEED-1
        sta mFt
        lda #$20
        sta mCut
        lda #1
        sta mCd
sid:    lda #$51                // resonance 5, voice 1 (the bass) through the filter
        sta $d417
        lda #$1f                // low pass, volume 15
        sta $d418
        rts
}

musicPlay: {
        inc mFt
        lda mFt
        cmp #MSPEED
        bcc !+
        lda #0
        sta mFt
!:      ldx #2
vl:     stx mV
        lda sidOff,x
        sta mS
        lda mFt
        bne noTick
        dec vTk,x
        bne eff
        jsr fetch
        jmp eff
noTick: cmp #MSPEED-2           // hard restart two frames before the next note
        bne eff
        lda vTk,x
        cmp #1
        bne eff
        ldy mS
        lda #0
        sta $d405,y
        sta $d406,y
        lda vWav,x
        sta $d404,y
eff:    jsr effects
        ldx mV
        dex
        bpl vl
        // the bass filter opens and closes slowly
        lda mCut
        clc
        adc mCd
        sta mCut
        cmp #$80
        beq flip
        cmp #$20
        bne !+
flip:   lda #0
        sec
        sbc mCd
        sta mCd
!:      lda mCut
        sta $d416
        rts
}

// (the order lists, ordLo/ordHi and the functions that build the tune are in
//  musictab.asm, in a free block outside the front end)
.var PATS = List().add(
    // 0 bass: octaves on every sixteenth
    "i0 d1 A1 A2 A1 A2 A1 A2 A1 A2 A1 A2 A1 A2 A1 A2 A1 A2",
    // 1 bass turnaround
    "i0 d1 A1 A2 A1 A2 A1 A2 A1 A2 G1 G2 G1 G2 E1 E2 G1 G2",
    // 2 drums alone
    "i6 d2 C1 i8 C1 i7 C1 i8 C1 i6 C1 i6 C1 i7 C1 i8 d1 C1 i7 C1",
    // 3 minor arpeggio cut by kick and snare
    "i6 d1 C1 i4 d3 A3 i7 d1 C1 i4 d3 A3 i6 d1 C1 i4 d3 A3 i7 d1 C1 i4 d3 A3",
    // 4 major arpeggio
    "i6 d1 C1 i5 d3 A3 i7 d1 C1 i5 d3 A3 i6 d1 C1 i5 d3 A3 i7 d1 C1 i5 d3 A3",
    // 5 major arpeggio with a drum fill
    "i6 d1 C1 i5 d3 A3 i7 d1 C1 i5 d3 A3 i7 d1 C1 C1 i6 C1 i7 C1 d2 C1 C1",
    // 6 a bar of rest
    "d16 r",
    // 7 lead, theme A (Am F C G | Am F G E)
    "i1 d4 E5 d2 A5 B5 d6 C6 d2 B5  d4 A5 d2 G5 A5 d8 F5  d2 G5 E5 G5 d4 C6 d2 D6 d4 E6  d6 D6 d2 B5 d4 G5 B5  d2 C6 B5 d4 A5 E6 d2 D6 C6  d4 A5 d2 C6 d6 F6 d2 E6 D6  d4 D6 d2 B5 G5 d4 D6 F6  d12 E6 d2 G#5 B5",
    // 8 lead, theme B (Dm Am Dm E | F G Am Am), ending in a dive
    "i1 d6 F5 d2 E5 d4 D5 A5  d8 C6 d4 B5 A5  d6 D6 d2 C6 d4 A5 F5  d8 G#5 d4 B5 E6  d6 F6 d2 E6 d4 C6 A5  d6 B5 d2 C6 d4 D6 G5  d4 A5 d2 E5 A5 d4 C6 E6  i3 d14 A6 i1 d2 r",
    // 9 lead, runs over F G Em Am
    "i2 d1 A5 C6 F6 C6 A5 C6 F6 C6 A5 C6 F6 C6 G6 F6 E6 C6  B5 D6 G6 D6 B5 D6 G6 D6 B5 D6 G6 D6 A6 G6 F6 D6  B5 E6 G6 E6 B5 E6 G6 E6 B5 E6 G6 E6 B6 A6 G6 E6  i1 d8 A6 d2 E6 C6 B5 G#5"
)
.var patAdr = List()
.for (var p=0; p<PATS.size(); p++) {
    .eval patAdr.add(*)
    .var b = patBytes(PATS.get(p))
    .fill b.size(), b.get(i)
}
patLo:       .fill PATS.size(), <patAdr.get(i)
patHi:       .fill PATS.size(), >patAdr.get(i)
