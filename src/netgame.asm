// =====================================================================
//  The network build (-define NET): four players in lockstep through
//  Commodore64_Gameserver. Its framework/c64/net/net.s is assembled by
//  the build for $E000 (net.bin, netsyms.asm in a -libdir folder), stored
//  here at $5000 (where the C128 monitor code is in the normal build) and
//  copied up at start. The lobby leaves a handoff block at $03C0.
// =====================================================================
#importonce
#import "netsyms.asm"           // net_hb, net_start, net_step, net_end, net_in0, net_keys

.const NETRUN     = $e000
.const HB_SLOT    = 3
.const HB_PLAYERS = 11          // bits 0-3: players, 4-7: the table's option
.const HB_NAMES = $03d8         // 4 x 8 characters (ASCII, 0 = end) after the handoff block
.const END_GAMEOVER = 1
.const END_QUIT   = 5

// the C128 monitor is not in the network build
vdcUpdate:
vdcTrack:
vdcTitle:
        rts

// the network code up to $E000. Its first 24 bytes are net_hb: the packed
// file's unpacker already put the lobby's handoff block there; an unpacked
// file finds it at $03C0
netCopy: {
        ldx #24
!:      lda $5000,x
        sta NETRUN,x
        inx
        bne !-
!:      .for (var p=1; p<8; p++) {
            lda $5000+p*256,x
            sta NETRUN+p*256,x
        }
        inx
        bne !-
        lda $03c0               // "BL": a block from the lobby (not packed)
        cmp #$42
        bne done
        lda $03c1
        cmp #$4c
        bne done
        ldx #23
!:      lda $03c0,x
        sta net_hb,x
        dex
        bpl !-
        lda #0                  // the block is used
        sta $03c0
done:   ldx #31                 // the seats' names (the lobby's HANDOFF_NAMES)
!:      lda HB_NAMES,x
        sta hbNames,x
        dex
        bpl !-
        rts
}
hbNames:     .fill 32, 0

// a session: the seats from the handoff, then straight into the race
netBoot: {
#if DETTEST
        lda #4                  // the determinism test: four players, no network
        sta net_hb+HB_PLAYERS
        lda #0
        sta net_hb+HB_SLOT
        jmp !+
#endif
        jsr net_start
        bcc !+
        rts                     // no session: the normal game (title, demo)
!:      lda #1
        sta netMode
        sta gameMode
        lda net_hb+HB_SLOT
        and #3
        sta local
        sta zpOwner
        lda net_hb+HB_PLAYERS   // players 1-4 (0: an old lobby, 2)
        and #15
        bne !+
        lda #2
!:      cmp #5
        bcc !+
        lda #4
!:      sta nHum
        ldx #3                  // slots 0..players-1 are people, the rest the computer's
!:      lda #0
        cpx nHum
        bcs hn
        lda #1
hn:     sta kHum,x
        dex
        bpl !-
        jsr netNames
        lda #0
        sta quitReq
        jsr initGame
        // the table's option: 0 = the cup, 1-3 = one track
        lda net_hb+HB_PLAYERS
        lsr
        lsr
        lsr
        lsr
        beq go
        cmp #NTRACKS+1
        bcs go
        sec
        sbc #1
        sta trackNo
        sta lastTrack
        jsr setupTrack
go:     jmp beginRace
}

