// =====================================================================
//  NEBULA KART - front end and game flow
//  Title screen (VIC bank 0, ROM font), title music, high scores with
//  name entry, the demo, the countdown, the finish, the cup of three
//  tracks and their colour themes.
//  Imported at the end of race.asm; lives after the slope tables.
// =====================================================================

*=* "Front end"               // right after the slope tables

.const TSCR = $0400             // title screen (bank 0)

// ---------------------------------------------------------------------
//  Title
// ---------------------------------------------------------------------
title: {
        sei
        lda #0
        sta $d01a
        sta $d015
        asl $d019
        jsr silence
        lda $dd00               // VIC bank 0: the ROM font at $1000
        ora #3
        sta $dd00
        lda #$0b               // screen off while it is built
        sta $d011
        lda #$08
        sta $d016
        lda #$14
        sta $d018
        lda #0
        sta $d020
        sta $d021
        lda quitReq             // fire in the demo: straight to the choice of race
        cmp #2
        bne !+
        jsr musicInit
        jmp play
!:
        lda gameMode            // a game just ended: a high score?
        beq !+
        lda #0
        sta gameMode
        jsr checkHigh
!:      jsr drawTitle
        jsr vdcTitle
        lda #$1b
        sta $d011
        jsr musicInit
        lda #0
        sta titleLo
        sta titleHi
        lda #1
        sta fireLock
loop:   jsr vsync
        jsr musicPlay
        jsr twinkle
        lda $dc00
        and #$10
        bne up
        lda fireLock
        bne cnt
play:   lda #1
        sta gameMode
        jsr chooseRace
        jmp go
up:     lda #0
        sta fireLock
cnt:    inc titleLo
        bne !+
        inc titleHi
!:      lda titleHi
        cmp #>[50*15]
        bcc loop
        lda titleLo
        cmp #<[50*15]
        bcc loop
        lda #0                  // nobody pressed fire: the demo
        sta gameMode
go:     lda #0
        sta quitReq
        jsr silence
        jsr initGame
        lda gameMode            // one track chosen: only that one
        beq !+
        ldx chosen
        beq !+
        dex
        stx trackNo
        stx lastTrack
        jsr vdcTrack
        jsr setupTrack
!:      jmp beginRace
}

// ---------------------------------------------------------------------
//  The choice of race: the cup (all five tracks) or one track
// ---------------------------------------------------------------------
.const CHROW = 8                // the first choice's row (one row apart: 2)
chooseRace: {
        lda #$0b
        sta $d011
        ldx #0
!:      lda #$20
        sta TSCR,x
        sta TSCR+$100,x
        sta TSCR+$200,x
        sta TSCR+$2e8,x
        lda #15
        sta $d800,x
        sta $d900,x
        sta $da00,x
        sta $dae8,x
        inx
        bne !-
        ldx #chHead2-chHead-1
!:      lda chHead,x
        sta TSCR+4*40+[40-[chHead2-chHead]]/2,x
        lda #1
        sta $d800+4*40+[40-[chHead2-chHead]]/2,x
        dex
        bpl !-
        ldx #chFoot2-chFoot-1
!:      lda chFoot,x
        sta TSCR+22*40+[40-[chFoot2-chFoot]]/2,x
        lda #11
        sta $d800+22*40+[40-[chFoot2-chFoot]]/2,x
        dex
        bpl !-
        ldx #0                  // the six choices, 20 characters each
        ldy #0
ch:     lda chRowLo,y
        sta dst
        lda chRowHi,y
        sta dst+1
        sty tmp
        ldy #0
!:      lda chText,x
        sta (dst),y
        inx
        iny
        cpy #20
        bne !-
        ldy tmp
        iny
        cpy #6
        bne ch
        lda #$1b
        sta $d011
        lda #1
        sta fireLock
        lda #0
        sta repT
loop:   jsr vsync
        jsr musicPlay
        // the chosen one in yellow with a marker
        ldy #5
mk:     lda chRowLo,y
        sta dst
        lda chRowHi,y
        clc
        adc #>[$d800-TSCR]
        sta dst+1
        lda #15
        cpy chosen
        bne !+
        lda #7
!:      sty tmp
        ldy #19
!:      sta (dst),y
        dey
        bpl !-
        ldy tmp
        lda chRowLo,y
        sec
        sbc #2
        sta dst
        lda chRowHi,y
        sbc #0
        sta dst+1
        lda #$20
        cpy chosen
        bne !+
        lda #$3e                // >
!:      ldy #0
        sta (dst),y
        ldy tmp
        dey
        bpl mk
        jmp joy
toL:    jmp loop
joy:    // the joystick: up and down choose (repeating), fire takes it
        lda $dc00
        eor #$ff
        and #$1f
        bne !+
        sta fireLock
        sta repT
        jmp loop
!:      tax
        and #$10
        beq move
        lda fireLock
        bne toL
        rts
move:   lda repT
        beq !+
        dec repT
        jmp loop
!:      lda #10
        sta repT
        txa
        and #$01
        beq dn
        dec chosen
        bpl toL
        lda #5
        sta chosen
        jmp loop
dn:     txa
        and #$02
        beq toL
        inc chosen
        lda chosen
        cmp #6
        bcc toL
        lda #0
        sta chosen
        jmp loop
}
chosen:      .byte 0
chRowLo:     .fill 6, <[TSCR+[CHROW+2*i]*40+11]
chRowHi:     .fill 6, >[TSCR+[CHROW+2*i]*40+11]
.encoding "screencode_upper"
chHead:      .text "CHOOSE YOUR RACE"
chHead2:
chFoot:      .text "UP AND DOWN TO CHOOSE, FIRE TO RACE"
chFoot2:
chText:      .text "CUP: ALL FIVE TRACKS"
             .text "DUNE RUN            "
             .text "ICE RIDGE           "
             .text "LAVA RIFT           "
             .text "NEON CANYON         "
             .text "MOSS MOON           "


