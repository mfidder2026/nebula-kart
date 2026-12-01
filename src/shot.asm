// Test build (-define SHOT): straight into a race on track SHOT_TRACK with a
// scripted joystick, and a stop at the label shot_halt after HALT_AT
// ticks (counted from the countdown), so a tool can take a screenshot through VICE's remote monitor.
//   pattern 0: full throttle, hard right and hard left for 32 ticks each
//   pattern 1: full throttle, the demo's autopilot steers
.const SHOT_TRACK = cmdLineVars.containsKey("SHOT_TRACK") ? cmdLineVars.get("SHOT_TRACK").asNumber() : 0
.const SHOT_PAT = cmdLineVars.containsKey("SHOT_PAT") ? cmdLineVars.get("SHOT_PAT").asNumber() : 0
.const HALT_AT = cmdLineVars.containsKey("HALT_AT") ? cmdLineVars.get("HALT_AT").asNumber() : 1000
*=$3e80 "Shot test"              // below $A000: the halt must not lie under the BASIC ROM
shotStart: {
#if SHOTMENU
        lda $dd00               // the choice screen only (to look at it)
        ora #3
        sta $dd00
        lda #$14
        sta $d018
        lda #0
        sta $d020
        sta $d021
        jsr musicInit
        lda #2
        sta chosen
        jsr chooseRace
#endif
#if PROF
        lda #$ff
        sta $dd04
        sta $dd05
        lda #%00010001          // timer A: load, start, continuous, every cycle
        sta $dd0e
#endif
        lda #[SHOT_PAT == 1 ? 0 : 1]    // pattern 1: the demo (autopilot)
        sta gameMode
        jsr initGame
        lda #SHOT_TRACK
        sta trackNo
#if SHOT_ONE
        lda #SHOT_TRACK+1       // as if this one track was chosen (not the cup)
        sta chosen
        lda #SHOT_TRACK
        sta lastTrack
#endif
        jsr setupTrack
        jmp beginRace
}
// joystick for this tick (active high), counts the race ticks
shotJoy: {
        lda gameMode
        beq idle                // the demo drives itself
        lda shotT               // ticks / 16 picks the steering
        lsr
        lsr
        lsr
        lsr
        and #7
        tax
        lda steer,x
        ora #$10
        rts
idle:   lda #$10
        rts
steer:  .byte 8, 8, 4, 4, 8, 8, 4, 4
}
shotCheck: {
sweep_brk:                      // (a test tool stops here after every render)
        nop
        lda frameCnt            // frames since the last render
        sec
        sbc shotPF
        ldx frameCnt
        stx shotPF
        ldx raceState           // while racing: count the renders that took longer
        cpx #1
        bne !+
        cmp #2
        bcc !+
        inc shotSlow
        cmp shotMax
        bcc !+
        sta shotMax
!:
#if PROF
        lda raceState           // a fixed piece of work (10000 cycles without IRQs), timed
        cmp #1
        bne nocal
        jsr profNow
        sta prL
        stx prH
        ldy #8
cl1:    ldx #0
cl2:    dex                     // 5 cycles x 256 = 1280 (minus 1) per outer loop
        bne cl2
        dey
        bne cl1
        jsr profNow
        sta prNL
        stx prNH
        lda prL
        sec
        sbc prNL
        sta prDL
        lda prH
        sbc prNH
        clc
        lda prDL
        adc calSum
        sta calSum
        lda prH
        sbc prNH
        adc calSum+1
        sta calSum+1
        bcc !+
        inc calSum+2
!:      inc calN
        bne nocal
        inc calN+1
nocal:
#endif
        lda shotT
        cmp #<HALT_AT
        lda shotT+1
        sbc #>HALT_AT
        bcs shot_halt
        rts
}
shot_halt:
        jmp shot_halt
shotT:  .word 0
shotHistAdd: {                  // how many ticks (= frames) each render took, while racing
        ldx raceState
        cpx #1
        bne !+
        tax
        inc shotHist,x
!:      rts
}
shotPF: .byte 0

// PROF: the longest time (raster lines) of each part of the render
#if PROF
// CIA 2 timer A counts down every cycle: the longest time of each part, in cycles
profStart: {
        jsr profNow
        sta prL
        stx prH
        rts
}
profNow: {                      // A/X = timer (stable read)
!:      ldx $dd05
        lda $dd04
        cpx $dd05
        bne !-
        rts
}
profMark: {
        stx prI
        cpx #0
        bne !+
        lda raceState
        cmp #1
        bne !+
        inc profN
        bne !+
        inc profN+1
!:
        jsr profNow
        sta prNL
        stx prNH
        lda prL                 // d = before - now
        sec
        sbc prNL
        sta prDL
        lda prH
        sbc prNH
        sta prDH
        ldx prI
        lda raceState           // only while racing
        cmp #1
        bne !+
        lda prDL                // sum (24 bits) for the average
        clc
        adc profSum,x
        sta profSum,x
        lda prDH
        adc profSum+8,x
        sta profSum+8,x
        bcc !+
        inc profSum+16,x
!:      lda raceState
        cmp #1
        bne !+
        lda prDL
        cmp profMax,x
        lda prDH
        sbc profMax+8,x
        bcc !+
        lda prDL
        sta profMax,x
        lda prDH
        sta profMax+8,x
!:      jsr profNow             // the measuring itself not counted
        sta prL
        stx prH
        rts
}
prL:    .byte 0
prH:    .byte 0
prNL:   .byte 0
prNH:   .byte 0
prDL:   .byte 0
prDH:   .byte 0
prI:    .byte 0
#endif
.assert "the shot test code ends below its data", * <= $3f00, true
*=$3f00 "Shot data"
profMax: .fill 16, 0
shotSlow: .byte 0
shotMax: .byte 0
profN:  .word 0
profRows: .word 0
calSum: .fill 3, 0
calN:   .word 0
shotHist: .fill 5, 0
*=$3f20
profSum: .fill 24, 0
*=$3f80 "Slope range statistics"
dsMin:  .fill 26, $ff
dsMax:  .fill 26, 0
chkCol:  .byte 0                // IRQCHK: colour writes on a wrong line, the last such line
chkColL: .byte 0
chkSw:   .byte 0                // charset switches not at the end of their line
chkSwL:  .byte 0
chkLn:   .byte 0
