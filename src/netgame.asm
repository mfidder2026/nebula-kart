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
done:   rts
}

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
        cmp #4
        bcs go
        sec
        sbc #1
        sta trackNo
        sta lastTrack
        jsr setupTrack
go:     jmp beginRace
}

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

*=$5000 "Net code (runs at $E000)"
        .import binary "net.bin"
.assert "the network code fits in 2 KB", * <= $5800, true