// the C128 monitor code and maps: from their place in the file to $E000
vdcCopy: {
        ldx #0
!:      .for (var p=0; p<8; p++) {
            lda VSTAGEA+p*256,x
            sta VHIGHA+p*256,x
            lda VSTAGEB+p*256,x
            sta VHIGHB+p*256,x
        }
        inx
        bne !-
        rts
}

vsync: {
!:      lda $d011
        bpl !-
!:      lda $d011
        bmi !-
        rts
}

silence: {
        lda #0
        sta $d404
        sta $d40b
        sta $d412
        rts
}

drawTitle: {
        // the screen, RLE-packed: $FF, count, byte = a run; anything else = itself
        lda #<titleRle
        sta recP
        lda #>titleRle
        sta recP+1
        lda #<TSCR
        sta dst
        lda #>TSCR
        sta dst+1
        ldy #0
dt:     jsr rleByte
        ldx #1
        cmp #$ff
        bne run
        jsr rleByte
        tax
        jsr rleByte
run:    sta (dst),y
        inc dst
        bne !+
        inc dst+1
!:      dex
        bne run
        lda dst+1
        cmp #>[TSCR+1000]
        bne dt
        lda dst
        cmp #<[TSCR+1000]
        bne dt
        // colours: one per row, the stars their own
        lda #<TSCR
        sta dst
        sta ptrC
        lda #>TSCR
        sta dst+1
        lda #$d8
        sta ptrC+1
        ldx #0
rl:     ldy #39
cl:     lda (dst),y
        cmp #$2e
        beq star
        cmp #$2a
        beq star
        lda rowCol,x
        jmp put
star:   stx tmp
        tya
        clc
        adc tmp
        and #7
        tax
        lda starCols,x
        ldx tmp
put:    sta (ptrC),y
        dey
        bpl cl
        lda dst
        clc
        adc #40
        sta dst
        sta ptrC
        bcc !+
        inc dst+1
        inc ptrC+1
!:      inx
        cpx #25
        bne rl
        jmp drawHigh
}
rleByte: {
        lda (recP),y
        inc recP
        bne !+
        inc recP+1
!:      rts
}
rowCol:      .byte 1, 1, 1, 3, 14, 14, 6, 1, 7, 7, 8, 8, 2, 1, 15, 1, 7, 7, 1, 1, 15, 15, 1, 7, 11
starCols:    .byte 11, 12, 15, 1, 12, 11, 15, 12

// high score lines: rows 17-21, "1. NOV  12340"
drawHigh: {
        lda #0
        sta hsTmp
hl:     ldx hsTmp
        lda hsRowLo,x
        sta dst
        lda hsRowHi,x
        sta dst+1
        txa
        clc
        adc #$31
        ldy #0
        sta (dst),y
        iny
        lda #$2e
        sta (dst),y
        lda mul3,x
        tax
        ldy #3
        lda hsName,x
        sta (dst),y
        iny
        lda hsName+1,x
        sta (dst),y
        iny
        lda hsName+2,x
        sta (dst),y
        ldx hsTmp
        lda hsHi,x
        lsr
        lsr
        lsr
        lsr
        ora #$30
        ldy #8
        sta (dst),y
        lda hsHi,x
        and #15
        ora #$30
        iny
        sta (dst),y
        lda hsLo,x
        lsr
        lsr
        lsr
        lsr
        ora #$30
        iny
        sta (dst),y
        lda hsLo,x
        and #15
        ora #$30
        iny
        sta (dst),y
        lda #$30
        iny
        sta (dst),y
        inc hsTmp
        lda hsTmp
        cmp #5
        bne hl
        rts
}
hsTmp:  .byte 0