// The HUD's second row shows the karts' names in their colours. A network
// game takes the seats' names from the lobby (the computer's karts keep theirs).
// Fields: columns 0, 6, 12 and 17, 5 characters each.
.const NAMEROW = hudText+40
netNames: {
        lda hbNames             // no names from the lobby: keep the HUD as it is
        bne !+
        rts
!:      ldx #21
        lda #$20
!:      sta NAMEROW,x
        dex
        bpl !-
        ldx #0                  // kart
nk:     stx tmp
        lda #<hbNames           // a person's kart: the lobby's name; the computer's: its own
        ldy #>hbNames
        cpx nHum
        bcc !+
        lda #<dflNames
        ldy #>dflNames
!:      sta recP
        sty recP+1
        txa
        asl
        asl
        asl
        tay                     // 8 * kart
        lda nameCol,x
        sta best                // destination column
        lda #5
        sta taken               // characters
nc:     lda (recP),y
        beq pad
        cmp #$41                // ASCII A-Z -> screen codes 1-26; digits and - stay
        bcc !+
        cmp #$5b
        bcs !+
        and #$1f
!:      iny
        jmp put
pad:    lda #$20
put:    ldx best
        sta NAMEROW,x
        inc best
        dec taken
        bne nc
        ldx tmp
        inx
        cpx #4
        bne nk
        // the colours: each field in its kart's colour
        ldx #3
cl:     ldy nameCol,x
        lda #5
        sta taken
        lda kColT,x
!:      sta hudColor+40,y
        iny
        dec taken
        bne !-
        dex
        bpl cl
        rts
}
nameCol:     .byte 0, 6, 12, 17
nameLen:     .byte 5, 5, 5, 5
dflNames:    .text "NOVA"
             .byte 0, 0, 0, 0
             .text "ZEK-9"
             .byte 0, 0, 0
             .text "VARA"
             .byte 0, 0, 0, 0
             .text "GLORB"
             .byte 0, 0, 0

// a race is over (network game): the karts in finishing order, then by distance
netRaceEnd: {
        lda netMode
        bne !+
        rts
!:      lda #250                // five seconds to read it
        sta finT
        // ordK: the finished karts by finOrd, then the others, furthest first
        ldy #0
        ldx #1
fo:     stx tmp2
        ldx #3
!:      lda finOrd,x
        cmp tmp2
        bne !+
        txa
        sta ordK,y
        iny
!:      dex
        bpl !--
        ldx tmp2
        inx
        cpx #5
        bne fo
        lda #0
        sta taken
rest:   cpy #4
        beq show
        ldx #$ff                // the furthest kart that has not finished and is not taken
        stx best
        ldx #3
rk:     lda finOrd,x
        bne rn
        lda bitT,x
        and taken
        bne rn
        lda best
        bmi better
        stx tmp
        tax                     // compare kart tmp with kart best: lap, z hi, z lo
        lda kLap,x
        ldx tmp
        cmp kLap,x
        bcc better2
        bne rn2
        ldx best
        lda kZh,x
        ldx tmp
        cmp kZh,x
        bcc better2
        bne rn2
        ldx best
        lda kZl,x
        ldx tmp
        cmp kZl,x
        bcc better2
rn2:    ldx tmp
        jmp rn
better2: ldx tmp
better: stx best
rn:     dex
        bpl rk
        ldx best
        txa
        sta ordK,y
        lda bitT,x
        ora taken
        sta taken
        iny
        jmp rest
show:   jmp showOrder
}

// the cup is over (network game): the people's karts by score, then the computer's
netCupEnd: {
        lda #4
        sta raceState
        lda #250
        sta finT
        lda #SFX_BOOST
        jsr sfxStart
        // every kart's score; the local one is in the zero page
        ldx #3
!:      txa
        asl
        asl
        asl
        asl
        asl
        tay
        lda kState+SW_SCORE,y
        sta scLo,x
        lda kState+SW_SCORE+1,y
        sta scHi,x
        dex
        bpl !-
        ldx local
        lda score
        sta scLo,x
        lda score+1
        sta scHi,x
        lda #0
        sta taken
        ldy #0
pick:   ldx #$ff
        stx best
        ldx #3
pk:     lda bitT,x
        and taken
        bne pn
        lda kHum,x              // people first
        beq pn
        lda best
        bmi pb
        stx tmp
        tax
        lda scHi,x
        ldx tmp
        cmp scHi,x
        bcc pb2
        bne pn2
        ldx best
        lda scLo,x
        ldx tmp
        cmp scLo,x
        bcc pb2
pn2:    ldx tmp
        jmp pn
pb2:    ldx tmp
pb:     stx best
pn:     dex
        bpl pk
        ldx best
        bmi ai                  // no people left: the computer's karts in order
        txa
        sta ordK,y
        lda bitT,x
        ora taken
        sta taken
        iny
        jmp pick
ai:     ldx #0
!:      lda bitT,x
        and taken
        bne !+
        txa
        sta ordK,y
        iny
!:      inx
        cpx #4
        bne !--
        jsr showOrder
        sec                     // (flow: no race tick)
        rts
}

