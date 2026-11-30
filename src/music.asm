// =====================================================================
//  NEBULA KART - title music
//  An original tune and a small three-voice player in the style of the
//  mid-80s C64 composers: hard restart, octave-bouncing pulse bass under
//  a sweeping filter, frame-rate chord arpeggios cut by drums, a lead
//  with pulse-width sweep and delayed vibrato, and a pitch dive at the
//  end of a phrase.
//  Split over three free blocks: this part (fetch, effects) after the big
//  tables; musictab.asm (tables, instruments, state) after the starter
//  sprites; musictune.asm (init, play, the tune) in the front end.
// =====================================================================

.const MSPEED = 5               // frames per tick (a sixteenth note)
.const VDELAY = 10              // frames into a note before the vibrato starts
.const DDELAY = 16              // frames into a note before the dive starts

// next event of voice X: durations ($80+), instruments ($60+), notes, rests
fetch: {
        lda vPl,x
        sta mPtr
        lda vPh,x
        sta mPtr+1
        ldy #0
fl:     lda (mPtr),y
        iny
        cmp #$ff
        beq order
        cmp #$80
        bcc !+
        sbc #$7f
        sta vDur,x
        jmp fl
!:      cmp #$60
        bcc note
        sbc #$60
        sta vIns,x
        jmp fl
note:   pha
        tya
        clc
        adc mPtr
        sta vPl,x
        lda mPtr+1
        adc #0
        sta vPh,x
        lda vDur,x
        sta vTk,x
        pla
        bne start
        rts                     // a rest: the hard restart already closed the gate

order:  lda ordLo,x
        sta mPtr
        lda ordHi,x
        sta mPtr+1
ol:     ldy vOrd,x
        lda (mPtr),y
        inc vOrd,x
        cmp #$ff
        bne !+
        iny                     // $ff, n: carry on at entry n
        lda (mPtr),y
        sta vOrd,x
        jmp ol
!:      cmp #$80
        bcc pat
        sbc #$a0                // $80-$bf: transpose -32..+31
        sta vTr,x
        jmp ol
pat:    tay
        lda patLo,y
        sta mPtr
        lda patHi,y
        sta mPtr+1
        ldy #0
        jmp fl

start:  clc
        adc vTr,x
        sta vNote,x
        ldy vIns,x
        lda iFx,y
        sta vFx,x
        lda iPa,y
        sta vDrum,x
        lda #0
        sta vF,x
        sta vAc,x
        sta vDl,x
        sta vDh,x
        lda iPw,y               // pulse width = byte * 16
        pha
        asl
        asl
        asl
        asl
        sta vPwl,x
        pla
        lsr
        lsr
        lsr
        lsr
        sta vPwh,x
        lda iWv,y
        and #$fe
        sta vWav,x
        lda iAD,y
        pha
        lda iSR,y
        ldy mS
        sta $d406,y
        pla
        sta $d405,y
        lda vWav,x
        ora #1
        sta $d404,y
        rts
}

// per frame: drum sweep, or arpeggio + vibrato + dive; then the pulse width
effects: {
        lda vF,x
        cmp #$ff
        beq !+
        inc vF,x
!:      lda vFx,x
        lsr
        bcc tone
        // drum: first frame as set, then the second waveform; the pitch falls
        ldy vIns,x
        lda vF,x
        cmp #2
        bne !+
        lda iVb,y
        and #$fe
        sta vWav,x
        ora #1
        ldy mS
        sta $d404,y
        ldy vIns,x
!:      lda vDrum,x
        sec
        sbc iPs,y
        bcc !+
        sta vDrum,x
!:      ldy mS
        lda #0
        sta $d400,y
        lda vDrum,x
        sta $d401,y
        jmp pwW

tone:   sta mT                  // remaining flags: bit 0 arpeggio, bit 1 dive
        lda vNote,x
        lsr mT
        bcc noArp
        ldy vIns,x
        lda iPa,y               // chord: 0 minor, 3 major
        clc
        adc vAc,x
        tay
        lda chords,y
        clc
        adc vNote,x
        pha
        inc vAc,x
        lda vAc,x
        cmp #3
        bne !+
        lda #0
        sta vAc,x
!:      pla
noArp:  jsr freqOf
        // vibrato: +-2 steps of freq >> n, an 8-frame triangle
        ldy vIns,x
        lda iVb,y
        beq noVib
        sta mT3
        lda vF,x
        cmp #VDELAY
        bcc noVib
        lda mFh
        sta mDh
        lda mFl
        sta mDl
        ldy mT3
!:      lsr mDh
        ror mDl
        dey
        bne !-
        lda vF,x
        and #7
        tay
        lda triTab,y
        beq noVib
        bmi down
        tay
up:     lda mFl
        clc
        adc mDl
        sta mFl
        lda mFh
        adc mDh
        sta mFh
        dey
        bne up
        beq noVib
down:   eor #$ff
        tay
        iny
dn:     lda mFl
        sec
        sbc mDl
        sta mFl
        lda mFh
        sbc mDh
        sta mFh
        dey
        bne dn
noVib:  lsr mT                  // dive: the pitch slides down faster and faster
        bcc noDive
        lda vF,x
        cmp #DDELAY
        bcc noDive
        ldy vIns,x
        lda vDl,x
        clc
        adc iPa,y
        sta vDl,x
        bcc !+
        inc vDh,x
!:      lda mFl
        sec
        sbc vDl,x
        sta mFl
        lda mFh
        sbc vDh,x
        sta mFh
        bcs noDive
        lda #0
        sta mFl
        sta mFh
noDive: ldy mS
        lda mFl
        sta $d400,y
        lda mFh
        sta $d401,y
        // pulse width sweep (signed speed per frame)
        ldy vIns,x
        lda iPs,y
        ldy #0
        ora #0
        bpl !+
        dey
!:      clc
        adc vPwl,x
        sta vPwl,x
        tya
        adc vPwh,x
        and #$0f
        sta vPwh,x
pwW:    ldy mS
        lda vPwl,x
        sta $d402,y
        lda vPwh,x
        sta $d403,y
        rts
}

// A = MIDI note 0-95 -> mFl/mFh (the top octave shifted down)
freqOf: {
        ldy #7
!:      cmp #12
        bcc !+
        sbc #12
        dey
        jmp !-
!:      sty mT3
        tay
        lda topLo,y
        sta mFl
        lda topHi,y
        ldy mT3
        beq done
!:      lsr
        ror mFl
        dey
        bne !-
done:   sta mFh
        rts
}

// player state that is not per voice, and the empty pattern the voices start on
mFt:   .byte 0
mV:    .byte 0
mS:    .byte 0
mT:    .byte 0
mT3:   .byte 0
mFl:   .byte 0
mFh:   .byte 0
mDl:   .byte 0
mDh:   .byte 0
mCut:  .byte 0
mCd:   .byte 0
mStart: .byte 0                 // 1 once the tune has started
mEndPat:     .byte $ff

// the race's engine sound (race.asm, sound): work bytes and the three gears
engT:   .byte 0, 0, 0, 0
// engine gears: from speed, base pitch, k (pitch = base + d + d >> k)
gearSL: .byte <$000, <$190, <$320
gearSH: .byte >$000, >$190, >$320
gearBL: .byte <$0240, <$0380, <$0420
gearBH: .byte >$0240, >$0380, >$0420
gearK:  .byte 0, 1, 2
.assert "music code fits below the kart tables", * <= kTgL, true