// "PRESS FIRE" changes colour
twinkle: {
        lda titleLo
        lsr
        lsr
        and #7
        tax
        lda flashTab,x
        ldx #39
!:      sta $d800+23*40,x
        dex
        bpl !-
        rts
}
flashTab:    .byte 1, 7, 7, 8, 2, 8, 7, 7

// ---------------------------------------------------------------------
//  High scores
// ---------------------------------------------------------------------
initHigh: {
        ldx #14
!:      lda hsName0,x
        sta hsName,x
        dex
        bpl !-
        ldx #4
!:      lda hsHi0,x
        sta hsHi,x
        lda hsLo0,x
        sta hsLo,x
        dex
        bpl !-
        lda #0
        sta hsTmp
        rts
}

// the score just played: into the table, with the player's name
checkHigh: {
        ldx #0
cl:     lda score+1
        cmp hsHi,x
        bcc next
        bne found
        lda score
        cmp hsLo,x
        beq next
        bcs found
next:   inx
        cpx #5
        bne cl
        rts
found:  stx hsPos
        ldy #4                  // move the lower places down
sh:     cpy hsPos
        beq ins
        lda hsHi-1,y
        sta hsHi,y
        lda hsLo-1,y
        sta hsLo,y
        ldx mul3,y
        lda hsName-3,x
        sta hsName,x
        lda hsName-2,x
        sta hsName+1,x
        lda hsName-1,x
        sta hsName+2,x
        dey
        jmp sh
ins:    lda score+1
        sta hsHi,y
        lda score
        sta hsLo,y
        ldx mul3,y
        lda #1                  // "AAA"
        sta hsName,x
        sta hsName+1,x
        sta hsName+2,x
        jmp nameEntry
}

// three letters with the joystick: up/down change, fire or right goes on
nameEntry: {
        ldx #0
        lda #$20
!:      sta TSCR,x
        sta TSCR+$100,x
        sta TSCR+$200,x
        sta TSCR+$2e8,x
        inx
        bne !-
        ldx #39
!:      lda neText1,x
        sta TSCR+7*40,x
        lda neText2,x
        sta TSCR+10*40,x
        lda #7
        sta $d800+7*40,x
        lda #1
        sta $d800+10*40,x
        sta $d800+13*40,x
        dex
        bpl !-
        lda #$1b
        sta $d011
        jsr musicInit
        lda #0
        sta letter
        lda #1
        sta fireLock
        lda #0
        sta repT
el:     jsr vsync
        jsr musicPlay
        // show the name, the current letter flashing
        ldx hsPos
        lda mul3,x
        tax
        ldy #0
!:      lda hsName,x
        sta TSCR+13*40+18,y
        lda #1
        cpy letter
        bne !+
        lda titleLo
        and #8
        beq !+
        lda #7
!:      sta $d800+13*40+18,y
        inx
        iny
        cpy #3
        bne !--
        inc titleLo
        lda repT
        beq !+
        dec repT
        jmp el
!:      lda $dc00
        eor #$ff
        and #$1f
        bne !+
        sta fireLock            // all let go
        jmp el
!:      tay
        ldx hsPos
        lda mul3,x
        clc
        adc letter
        tax
        tya
        and #$01                // up: next letter
        beq !+
        inc hsName,x
        lda hsName,x
        cmp #27
        bcc rep
        lda #1
        sta hsName,x
        jmp rep
!:      tya
        and #$02                // down: letter before
        beq !+
        dec hsName,x
        bne rep
        lda #26
        sta hsName,x
        jmp rep
!:      tya
        and #$18                // fire or right: the next letter
        beq rep
        lda fireLock
        bne el2
        lda #1
        sta fireLock
        inc letter
        lda letter
        cmp #3
        bne el2
        rts
rep:    lda #8
        sta repT
el2:    jmp el
}
letter:      .byte 0
repT:        .byte 0
.encoding "screencode_upper"
neText1:     .text "            NEW HIGH SCORE!             "
neText2:     .text "            ENTER YOUR NAME             "

hsName:      .fill 15, 0
hsHi:        .fill 5, 0
hsLo:        .fill 5, 0
hsName0:     .text "NOVZEKVARGLOSUN"
hsHi0:       .byte $08, $06, $04, $02, $01
hsLo0:       .byte $00, $00, $00, $50, $00
mul3:        .byte 0, 3, 6, 9, 12
hsRowLo:     .fill 5, <[TSCR+[17+i]*40+13]
hsRowHi:     .fill 5, >[TSCR+[17+i]*40+13]

// ---------------------------------------------------------------------
//  Game flow (called first in every tick; C set = no race tick)
// ---------------------------------------------------------------------
initGame: {
        lda #NTRACKS-1
        sta lastTrack
        lda #0
        sta score
        sta score+1
        sta trackNo
        .for (var k=0; k<4; k++) {
            sta kState+32*k+SW_SCORE
            sta kState+32*k+SW_SCORE+1
        }
        jmp setupTrack
}