// the names in the order of ordK in the HUD's message row, each in its kart's colour
showOrder: {
        ldx #21
        lda #$20
!:      sta SCREEN0+40,x
        sta SCREEN1+40,x
        dex
        bpl !-
        ldy #0                  // place
sp:     sty tmp
        ldx ordK,y              // kart
        lda nameCol,x           // its name in the HUD text
        sta tmp2
        lda nameLen,x
        sta best
        lda kColT,x
        sta taken
        lda nameCol,y           // destination field of this place
        tay
        ldx tmp2
!:      lda NAMEROW,x
        sta SCREEN0+40,y
        sta SCREEN1+40,y
        lda taken
        sta $d800+40,y
        inx
        iny
        dec best
        bne !-
        ldy tmp
        iny
        cpy #4
        bne sp
        lda #0                  // stays until the next message
        sta msgT
        rts
}
ordK:        .fill 4, 0
scLo:        .fill 4, 0
scHi:        .fill 4, 0
taken:       .byte 0
best:        .byte 0

// before every tick: wait for everyone's input (the joystick bits as kIn)
netTick: {
        lda netMode
        bne !+
        rts
!:
#if DETTEST
        jmp dtTick
#endif
        jsr net_step
        ldx #3
!:      lda net_in0,x
        eor #$ff
        and #$1f
        sta kIn,x
        dex
        bpl !-
        lda net_keys            // Q: someone quits
        and #$40
        beq !+
        lda #END_QUIT
        jmp net_end
!:      rts
}

#if DETTEST
// The determinism test (games/nebulakart/tools/dettest.py): a bot drives
// all four karts; the game stops at dt_halt before tick HALT_AT; JITTER
// waits 0-3 frames per tick, as the network may
#import "dettest.asm"           // .const HALT_AT = n (written by the test)
*=$3f80 "Determinism test"    // below $A000: the halt must not lie under a ROM that runs at boot
dtTick: {
        lda dtT
        cmp #<HALT_AT
        bne !+
        lda dtT+1
        cmp #>HALT_AT
        bne !+
halt:
        jmp halt
!:      inc dtT
        bne !+
        inc dtT+1
!:
#if JITTER
        lda dtRnd
        and #3
        tax
        beq jd
jw:     lda frameCnt
!:      cmp frameCnt
        beq !-
        dex
        bne jw
jd:
#endif
        // every 16 ticks each kart gets a new input: mostly throttle, a direction now and then
        lda dtT
        and #15
        bne done
        ldx #3
nk:     lda dtRnd               // 8-bit LFSR
        asl
        bcc !+
        eor #$1d
!:      sta dtRnd
        and #$0c
        cmp #$0c
        bne !+
        lda #0
!:      ora #$10
        sta kIn,x
        dex
        bpl nk
done:   rts
}
.label dt_halt = dtTick.halt
dtT:    .word 0
dtRnd:  .byte $5a
.assert "the determinism test fits below $4000", * <= $4000, true
#endif

.assert "the front end and the network code fit below the big tables", * <= $c000, true

*=$5000 "Net code (runs at $E000)"
        .import binary "net.bin"
.assert "the network code fits in 2 KB", * <= $5800, true