// the track's curves, objects and colours
setupTrack: {
        ldx trackNo
        lda trkLo,x             // the objects per step
        sta recP
        lda trkHi,x
        sta recP+1
        ldy #127
!:      lda (recP),y
        ldx netMode             // alone: nothing on or beside the track for now
        bne !+
        lda #0
!:      sta objT,y
        dey
        bpl !--
        ldx trackNo
        lda segLo,x             // the curve per step, from (steps, curve) segments
        sta recP
        lda segHi,x
        sta recP+1
        ldx #0
        ldy #0
sg:     lda (recP),y
        beq sd
        sta tmp
        iny
        lda (recP),y
        iny
!:      sta trackCurve,x
        inx
        dec tmp
        bne !-
        jmp sg
sd:     jsr mapTrack            // the points of the map in the panel
        // the road's curve: the sum of 4 steps (j-2..j+1) / 2, so bends fade in
        ldx #0
sm:     txa
        clc
        adc #$7e
        and #$7f
        tay
        lda trackCurve,y
        sta tmp
        iny
        tya
        and #$7f
        tay
        lda trackCurve,y
        clc
        adc tmp
        clc
        adc trackCurve,x
        sta tmp
        txa
        clc
        adc #1
        and #$7f
        tay
        lda trackCurve,y
        clc
        adc tmp
        cmp #$80
        ror
        sta roadCurve,x
        inx
        bpl sm
        ldx trackNo
        lda thmLo,x
        sta recP
        lda thmHi,x
        sta recP+1
        ldy #23
!:      lda (recP),y
        sta fix21,y
        dey
        bpl !-
        ldy #31
        ldx #7
!:      lda (recP),y
        sta stCol,x
        dey
        dex
        bpl !-
        // the edge lines are %10 = $d023: one colour per track on the road
        ldx trackNo
        lda lineCol,x
        sta stCol+2
        sta stCol+5
        sta fix23+6
        sta fix23+7
        // the first two road lines (where the edge lines meet) in the colour
        // of the ground: the road starts at the horizon as a point
        lda fix21+5
        sta fix22+5
        sta fix23+5
        rts
}

// the dune row colours of this track
setDunes: {
        ldx #119
        lda duneCol
!:      sta $d800+1*40,x
        dex
        bpl !-
        rts
}

// end of initRace: countdown and the track's name
raceStart: {
        jsr oppDist             // the opponents on the grid
        jsr vdcTrack            // C128: the map of this track on the 80 columns
        lda #0
        sta raceState
        sta finT
        sta demoLo
        sta demoHi
        lda #$80
        sta isLocal
        lda gameMode
        bne !+
        lda #60
        sta cntT
        ldx #M_DEMO
        lda #0
        jmp showMsg
!:      lda #200
        sta cntT
        ldx trackNo
        lda trkMsg,x
        tax
        lda #0
        jmp showMsg
}

flow: {
        lda msgT                // a message that goes away
        beq !+
        dec msgT
        bne !+
        jsr restoreNames
!:      lda gameMode
        bne game
        // the demo: fire starts a game; it ends by itself after a while
        lda $dc00
        and #$10
        bne !+
        lda #2
        sta quitReq
        sec
        rts
!:      inc demoLo
        bne !+
        inc demoHi
!:      lda demoHi
#if TEST4
        cmp #$ff                // test: the demo races to the finish
#else
        cmp #>[50*45]
#endif
        bcc game
        lda #1
        sta quitReq
game:   lda raceState
        beq count
        cmp #2
        beq finish
        cmp #4
        beq ending
        clc                     // racing or time up: the normal tick
        rts

count:  dec cntT
        bne cn
        lda #1
        sta raceState
        lda gameMode
        beq skip
        ldx #M_GO
        lda #50
        jsr showMsg
        lda #SFX_GO
        jsr sfxStart
        jmp skip
cn:     lda gameMode
        beq skip
        lda cntT
        ldx #M_3
        cmp #150
        beq beep
        inx
        cmp #100
        beq beep
        inx
        cmp #50
        bne skip
beep:   lda #0
        jsr showMsg
        lda #SFX_BEEP
        jsr sfxStart
skip:   sec
        rts

        // everyone is done (tick: the karts count their time into points)
finish: dec finT
        bne fdrive
        jmp nextTrack
fdrive: clc                     // the karts drive on by themselves
        rts

ending: dec finT
        bne fdrive
        lda #1
        sta quitReq
        sec
        rts
}

// a lap done: LAP 2, FINAL LAP, the finish
lapDone: {
        lda rs
        cmp #1
        bne done
        lda lap                 // (lap 1 starts at the first time over the line)
        cmp #2
        bne !+
        ldx #M_LAP2
        lda #100
        jmp showMsg
!:      cmp #3
        bne !+
        ldx #M_FINAL
        lda #100
        jmp showMsg
!:      cmp #4
        bne done
        lda #2
        sta rs
        ldx kIdx
        jsr markFin
        jsr calcPos
        sta posFin
        tax
        lda posBonLo,x
        ldy posBonHi,x
        jsr addScore2
        lda posFin
        clc
        adc #M_FIN1
        tax
        lda #0
        jsr showMsg
        lda #SFX_BOOST
        jmp sfxStart
done:   rts
}
posBonLo:    .byte $00, $00, $50, $00       // 2000, 1000, 500, 0 points
posBonHi:    .byte $02, $01, $00, $00

nextTrack: {
        lda gameMode            // the demo ends after one race
        bne !+
        lda #1
        sta quitReq
        sec
        rts
!:      lda trackNo
        cmp lastTrack
        bcs cup
        inc trackNo
        jmp nt
cup:
        lda #4                  // all three: the cup is won, 5000 points
        sta raceState
        lda #200
        sta finT
#if NET
        lda netMode             // a network game: the standings instead (no bonus,
        beq !+                  // the scores of all karts stay comparable)
        jmp netCupEnd
!:
#endif
        lda #$00
        ldy #$05
        jsr addScore2
        ldx #M_CUP
        lda #0
        jsr showMsg
        lda #SFX_BOOST
        jsr sfxStart
        sec
        rts
nt:     jsr setupTrack
        jsr setDunes
        jsr initRace
        sec
        rts
}

// score += Y:A (BCD, tens of points)
addScore2: {
        php
        sei
        sed
        clc
        adc score
        sta score
        tya
        adc score+1
        sta score+1
        cld
        plp
        rts
}

// A = racers ahead of the player (0-3)
calcPos: {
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
!:      ldy #0
        ldx #2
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
ahead:  iny
behind: dex
        bpl pl
        tya
        rts
}

// message X in the panel's message line for A ticks (0 = until the next)
showMsg: {
        bit isLocal             // another C64's kart: not on this screen
        bmi !+
        rts
!:      sta msgT
        lda msgLo,x
        sta recP
        lda msgHi,x
        sta recP+1
        ldy #21
!:      lda (recP),y
        sta PSCR+PROW*40+MSGCOL,y
        lda #7
        sta $d800+PROW*40+MSGCOL,y
        dey
        bpl !-
        rts
}
restoreNames: {
        ldy #21
!:      lda hudText+40,y
        sta PSCR+PROW*40+MSGCOL,y
        lda hudColor+40,y
        sta $d800+PROW*40+MSGCOL,y
        dey
        bpl !-
        rts
}

.macro msg(s) {
    .var l = floor([22 - s.size()] / 2)
    .fill l, $20
    .text s
    .fill 22 - l - s.size(), $20
}
msgs:
    msg("TRACK 1  DUNE RUN")
    msg("TRACK 2  ICE RIDGE")
    msg("TRACK 3  LAVA RIFT")
    msg("3")
    msg("2")
    msg("1")
    msg("GO!")
    msg("LAP 2")
    msg("FINAL LAP")
    msg("FINISH! 1ST PLACE")
    msg("FINISH! 2ND PLACE")
    msg("FINISH! 3RD PLACE")
    msg("FINISH! 4TH PLACE")
    msg("TIME UP")
    msg("GAME OVER")
    msg("CUP COMPLETE!")
    msg("DEMO  PRESS FIRE")
    msg("TRACK 4  NEON CANYON")
    msg("TRACK 5  MOSS MOON")
.assert "message count", *-msgs, 22*19
msgLo:       .fill 19, <[msgs+22*i]
msgHi:       .fill 19, >[msgs+22*i]
trkMsg:      .byte 0, 1, 2, 17, 18     // the message with each track's name

// ---------------------------------------------------------------------
//  Colour themes: fix21, fix22, fix23 (8 each), stripes A/B (ground,
//  road, rumble: flat ground and road, only the rumble alternates), far land behind a crest, dune colour RAM
// ---------------------------------------------------------------------
// per track: the colour of the white edge lines (red on the snow)
lineCol:     .byte 1, 2, 1, 1, 1
stCol:       .byte 8, 12, 2, 8, 12, 1
farCol:      .byte 9
duneCol:     .byte 15
themes:
// dune run: blue to purple sky, grey mountains, orange mesas, yellow dunes
    .byte 6, 4, 10, 11, 9, 8, 8, 8
    .byte 11, 11, 11, 11, 11, 12, 12, 12
    .byte 9, 9, 9, 8, 8, 10, 10, 10
    .byte 8, 12, 2, 8, 12, 1, 9, 15
// ice ridge: deep blue to cyan, white peaks, ice blue mesas, snow
    .byte 6, 14, 3, 1, 14, 1, 1, 1
    .byte 1, 1, 1, 1, 1, 12, 12, 12
    .byte 9, 9, 9, 14, 14, 14, 14, 14
    .byte 1, 12, 6, 1, 12, 14, 15, 9
// lava rift: smoke brown to red glow, dark peaks, black rocks, lava
    .byte 9, 2, 8, 11, 0, 9, 9, 9
    .byte 11, 11, 11, 11, 11, 12, 12, 12
    .byte 9, 9, 9, 0, 0, 7, 7, 7
    .byte 9, 12, 2, 9, 12, 7, 2, 10
// neon canyon: black night to a purple glow, grey peaks, pink mesas, a black floor
    .byte 0, 6, 4, 11, 0, 0, 0, 0
    .byte 11, 11, 11, 11, 11, 12, 12, 12
    .byte 4, 4, 4, 10, 10, 3, 3, 3
    .byte 0, 12, 4, 0, 12, 3, 0, 14
// moss moon: pale sky, green peaks, green hills and moss
    .byte 14, 3, 7, 11, 5, 5, 5, 5
    .byte 11, 11, 11, 11, 11, 12, 12, 12
    .byte 15, 15, 15, 5, 5, 13, 13, 13
    .byte 5, 12, 2, 5, 12, 1, 13, 7
thmLo:       .fill NTRACKS, <[themes+32*i]
thmHi:       .fill NTRACKS, >[themes+32*i]

// ---------------------------------------------------------------------
//  The five kart circuits: (length in 64-unit steps, curve); the last segment
//  fills the lap to 128 steps
// ---------------------------------------------------------------------
.var trackSegs = List().add(
    // dune run: easy and flowing
    List().add(6,0, 6,10, 4,0, 6,-8, 4,0, 8,14, 6,0, 5,-12, 5,12, 6,0, 8,10, 4,0, 6,-14, 5,0, 8,16, 0,0),
    // ice ridge: two hairpins
    List().add(8,0, 8,16, 3,0, 5,-10, 5,10, 6,0, 8,16, 4,0, 6,-12, 4,0, 7,12, 5,0, 6,-8, 6,14, 0,0),
    // lava rift: technical
    List().add(5,0, 4,14, 3,-14, 4,0, 7,16, 4,0, 5,-12, 5,12, 3,0, 6,16, 4,-10, 4,0, 8,14, 4,0, 5,-16, 4,0, 8,12, 0,0),
    // neon canyon: tight S-bends
    List().add(6,0, 5,12, 5,-12, 5,12, 4,0, 8,16, 4,0, 5,-14, 5,14, 4,0, 7,16, 4,0, 6,-12, 6,12, 0,0),
    // moss moon: fast sweepers and one hairpin
    List().add(10,0, 12,8, 6,0, 8,-6, 6,0, 9,16, 6,0, 10,10, 5,0, 8,-8, 6,0, 10,12, 0,0))
.function curveList(segs) {
    .var cl = List()
    .var used = 0
    .for (var k=0; k<segs.size()-2; k+=2) .eval used = used + segs.get(k)
    .for (var k=0; k<segs.size(); k+=2) {
        .var n = segs.get(k)
        .if (k == segs.size()-2) .eval n = 128 - used
        .for (var j=0; j<n; j++) .eval cl.add(segs.get(k+1))
    }
    .return cl
}
// per track: the objects per step (128 bytes), then the curve as (steps, curve) segments
.function segBytes(segs) {
    .var out = List()
    .var used = 0
    .for (var k=0; k<segs.size()-2; k+=2) .eval used = used + segs.get(k)
    .for (var k=0; k<segs.size(); k+=2) {
        .var n = k == segs.size()-2 ? 128 - used : segs.get(k)
        .if (n > 0) .eval out.add(n, segs.get(k+1) & $ff)
    }
    .return out.add(0)
}
.var trkAdr = List()
.var segAdr = List()
trackData:
.for (var t=0; t<NTRACKS; t++) {
    .var cl = curveList(trackSegs.get(t))
    .if (cl.size() != 128) .error "track " + t + " is " + cl.size() + " steps"
    .eval trkAdr.add(*)
    .fill 128, objAt(i, cl)
    .eval segAdr.add(*)
    .var sb = segBytes(trackSegs.get(t))
    .fill sb.size(), sb.get(i)
}
trkLo:       .fill NTRACKS, <trkAdr.get(i)
trkHi:       .fill NTRACKS, >trkAdr.get(i)
segLo:       .fill NTRACKS, <segAdr.get(i)
segHi:       .fill NTRACKS, >segAdr.get(i)

// ---------------------------------------------------------------------
//  Title music: lead (pulse), arpeggio (triangle), bass (saw); 64 steps
// ---------------------------------------------------------------------
musicInit: {
        ldx #$18
        lda #0
!:      sta $d400,x
        dex
        bpl !-
        lda #$0f
        sta $d418
        lda #$00
        sta $d402
        lda #$06
        sta $d403               // lead pulse width
        lda #$08
        sta $d405
        lda #$a6
        sta $d406
        lda #$04
        sta $d40c
        lda #$00
        sta $d40d
        lda #$07
        sta $d413
        lda #$00
        sta $d414
        lda #0
        sta mPos
        sta mFrm
        sta mGate
        rts
}

musicPlay: {
        lda mGate               // gate on for the notes set last frame
        beq !+
        lsr
        bcc n1
        ldx #$41
        stx $d404
n1:     lsr
        bcc n2
        ldx #$11
        stx $d40b
n2:     lsr
        bcc n3
        ldx #$21
        stx $d412
n3:     lda #0
        sta mGate
!:      dec mFrm
        bpl done
        lda #6
        sta mFrm
        ldx mPos
        ldy tLead,x
        beq !+
        lda noteLo,y
        sta $d400
        lda noteHi,y
        sta $d401
        lda #$40
        sta $d404
        lda #1
        ora mGate
        sta mGate
!:      ldy tArp,x
        beq !+
        lda noteLo,y
        sta $d407
        lda noteHi,y
        sta $d408
        lda #$10
        sta $d40b
        lda #2
        ora mGate
        sta mGate
!:      ldy tBass,x
        beq !+
        lda noteLo,y
        sta $d40e
        lda noteHi,y
        sta $d40f
        lda #$20
        sta $d412
        lda #4
        ora mGate
        sta mGate
!:      inx
        cpx #64
        bne !+
        ldx #0
!:      stx mPos
done:   rts
}

// PAL frequency registers for MIDI notes 0-95
.function noteReg(n) { .return round(440 * pow(2, [n-69]/12) * 16777216 / 985248) }
noteLo:      .fill 96, <noteReg(i)
noteHi:      .fill 96, >noteReg(i)

.var mLead = List().add(
    69,0,72,0,76,0,74,72,  69,0,0,0,65,0,69,0,
    72,0,76,0,79,0,76,0,   74,0,0,0,71,0,67,0,
    69,0,72,0,76,0,81,0,   79,0,77,0,76,0,72,0,
    74,0,76,0,74,0,71,0,   68,0,71,0,76,0,0,0)
.var mRoot = List().add(45, 41, 48, 43, 45, 41, 43, 40)
.var mChord = List().add(
    List().add(57,60,64), List().add(53,57,60), List().add(60,64,67), List().add(55,59,62),
    List().add(57,60,64), List().add(53,57,60), List().add(55,59,62), List().add(56,59,64))
.var arpIdx = List().add(0,1,2,1,0,1,2,1)
.var bassPat = List().add(0,-1,-1,0,12,-1,0,-1)
tLead:       .fill 64, mLead.get(i)
tArp:        .fill 64, mChord.get(floor(i/8)).get(arpIdx.get(i&7))
tBass:       .fill 64, bassPat.get(i&7) < 0 ? 0 : mRoot.get(floor(i/8)) + bassPat.get(i&7)

// ---------------------------------------------------------------------
//  Title screen, built at assembly time: logo, stars, texts
// ---------------------------------------------------------------------
.var tScr = List()
.var tCol = List()
.for (var i=0; i<1000; i++) {
    .eval tScr.add($20)
    .eval tCol.add(1)
}
.var LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
.var DIGITS = "0123456789"
.var PUNCT = ".!:-/'()*,?"
.var PUNCTC = List().add($2e, $21, $3a, $2d, $2f, $27, $28, $29, $2a, $2c, $3f)
.function scOf(ch) {
    .for (var k=0; k<LETTERS.size(); k++) .if (LETTERS.charAt(k) == ch) .return k+1
    .for (var k=0; k<DIGITS.size(); k++) .if (DIGITS.charAt(k) == ch) .return $30+k
    .for (var k=0; k<PUNCT.size(); k++) .if (PUNCT.charAt(k) == ch) .return PUNCTC.get(k)
    .return $20
}
.macro putText(row, col, str, colour) {
    .for (var i=0; i<str.size(); i++) {
        .eval tScr.set(row*40+col+i, scOf(str.charAt(i)))
        .eval tCol.set(row*40+col+i, colour)
    }
}
.macro centerText(row, str, colour) {
    putText(row, floor([40-str.size()]/2), str, colour)
}
.function glyph(ch) {
    .if (ch == "N") .return List().add("#..#","##.#","#.##","#..#","#..#")
    .if (ch == "E") .return List().add("####","#...","###.","#...","####")
    .if (ch == "B") .return List().add("###.","#..#","###.","#..#","###.")
    .if (ch == "U") .return List().add("#..#","#..#","#..#","#..#",".##.")
    .if (ch == "L") .return List().add("#...","#...","#...","#...","####")
    .if (ch == "A") .return List().add(".##.","#..#","####","#..#","#..#")
    .if (ch == "K") .return List().add("#..#","#.#.","##..","#.#.","#..#")
    .if (ch == "R") .return List().add("###.","#..#","###.","#.#.","#..#")
    .if (ch == "T") .return List().add("####",".##.",".##.",".##.",".##.")
    .error "no glyph for " + ch
}
.var HASH = "#"
.macro putLogo(row, col, word, colours) {
    .for (var li=0; li<word.size(); li++) {
        .var g = glyph(word.charAt(li))
        .for (var r=0; r<5; r++) {
            .for (var c=0; c<4; c++) {
                .if (g.get(r).charAt(c) == HASH.charAt(0)) {
                    .eval tScr.set([row+r]*40 + col + li*5 + c, $a0)
                    .eval tCol.set([row+r]*40 + col + li*5 + c, colours.get(r))
                }
            }
        }
    }
}
// stars first, the rest is drawn over them
.var sd = 4711
.for (var n=0; n<90; n++) {
    .eval sd = mod(sd*75 + 74, 65537)
    .var p = mod(sd, 1000)
    .var row = floor(p/40)
    .var col = mod(p, 40)
    .if (row < 2 || row == 7 || row == 13 || row == 15 || row == 22 || [row < 13 && [col < 4 || col > 35]]) {
        .eval tScr.set(p, mod(sd, 7) == 0 ? $2a : $2e)
        .eval tCol.set(p, List().add(11, 12, 15, 1, 12, 11, 15).get(mod(sd>>3, 7)))
    }
}
.for (var i=0; i<40; i++) {
    .eval tScr.set(1*40+i, $20)
    .eval tScr.set(7*40+i, $20)
    .eval tScr.set(13*40+i, $20)
}
:putLogo(2, 5, "NEBULA", List().add(1, 3, 14, 14, 6))
:putLogo(8, 10, "KART", List().add(7, 7, 8, 8, 2))
:centerText(14, "A RACE ACROSS THE NEBULA", 15)
:centerText(16, "HIGH SCORES", 7)
.for (var r=17; r<22; r++) {
    .for (var c=0; c<40; c++) .eval tCol.set(r*40+c, r == 17 ? 7 : r < 20 ? 1 : 15)
}
:centerText(23, "PRESS FIRE TO RACE", 7)
:centerText(24, "JOYSTICK IN PORT 2", 11)

.var rle = List()
.for (var i=0; i<1000; ) {
    .var j = i
    .while (j < 1000 && tScr.get(j) == tScr.get(i) && j-i < 255) .eval j++
    .if (j-i >= 4 || tScr.get(i) == $ff) {
        .eval rle.add($ff, j-i, tScr.get(i))
        .eval i = j
    } else {
        .eval rle.add(tScr.get(i))
        .eval i++
    }
}
titleRle:    .fill rle.size(), rle.get(i)

.assert "front end fits below the big tables", * <= $c000, true

// the track maps (tools/trackmap.py) and the start light (road.asm)
#import "gen/maps.asm"
// The start light: a black housing with three round lamps stacked, both
// sprites expanded. Sprite 7 (multicolour, below): the housing in its own
// colour (dark grey) with the dark lamps in black ($d025). Sprite 6 (hires, on top):
// the lamps that are lit. Lamp frames: 0-3 red lamps lit from the top, 4
// all three (green); frame 5 is the kart's dot for the map (multicolour).
.function lampDist(x, y, l) { .return sqrt(pow(x+0.5-LAMPX, 2) + pow(y+0.5-[4+7*l], 2)) }
.function lampLit(x, y, n) {
    .for (var l=0; l<n; l++) .if (lampDist(x, y, l) <= 3.4) .return 1
    .return 0
}
.function houseMc(m, y) {               // multicolour pixel m (hires x 2m, 2m+1)
    .if (m < 4 || m > 8) .return 0
    .if ((m == 4 || m == 8) && (y == 0 || y == 20)) .return 0
    .for (var l=0; l<3; l++) {
        .if (lampDist(2*m, y, l) <= 3.2 && lampDist(2*m+1, y, l) <= 3.2) .return 1
    }
    .return 2
}
.function dotMc(m, y) {                 // a round dot, 3 x 5 multicolour pixels
    .if (y >= 5 || m >= 3) .return 0
    .if ((y == 0 || y == 4) && m != 1) .return 0
    .return 2
}
.function lightByte(f, y, b) {
    .var v = 0
    .if (f < 5) {
        .for (var x=0; x<8; x++) .eval v = v*2 + lampLit(b*8+x, y, f==4 ? 3 : f)
    } else {
        .for (var m=0; m<4; m++) .eval v = v*4 + dotMc(b*4+m, y)
    }
    .return v
}
.function houseByte(y, b) {
    .var v = 0
    .for (var m=0; m<4; m++) .eval v = v*4 + houseMc(b*4+m, y)
    .return v
}
lightFrames: .fill 5*63, lightByte(floor(i/63), floor(mod(i,63)/3), mod(i,3))
houseData:   .fill 63, houseByte(floor(i/3), mod(i,3))
