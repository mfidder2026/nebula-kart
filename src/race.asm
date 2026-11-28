// =====================================================================
//  NEBULA KART - C64 race prototype (pseudo-3D road + racers)
//  Kick Assembler 5.x
//
//  Screen layout (char rows):
//    0-1   HUD text (hires, ROM font copied to $4800)
//    2-8   space sky with stars          (multicolor)
//    9-11  skyline: mountains/mesas/dunes (multicolor, scrolls in curves)
//    12-24 road (multicolor; every char code IS its own 4-pixel pattern)
//  Multicolor chars: %00=$d021 ground  %01=$d022 road  %10=$d023 rumble
//                    %11=colour RAM (only used by the sky tiles)
//
//  Raster IRQ chain: frame (252) -> mode (66/67) -> colour list entries.
//  The colour list changes $d021/$d022/$d023 per raster line to draw the
//  moving stripes. Game logic runs in the main loop (one tick per frame),
//  the IRQ only displays: ready for lockstep networking later.
// =====================================================================

.const KZ       = 8000          // perspective constant: distance = KZ/(line+1)
.const HORIZON  = 147           // raster line where road row 12 starts
.const NLINES   = 104           // road raster lines (13 rows * 8)
.const FOGL     = 40            // stripes start at this road line
.const NROWS    = 13
.const CAMOFS   = 79            // player craft sits this far ahead of the camera
.const FRAMELINE = 252          // raster line of the frame IRQ (after the road)
.const D18DELAY = 4             // delay loop before a charset switch (tuned)
.const SWITCHL  = 71            // road line of the switch to the 3rd slope charset
.const NFIX     = 8             // fixed colour-list entries
.const FX_FAR   = 1             // their indexes that set a fine scroll
.const FX_MID   = 3
.const FX_NEAR  = 4
.const FX_ROAD  = 5
// centre line characters after the slope codes (band 0: 4, bands 1 and 2: 3)
.const CL0 = 228
.const CL1 = 253
.const CL2 = 221
.const SLOPEDL  = 150           // raster line after which road rows wait a frame
// slope charsets: road rows 1-4, 5-8, 9-12 (row 0 uses the flat charset)
.label SLOPECS0 = $6800
.label SLOPECS1 = $7000
.label SLOPECS2 = $7800

.label ROADCS   = $4000
.label HUDCS    = $4800
.label SCREEN0  = $5000
.label SCREEN1  = $5400
.label SPRITES  = $5800
.const SPRBASE  = [SPRITES-$4000]/64
.label OBJSPR   = $4a00         // roadside objects, in the unused part of the HUD charset
.label EMPTYSPR = $5b80
.label CELLSPR  = $5bc0
.label RAMPSPR  = $5cc0
.label ROCKSPR  = $5dc0
.const RAMPPTR  = [RAMPSPR-$4000]/64
.const ROCKPTR  = [ROCKSPR-$4000]/64
.label SHADOWSPR = $5ec0        // the kart's shadow while it jumps
.const SHADOWPTR = [SHADOWSPR-$4000]/64
.label GATESPR  = $5f00        // time gate posts
.const GATEPTR  = [GATESPR-$4000]/64
.const CELLPTR  = [CELLSPR-$4000]/64
.const OBJPTR   = [OBJSPR-$4000]/64
.const EMPTYPTR = [EMPTYSPR-$4000]/64

// --- work RAM (not part of the PRG) ---------------------------------
.label Lline    = $6000         // colour list: 2 buffers of 64 entries
.label L21      = $6080
.label L22      = $6100
.label L23      = $6180
.label shadow   = $6200         // sprite register shadows, 2 x 32 bytes
.label centerLo = $6240         // road centre per row (16-bit signed)
.label centerHi = $6250
.label oZf      = $6260         // opponents (3 each)
.label oZl      = $6263
.label oZh      = $6266
.label oLap     = $6269
.label oSpL     = $626c
.label oSpH     = $626f
.label oOx      = $6272
.label oDl      = $6275
.label oDh      = $6278
.label order    = $627b
.label oL0      = $6280         // road edges per buffer/row as last drawn (2 x 16)
.label oL1      = $62a0
.label oR0      = $62c0
.label oR1      = $62e0
.label oCLo     = $6300
.label oCHi     = $6320
.label layLast  = $6340         // per buffer: char position of the 4 sky layers as last drawn (2 x 4)
.label L16      = $6380         // colour list: $d016 for the late (end of line) entries, 2 x 64
// slanted road (rows 1-12): edges at the 14 row boundaries
.label bCLo     = $6400         // road centre per boundary (16-bit signed)
.label bCHi     = $6410
.label bL1lo    = $6420         // left road edge (rumble|road) per boundary
.label bL1hi    = $6430
.label bR0lo    = $6440         // right road edge (road|rumble) per boundary
.label bR0hi    = $6450
.label bChg     = $6460         // boundary changed since this buffer was drawn
.label oCBlo    = $6480         // boundary centre per buffer as last drawn (2 x 16)
.label oCBhi    = $64a0
.label oLs      = $64c0         // per buffer/row: left edge cells [oLs,oLe),
.label oLe      = $64e0         //   right edge cells [oRs,oRe) as last drawn
.label oRs      = $6500
.label oRe      = $6520
.label rDirty   = $6540         // per buffer/row: still to draw (2 x 16)
.label rbcLo    = $6560         // per buffer/row: centre at the row's bottom boundary as drawn (2 x 16)
.label rbcHi    = $6780
.label oCl      = $67a0         // per buffer/row: centre line cell as drawn ($ff none), 2 x 16
.label L18      = $6580         // colour list: $d018 value (0 = keep), 2 x 64
// multiplexer: object "uses" (one pair of sprites at one height), 2 x 8,
// and the raster events that reload a slot, sorted by line (2 x 8)
.label uY       = $6600
.label uXL      = $6610
.label uXR      = $6620
.label uMsb     = $6630
.label uExp     = $6640
.label uKeep    = $6650
.label uCL      = $6660
.label uCR      = $6670
.label uPL      = $6680
.label uPR      = $6690
.label uSlot    = $66a0         // 0 (sprites 4,5) or 4 (sprites 6,7)
.label uBot     = $66b0
.label evLine   = $66c0         // sorted reload lines, $ff ends
.label evUse    = $66d0         // use index per event
.label e0R      = $66e0         // per-slot event lists while building
.label e0U      = $66e8
.label e1R      = $66f0
.label e1U      = $66f8

// --- zero page -------------------------------------------------------
.label zsa      = $02
.label zsx      = $03
.label zsy      = $04
.label z23      = $05
.label ztrig    = $06
.label listIdx  = $07
.label front    = $08
.label swapPend = $09
.label frameCnt = $0a
.label rowPtr   = $0b           // 2 bytes
.label pat      = $0d
.label zx0      = $0e
.label zx1      = $0f
.label tmp      = $10
.label tmp2     = $11
.label ptrC     = $12           // 2
.label ptrP     = $14           // 2
.label curve    = $16
.label pxLo     = $17
.label pxHi     = $18
.label spdLo    = $19
.label spdHi    = $1a
.label zFr      = $1b
.label zLo      = $1c
.label zHi      = $1d
.label lap      = $1e
.label back     = $1f
.label cLo      = $20
.label cHi      = $21
.label eLo      = $22
.label eHi      = $23
.label eL0      = $24
.label eL1      = $25
.label eR0      = $26
.label eR1      = $27
.label manual   = $28
.label joy      = $29
.label skyLo    = $2a
.label skyHi    = $2b
.label dst      = $2c           // 2
.label prevBit  = $2e
.label rowI     = $2f
.label backAdd  = $30
.label tLo      = $31
.label tHi      = $32
.label target   = $33
.label curveTk  = $34
.label shBase   = $35
.label opp      = $36
.label sprN     = $37
.label hxLo     = $38
.label hxHi     = $39
.label line     = $3a
.label numV     = $3b
.label anim     = $3c
.label msb      = $3d
.label ena      = $3e
.label expo     = $3f
.label t2Lo     = $40
.label t2Hi     = $41
.label tickCnt  = $42           // debug: ticks run (compare with frameCnt)
.label oBase    = $43           // back buffer * 16 (index into the o* arrays)
.label oi       = $44
.label mL       = $45
.label mR       = $46
.label lastFrame = $47
.label nTicks   = $48
.label aLo      = $49           // slanted edge: top position (16-bit signed)
.label aHi      = $4a
.label dd       = $4b           // slanted edge: change over the row (signed)
.label sidx     = $4c           // row*2 + side (0 left, 1 right)
.label recP     = $4d           // 2
.label pL       = $4f           // 2
.label pH       = $51           // 2
.label colA     = $53
.label cnt      = $54
.label nLs      = $55
.label nLe      = $56
.label nRs      = $57
.label nRe      = $58
.label scrBits  = $59
.label ncs      = $5a
.label nce      = $5b
.label ptrH     = $5c           // 2
// sprite multiplexer (roadside objects on sprites 4-7)
.label zc       = $5e           // IRQ: next colour-list line
.label sprIdx   = $5f           // IRQ: next sprite event (index into evLine)
.label sprLine  = $60           // IRQ: its raster line ($ff = none)
.label fptr     = $61           // 2, sprite pointers of the front screen
.label sTop0    = $63           // per slot: top of the nearest use so far
.label sTop1    = $64
.label nUse     = $65
.label objS     = $66           // track step being looked at
.label dLo      = $67           // its distance from the camera
.label dHi      = $68
.label curT     = $69
.label bot      = $6a
.label top      = $6b
.label kStep    = $6c
.label uBase    = $6d           // back buffer * 8
.label uw       = $6e
.label e0n      = $6f
.label e1n      = $70
.label crashT   = $71           // frames left of a crash wobble
.label score    = $72           // 2, BCD
.label cellNext = $74           // colour of the energy cell to take next
.label combo    = $75           // cells taken in the right order
.label flash    = $76           // HUD flash timer
.label bumpT    = $77           // frames of screen shake
.label hudCnt   = $78
.label maxSpd   = $79
.label boostT   = $7a
.label borderC  = $7b           // border colour, set by the frame IRQ
.label sfxT     = $7c
.label sfxF     = $7d
.label sfxD     = $7e
.label sfxW     = $7f
.label cNear    = $80
.label cMid     = $81
.label cFar     = $82
.label cStar    = $83
.label starV    = $84           // 2: $d016 of the star rows per buffer
.label z16      = $86
.label jumpT    = $87           // ticks left in the air
.label latLo    = $88           // drawSky: sideways shift of the sky layers
.label latHi    = $89
.label timeS    = $8a           // time left in seconds (BCD)
.label timeF    = $8b           // ticks left of this second
.label overT    = $8c           // ticks of TIME UP before a restart (0 = racing)
.label gateFl   = $8d           // ticks of the green timer flash after a gate
.label cutL     = $8e           // hill crest: road lines above this one are hidden (0 = none)
.label hopT     = $8f           // ticks left of a hop over a crest
.label lastStep = $90           // player's track step & 31, to see a crest go by
.label gameMode = $91           // 0 = demo (autopilot), 1 = a real game
.label trackNo  = $92           // 0-2: track of the cup
.label raceState = $93          // 0 countdown, 1 racing, 2 finished, 3 time up, 4 cup complete
.label cntT     = $94           // countdown ticks
.label finT     = $95           // ticks after the finish
.label msgT     = $96           // ticks until the HUD message goes (0 = it stays)
.label quitReq  = $97           // 1 = back to the title, 2 = from the demo into a game
.label demoLo   = $98
.label demoHi   = $99
.label mPos     = $9a           // title music: step
.label mFrm     = $9b           //   frames to the next step
.label fireLock = $9c
.label titleLo  = $9d
.label titleHi  = $9e
.label posFin   = $9f           // finishing position 0-3
.label mGate    = $a0           // title music: voices to gate on next frame
.label hsPos    = $a1           // high score place being entered
.label hasVdc   = $a2           // 1 = a C128: the race monitor on the 80 columns
.label vp       = $a3           // 2, VDC text pointer
.label vm       = $a5           // 2, VDC map: low bytes
.label vm2      = $a7           // 2, VDC map: high bytes
.label camX     = $a9           // camera's sideways position: half the kart's
.label kOff     = $aa           // the kart on screen: (px - camX) * 2
.label kxLo     = $ab           // the kart's left sprite x (9 bits)
.label kxHi     = $ac
.label pvLo     = $ad           // sideways velocity (1/256 px per tick, signed)
.label pvHi     = $ae
.label oppNext  = $af           // drawObjects: next opponent (nearest first)
.label oLine    = $b0
.label oIdx     = $b1
.label oTop     = $b2
.label oBot     = $b3
.label oHxLo    = $b4
.label oHxHi    = $b5
.label oPose    = $b6           // opponent pose: 0 straight, 10 nose left, 20 nose right
.label pTmp     = $b9
.label pCur     = $ba           // the pose shown: one step towards the wanted pose per 4 renders
.label pWait    = $bb
.label kIdx     = $bc           // the kart being ticked (0-3)
.label kBit     = $bd           // per kart: 1 << kart (cellGot bits)
.label isLocal  = $be           // $80: the kart on this C64 (sounds, messages); 0: another
.label local    = $bf           // this C64's kart
.label rs       = $c0           // per kart: 1 racing, 2 finished, 3 time up
.label myCol    = $c1           // colour of this C64's kart
.label nHum     = $c2           // karts driven by people (or the demo's autopilot)
.label doneCnt  = $c3
.label netMode  = $c4           // 0: one C64; else a network session
.label kNext    = $c5
.label zpOwner  = $c6           // the kart whose state is in the zero page
.label lastTrack = $c7          // the cup ends after this track (2; a network game: its choice)
// the kart table (all four karts; z of a kart = its camera z + CAMOFS)
.label kZf      = $cec0
.label kZl      = $cec4
.label kZh      = $cec8
.label kX       = $cecc
.label kLap     = $ced0
.label kSpL     = $ced4
.label kSpH     = $ced8
.label kHum     = $cedc         // 1: a person's kart (physics), 0: the computer's
.label kIn      = $cee0         // input per kart for this tick (joy bits, active high)
.label oCol     = $cee4         // colours of the three karts in the view
.label finOrd   = $cee8         // per kart: 1-4 = the order it finished in, 0 = not yet
.label finCnt   = $ceec
.label kState   = $cf00         // per kart 32 bytes: the zero page below while it is not ticked

.label PBUF     = $7f00         // the player's hard turns: left L/R, right L/R
.label OPPTURN2 = $6f40         // 3 more turned opponent sprites, after the slope charset 0 codes
.const STEERACC = 40            // steering: velocity change per tick
.const STEERMAX = 448           // top sideways speed (1.75 px per tick)
.const STEERDEC = 28            // velocity lost per tick without steering
.const KARTY    = HORIZON+100-21 // the player's sprites
.const MUXGAP   = 9             // lines between two uses of a slot
.const VSTAGEA = $5000
.const VSTAGEB = $6000
.const VHIGHA  = $e000
.const VHIGHB  = $e800
.label cellGot  = $6700         // energy cells taken this lap (128)
.const CRASHT   = 40
.const OBJK     = 48            // roadside objects at +-2*OBJK from the centre
.const BOOSTT   = 150
.const SFX_CELL  = 0
.const SFX_WRONG = 1
.const SFX_BOOST = 2
.const SFX_CRASH = 3
.const SFX_BUMP  = 4
.const SFX_JUMP  = 5
.const JUMPT     = 34            // ticks in the air after a launch pad
.const SFX_GATE  = 6
.const TIME0     = $30           // seconds at the start (BCD)
.const GATETIME  = $10           // seconds a time gate adds (BCD)
.const OVERT     = 150           // ticks of TIME UP
.const CRESTS    = 20            // hill crests at track steps 20, 52, 84, 116
.const CREST0    = CRESTS*64
.const CRESTLV   = 30            // road line where the far road ends over a crest
.const CRESTUP   = 1280          // the crest hides road from this distance on
.const HOPT      = 18            // ticks of a hop over a crest
.const SFX_BEEP  = 7
.const SFX_GO    = 8
.const SFX_BLIP  = 9
// HUD messages (front.asm: msgs)
.const M_TRACK1 = 0
.const NTRACKS  = 5             // the cup: Dune Run, Ice Ridge, Lava Rift, Neon Canyon, Moss Moon
.const M_3      = 3
.const M_GO     = 6
.const M_LAP2   = 7
.const M_FINAL  = 8
.const M_FIN1   = 9
.const M_TIMEUP = 13
.const M_OVER   = 14
.const M_CUP    = 15
.const M_DEMO   = 16

// =====================================================================
BasicUpstart2(start)
*=$080d "Lobby entry"
        jmp start               // the framework lobby starts a game at $080D

*=$0810 "Code"
start:
        sei
        lda #$7f
        sta $dc0d
        sta $dd0d
        lda $dc0d
        lda $dd0d
        lda #0
        sta $d01a

        // copy 64 ROM characters (@, A-Z, digits...) as the HUD font
        lda #$33
        sta $01
        ldx #0
!:      lda $d000,x
        sta HUDCS,x
        lda $d100,x
        sta HUDCS+$100,x
        inx
        bne !-
        lda #$35                // RAM everywhere, I/O on, no ROMs
        sta $01
#if NET
        jsr netCopy             // the network code up to $E000
#else
        jsr vdcCopy             // C128 monitor code up to $E000
        jsr vdcStart            // a C128? then its 80-column screen
#endif

        lda #<nmi
        sta $fffa
        lda #>nmi
        sta $fffb
        lda #<irqFrame
        sta $fffe
        lda #>irqFrame
        sta $ffff
        lda #0
        sta gameMode
        sta quitReq
        jsr initHigh
        jsr initSeats
#if NET
        jsr netBoot             // a session from the lobby: straight into the race
#endif
        jmp title

// --- from the title or the demo into a race (gameMode and the track are set)
beginRace:
        sei
        lda #0
        sta $d01a
        lda #<irqFrame
        sta $fffe
        lda #>irqFrame
        sta $ffff
        // VIC bank 1 ($4000-$7fff)
        lda $dd02
        ora #3
        sta $dd02
        lda $dd00
        and #$fc
        ora #2
        sta $dd00

        lda #$0b               // screen off until both buffers are drawn
        sta $d011
        lda #$08
        sta $d016
        lda #0
        sta $d020
        sta $d021
        lda #$42
        sta $d018

        lda #$ff                // all sprites multicolour
        sta $d01c
        sta evLine              // no sprite events yet
        sta evLine+8
        sta sprLine
        lda #0
        sta $d025               // shared colour 1: black outline
        sta $d01b
        lda #7
        sta $d026               // shared colour 2: yellow glow

        lda #0
        sta front
        sta swapPend
        sta frameCnt
        sta manual
        sta skyLo
        sta skyHi
        sta quitReq
        jsr initScreens
        jsr initSound
        jsr initRace
        // nothing drawn yet: force full redraws
        ldx #31
!:      lda #0
        sta oL0,x
        sta oR0,x
        lda #160
        sta oL1,x
        sta oR1,x
        lda #$80
        sta oCHi,x
        sta oCBhi,x
        lda #0
        sta rDirty,x
        sta rbcHi,x
        sta oLs,x
        sta oLe,x
        sta oRs,x
        lda #40
        sta oRe,x
        lda #80
        sta rbcLo,x
        dex
        bpl !-
        lda #$ff
        ldx #7
!:      sta layLast,x
        dex
        bpl !-
        // fill both buffers (screen, colour list, sprites) before the IRQ starts
        ldx #1
!:      stx back
        lda backAddTab,x
        sta backAdd
        lda shBaseTab,x
        sta shBase
        lda oBaseTab,x
        sta oBase
        lda uBaseTab,x
        sta uBase
        jsr render
        ldx back
        dex
        bpl !-
        jsr copySprites
        lda frameCnt
        sta lastFrame

        lda #FRAMELINE
        sta $d012
!:      lda $d012              // screen on at the bottom: the first frame is a finished one
        cmp #FRAMELINE-4
        bne !-
        lda $d011
        bmi !-
        lda #$1b
        sta $d011
        lda #1
        sta $d01a
        asl $d019
        cli

// --- main loop: game ticks, then one rendered frame per display frame.
// The ticks for the next frame run while the frame just drawn still waits
// to be shown, so the render gets the whole frame.
main:
        // one game tick per display frame that passed (max 4), so the
        // game speed stays the same when a frame takes longer to draw
        lda frameCnt
        tay
        sec
        sbc lastFrame
        sty lastFrame
        bne !+
        lda #1
!:      cmp #5
        bcc !+
        lda #4
!:      sta nTicks
tl:
#if NET
        jsr netTick             // lockstep: everyone's input for this tick
#endif
        jsr tick
        jsr sound
        dec nTicks
        bne tl
        lda quitReq
        beq !+
        jmp toTitle
!:      jsr vdcUpdate           // C128: karts on the map
waitSwap:
        lda swapPend
        bne waitSwap
        lda front
        eor #1
        sta back
        tax
        lda backAddTab,x
        sta backAdd
        lda shBaseTab,x
        sta shBase
        lda oBaseTab,x
        sta oBase
        lda uBaseTab,x
        sta uBase
#if TIMING
        lda #2
        sta $d020
#endif
        jsr render

renderDone:
#if TIMING
        lda #0
        sta $d020
#endif
        lda #1
        sta swapPend
        jmp main

nmi:    rti

// race over: raster IRQ and sprites off, then the title (bank 0)
toTitle:
#if NET
        lda netMode             // a network game: back to the lobby
        beq !+
        lda #1                  // game over
        jmp net_end
!:
#endif
        sei
        lda #0
        sta $d01a
        sta $d015
        asl $d019
        jmp title

// =====================================================================
//  IRQ handlers
// =====================================================================
irqFrame: {
        sta zsa
        stx zsx
        sty zsy
        asl $d019
body:
        lda borderC
        sta $d020
        lda #0
        sta $d021
        lda #$08
        sta $d016
        lda swapPend
        beq noswap
        lda front
        eor #1
        sta front
        lda #0
        sta swapPend
noswap:
        // every frame: the multiplexer changed sprites 4-7 during the last one
        jsr copySprites
        ldx front
        lda d018Hud,x
        sta $d018
        inc frameCnt
        lda #<irqMode
        sta $fffe
        lda #>irqMode
        sta $ffff
        lda #66
        sta $d012
        lda zsa
        ldx zsx
        ldy zsy
        rti
}

irqMode: {
        sta zsa
        stx zsx
        sty zsy
        asl $d019
        ldx front
        lda d018Road,x
        ldy #67
w:      cpy $d012
        bne w
        sta $d018
        lda starV,x             // star rows: multicolour + their fine scroll
        sta $d016
        lda listBaseTab,x
        sta listIdx
        tay
        lda Lline,y
        sec
        sbc #1
        sta $d012
        lda #<irqList
        sta $fffe
        lda #>irqList
        sta $ffff
        lda zsa
        ldx zsx
        ldy zsy
        rti
}

irqList: {
        sta zsa
        stx zsx
        sty zsy
        asl $d019
next:
        // next event: a colour entry (exact line) or a sprite reload (any
        // line in a window, so a colour entry close by goes first)
        ldy listIdx
        lda Lline,y
        bne !+
        lda #$ff
!:      sta zc
        lda sprLine
        cmp #$fb
        bcs doCol               // no sprite event left
        adc #4                  // a reload takes ~2 lines: colours first if close
        cmp zc
        bcs doCol
        jmp doSpr
doCol:
        lda zc
        cmp #$ff
        bne !+
        jmp toFrame
!:      lda L18,y
        cmp #1
        bne !+
        jmp late
!:      ldx L21,y
        lda L23,y
        sta z23
        lda L22,y
        pha
        lda Lline,y
        tay
        pla
w:      cpy $d012               // wait until the target line starts
        beq go
        bcs w
go:     stx $d021
        sta $d022
        lda z23
        sta $d023
        // charset switch: written at the end of this line, after the last
        // character fetch and before the badline of the next char row
        ldy listIdx
        lda L18,y
        beq !+
        ldx #D18DELAY
w2:     dex
        bne w2
        sta $d018
!:      inc listIdx
        jmp sched
late:   // end of this line: fine scroll and colours for the next char row
        lda L16,y
        sta z16
        ldx L21,y
        lda L23,y
        sta z23
        lda L22,y
        pha
        lda Lline,y
        tay
        pla
lw:     cpy $d012
        beq lg
        bcs lw
lg:     ldy z16                 // background first: it shows on the next line
        stx $d021
        sty $d016
        sta $d022
        lda z23
        sta $d023
        inc listIdx
        jmp sched
doSpr:
        // reload one slot (2 sprites) for the next object pair down
        ldy sprIdx
        lda evUse,y
        tay
        ldx uSlot,y             // 0 or 4: register offset
        lda uY,y
        sta $d009,x
        sta $d00b,x
        lda uXL,y
        sta $d008,x
        lda uXR,y
        sta $d00a,x
        lda $d010
        and uKeep,y
        ora uMsb,y
        sta $d010
        lda $d017
        and uKeep,y
        ora uExp,y
        sta $d017
        sta $d01d
        txa
        lsr
        tax                     // 0 or 2
        lda uCL,y
        sta $d02b,x
        lda uCR,y
        sta $d02c,x
        lda uPR,y
        pha
        lda uPL,y
        pha
        txa
        clc
        adc #4
        tay
        pla
        sta (fptr),y
        iny
        pla
        sta (fptr),y
        inc sprIdx
        ldy sprIdx
        lda evLine,y
        sta sprLine
sched:
        // trigger one line before the earliest of the two
        ldy listIdx
        lda Lline,y
        bne !+
        lda #$ff
!:      cmp sprLine
        bcc !+
        lda sprLine
!:      cmp #$ff
        beq toFrame
        sec
        sbc #1
        sta ztrig
        sec
        sbc $d012
        bcs !+
        jmp next                // already there: handle now
!:      cmp #2
        bcs !+
        jmp next                // too close for a new IRQ
!:      lda ztrig
        sta $d012
        jmp out
toFrame:
        lda $d012
        cmp #FRAMELINE-1
        bcc !+
        jmp irqFrame.body       // already late: do the frame work now
!:      lda #FRAMELINE
        sta $d012
        lda #<irqFrame
        sta $fffe
        lda #>irqFrame
        sta $ffff
out:    lda zsa
        ldx zsx
        ldy zsy
        rti
}

copySprites: {
        ldx front
        lda backAddTab,x
        clc
        adc #>[SCREEN0+$3f8]
        sta fptr+1
        lda #<[SCREEN0+$3f8]
        sta fptr
        lda uBaseTab,x
        sta sprIdx
        tay
        lda evLine,y
        sta sprLine
        lda shBaseTab,x
        tax
        .for (var i=0; i<16; i++) {
            lda shadow+i,x
            sta $d000+i
        }
        lda shadow+16,x
        sta $d010
        lda shadow+17,x
        sta $d015
        lda shadow+18,x
        sta $d017
        sta $d01d
        .for (var i=0; i<8; i++) {
            lda shadow+20+i,x
            sta $d027+i
        }
        .for (var i=0; i<4; i++) {
            lda shadow+28+i,x
            ldy #4+i
            sta (fptr),y
        }
        rts
}

// =====================================================================
//  Init
// =====================================================================
initScreens: {
        // HUD rows 0-1 and star rows 2-8 on both screens
        ldx #0
!:      lda hudText,x
        sta SCREEN0,x
        sta SCREEN1,x
        lda hudColor,x
        sta $d800,x
        inx
        cpx #80
        bne !-
        ldx #0
!:      lda #9                  // multicolour, %11 = white stars
        sta $d800+80,x
        inx
        bne !-
        // and the last 24 of 280
        ldx #0
!:      lda #9
        sta $d800+80+256,x
        inx
        cpx #24
        bne !-
        // skyline rows 9-11: %11 = the dunes (colour by track)
        ldx #0
!:      lda duneCol
        sta $d800+9*40,x
        inx
        cpx #120
        bne !-
        // road rows 12-24
        ldx #0
        lda #9
!:      sta $d800+12*40,x
        sta $d800+12*40+256,x
        inx
        bne !-
        rts
}

initRace: {
        lda #2
        sta pCur
        lda #0
        sta pWait
        sta borderC
        sta finCnt
        ldx #127
!:      sta cellGot,x
        dex
        bpl !-
        ldx #3
!:      sta finOrd,x
        dex
        bpl !-
        // the kart table: the grid, the computer's speeds (faster on later tracks)
        ldx #3
!:      lda #0
        sta kZf,x
        sta kZh,x
        sta kLap,x
        lda gridCam,x
        clc
        adc #CAMOFS
        sta kZl,x
        lda gridX,x
        sta kX,x
        ldy trackNo
        lda trkFast,y
        clc
        adc aiSpL,x
        sta kSpL,x
        lda aiSpH,x
        adc #0
        sta kSpH,x
        dex
        bpl !-
        // the people's karts (the local one's state is in the zero page)
        lda local
        sta kIdx
        jsr swapOut
        ldx #3
ik:     stx kNext
        lda kHum,x
        beq !+
        stx kIdx
        jsr swapIn
        jsr initKart
        jsr swapOut
!:      ldx kNext
        dex
        bpl ik
        lda local
        sta kIdx
        sta zpOwner
        tax
        lda kColT,x
        sta myCol
        jsr swapIn
        jsr viewLocal
        jmp raceStart           // countdown and the track's name
}

// one kart on the grid (kart kIdx), in the zero page
initKart: {
        ldx kIdx
        lda bitT,x
        sta kBit
        lda gridCam,x
        sta zLo
        lda gridX,x
        sta pxHi
        lda gameMode
        sta manual
        lda #1
        sta rs
        lda #0
        sta posFin
        sta combo
        sta crashT
        sta boostT
        sta jumpT
        sta overT
        sta gateFl
        sta hopT
        sta lastStep
        lda #TIME0
        sta timeS
        lda #50
        sta timeF
        lda #0
        sta zFr
        sta zHi
        sta lap
        sta skyLo               // (every kart: the sky is in its state)
        sta skyHi
        sta spdLo
        sta spdHi
        sta pxLo
        sta pvLo
        sta pvHi
        sta curve
        sta curveTk
        rts
}

// =====================================================================
//  Game tick (deterministic: input -> state)
// =====================================================================
tick: {
        inc tickCnt
        jsr flow                // countdown, finish, demo: C set = no race tick
        bcc !+
        rts
!:      lda netMode             // a network game: netTick filled kIn
        bne !+
        lda $dc00
        eor #$ff
        and #$1f
        ldx local
        sta kIn,x
!:      jsr aiMove
        lda #0
        sta doneCnt
        // the people's karts in the same order on every C64 (kart 0 first)
        ldx #0
kl:     stx kNext
        lda kHum,x
        beq kn
        stx kIdx
        lda #0
        cpx local
        bne !+
        lda #$80
!:      sta isLocal
        jsr kartRun
kn:     ldx kNext
        inx
        cpx #4
        bne kl
        lda local               // the local kart back into the zero page
        jsr ownZp
        lda #$80
        sta isLocal
        // the race is over when every person's kart is done
        lda raceState
        cmp #1
        bne !+
        lda doneCnt
        cmp nHum
        bcc !+
        lda #2
        sta raceState
        lda #120
        sta finT
#if NET
        jsr netRaceEnd          // a network game: the finishing order, a little longer
#endif
!:      jmp viewLocal
}

// kart A's state into the zero page (the one there now back to kState)
ownZp: {
        cmp zpOwner
        beq !+
        pha
        lda zpOwner
        sta kIdx
        jsr swapOut
        pla
        sta kIdx
        sta zpOwner
        jmp swapIn
!:      sta kIdx
        rts
}

// one person's kart: into the zero page, tick it, into the kart table
kartRun: {
        lda kIdx
        jsr ownZp
        jsr buildView
        ldx kIdx
        lda kIn,x
        sta joy
        jsr kTick
        jsr kWrite
        lda rs                  // done: finished (time counted) or out of time
        cmp #3
        beq out
        cmp #2
        bne sw
        lda timeS
        bne sw
        inc doneCnt
        jmp sw
out:    lda netMode
        beq sw
        inc doneCnt
sw:     rts
}

kTick: {
        // finished: the time left becomes points (100 per second)
        lda rs
        cmp #2
        bne kt1
        lda timeS
        beq kt1
        lda tickCnt
        and #1
        bne kt1
        php
        sei
        sed
        lda timeS
        sec
        sbc #1
        sta timeS
        lda score
        clc
        adc #$10
        sta score
        lda score+1
        adc #0
        sta score+1
        cld
        plp
        lda #SFX_BLIP
        jsr sfxStart
kt1:    lda joy
        beq noIn
        lda #1
        sta manual
noIn:   lda gameMode            // the demo and a finished race drive themselves
        beq auto
        lda rs
        cmp #2
        bcs auto
        lda manual
        bne haveJoy
auto:   lda #0
        sta manual
        jsr autopilot
haveJoy:
        // --- the clock: one second per 50 ticks; at 0 the kart brakes to a stop
        lda gateFl
        beq !+
        dec gateFl
!:      lda overT
        beq tRun
        dec overT
        bne !+
        lda netMode             // TIME UP over: back to the title (one C64)
        bne tOk
        lda #1
        sta quitReq
        rts
!:      lda overT
        cmp #OVERT/2
        bne !+
        ldx #M_OVER
        lda #0
        jsr showMsg
!:      lda #$02                // brake, nothing else
        sta joy
        jmp tOk
tRun:   lda rs                  // the clock only runs while racing
        cmp #3
        bne !+
        lda #$02                // out of time: brake
        sta joy
!:      cmp #1
        bne tOk
        dec timeF
        bne tOk
        lda #50
        sta timeF
        php
        sei
        sed
        lda timeS
        sec
        sbc #1
        sta timeS
        cld
        plp
        lda timeS
        bne tOk
        lda #OVERT
        sta overT
        lda #3
        sta rs
        ldx #M_TIMEUP
        lda #0
        jsr showMsg
        lda #0
        sta boostT
        lda #$02
        sta joy
        lda #SFX_WRONG
        jsr sfxStart
tOk:
        // --- boost and crash timers
        lda #5
        ldx boostT
        beq !+
        dec boostT
        lda joy
        ora #$10                // boost: full throttle, top speed 6
        sta joy
        lda #6
!:      sta maxSpd
        lda crashT
        beq !+
        dec crashT
        lda joy
        and #$ec                // spinning out: no throttle or brake
        sta joy
!:      lda jumpT
        beq !+
        dec jumpT
        beq land
        lda joy
        and #$f3                // in the air: no steering
        sta joy
        jmp !+
land:   lda #SFX_BUMP
        jsr sfxStart
!:      lda hopT
        beq !+
        dec hopT
        bne !+
        lda #SFX_BUMP
        jsr sfxStart
!:
        // --- speed
        lda joy
        and #$11                // up or fire: accelerate
        beq noAcc
        lda spdLo
        clc
        adc #$06
        sta spdLo
        bcc !+
        inc spdHi
!:      lda spdHi
        cmp maxSpd
        bcc spdOk
        lda maxSpd
        sta spdHi
        lda #0
        sta spdLo
        jmp spdOk
noAcc:  lda joy
        and #$02
        beq coast
        lda #$14
        jsr slowDown
        jmp spdOk
coast:  lda #$03
        jsr slowDown
spdOk:
        // --- off road: |px| >= 62 brakes hard (not in the air)
        lda jumpT
        bne onRoad
        lda pxHi
        bpl !+
        eor #$ff
        clc
        adc #1
!:      cmp #62
        bcc onRoad
        lda spdHi
        cmp #2
        bcc onRoad
        lda #$18
        jsr slowDown
onRoad:
        // --- steering (needs some speed)
        // steering builds up a sideways velocity (reversing is twice as
        // quick); without steering it dies down; it moves the kart while
        // the kart moves
        lda spdHi
        beq vFree
        lda joy
        and #$0c
        beq vFree
        and #$04
        beq vRight
        lda pvHi
        bmi !+
        jsr vSub
!:      jsr vSub
        jmp vClamp
vRight: lda pvHi
        bpl !+
        jsr vAdd
!:      jsr vAdd
        jmp vClamp
vFree:  lda pvHi
        bmi vNeg
        ora pvLo
        beq vDone
        lda pvLo
        sec
        sbc #STEERDEC
        sta pvLo
        lda pvHi
        sbc #0
        sta pvHi
        bpl vDone
        jmp vZero
vNeg:   lda pvLo
        clc
        adc #STEERDEC
        sta pvLo
        lda pvHi
        adc #0
        sta pvHi
        bmi vDone
vZero:  lda #0
        sta pvLo
        sta pvHi
        jmp vDone
vClamp: lda pvHi
        bmi vcn
        cmp #>STEERMAX
        bcc vDone
        bne vMax
        lda pvLo
        cmp #<STEERMAX
        bcc vDone
vMax:   lda #<STEERMAX
        sta pvLo
        lda #>STEERMAX
        sta pvHi
        jmp vDone
vcn:    cmp #>[-STEERMAX & $ffff]
        bcc vMin
        bne vDone
        lda pvLo
        cmp #<[-STEERMAX & $ffff]
        bcs vDone
vMin:   lda #<[-STEERMAX & $ffff]
        sta pvLo
        lda #>[-STEERMAX & $ffff]
        sta pvHi
vDone:  lda spdHi
        ora spdLo
        beq noSteer
        lda pxLo
        clc
        adc pvLo
        sta pxLo
        lda pxHi
        adc pvHi
        sta pxHi
noSteer:
        // --- t = curve * speedHi (signed, +-80)
        lda #0
        ldx spdHi
        beq tDone
!:      clc
        adc curve
        dex
        bne !-
tDone:  sta tLo
        ldy #0
        ora #0
        bpl !+
        dey
!:      sty tHi
        // sky scroll += t
        lda skyLo
        clc
        adc tLo
        sta skyLo
        lda skyHi
        adc tHi
        sta skyHi
        // centrifugal: px -= t*2 (in 1/256 px): about a third of full steering
        asl tLo
        rol tHi
        lda pxLo
        sec
        sbc tLo
        sta pxLo
        lda pxHi
        sbc tHi
        sta pxHi
        // clamp px to -120..120
        lda pxHi
        bmi neg
        cmp #121
        bcc pxOk
        lda #120
        sta pxHi
        jmp pxOk
neg:    cmp #[-120 & $ff]
        bcs pxOk
        lda #[-120 & $ff]
        sta pxHi
pxOk:
        // --- advance camera z (wraps at $2000 = one lap)
        lda zFr
        clc
        adc spdLo
        sta zFr
        lda zLo
        adc spdHi
        sta zLo
        bcc !+
        inc zHi
!:      lda zHi
        cmp #$20
        bcc noLap
        and #$1f
        sta zHi
        jsr clearCells
        inc lap
        jsr lapDone             // messages, the finish after lap 3
noLap:
        // --- curve eases towards the track a bit ahead
        lda zLo                 // index = ((z+192)>>6) & 127
        clc
        adc #192
        sta tmp2
        lda zHi
        adc #0
        sta tmp
        lda tmp2
        asl
        rol tmp
        asl
        rol tmp
        lda tmp
        and #127
        tax
        inc curveTk
        lda curveTk
        and #1
        bne cDone
        lda trackCurve,x
        sec
        sbc curve
        beq cDone
        bvc !+
        eor #$80
!:      bmi cDec
        inc curve
        jmp cDone
cDec:   dec curve
cDone:
        // --- over a hill crest at speed: a short hop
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
        and #31
        cmp lastStep
        beq hopDone
        sta lastStep
        cmp #CRESTS
        bne hopDone
        lda spdHi
        cmp #4
        bcc hopDone
        lda jumpT
        ora hopT
        bne hopDone
        lda #HOPT
        sta hopT
hopDone:
        // --- opponents
        ldx #2
oLoop:  // D = (oz - camz) & $1fff
        lda oZl,x
        sec
        sbc zLo
        sta oDl,x
        lda oZh,x
        sbc zHi
        and #$1f
        sta oDh,x
        // collision: D in 72..86 and |ox-px| < 18 (not in the air)
        bne noHit
        lda jumpT
        bne noHit
        lda oDl,x
        cmp #72
        bcc noHit
        cmp #87
        bcs noHit
        lda oOx,x
        sec
        sbc pxHi
        bpl !+
        eor #$ff
        clc
        adc #1
!:      cmp #18
        bcs noHit
        // bump: slow down to just below the opponent and push sideways
        txa
        pha
        lda #SFX_BUMP
        jsr sfxStart
        pla
        tax
        lda oSpH,x
        sec
        sbc #1
        cmp spdHi
        bcs !+
        sta spdHi
!:      lda pxHi
        sec
        sbc oOx,x
        bmi pushL
        inc pxHi
        inc pxHi
        jmp noHit
pushL:  dec pxHi
        dec pxHi
noHit:  dex
        bmi !+
        jmp oLoop
!:
        jmp objHit
}

// the computer's karts drive on at their own speed
aiMove: {
        ldx #3
am:     lda kHum,x
        bne an
        lda kZf,x
        clc
        adc kSpL,x
        sta kZf,x
        lda kZl,x
        adc kSpH,x
        sta kZl,x
        bcc an
        inc kZh,x
        lda kZh,x
        cmp #$20
        bcc an
        and #$1f
        sta kZh,x
        inc kLap,x
        lda kLap,x              // the computer's kart finishes after three laps
        cmp #3
        bne an
        jsr markFin
an:     dex
        bpl am
        rts
}

// kart X has finished: remember in which order
markFin: {
        lda finOrd,x
        bne !+
        inc finCnt
        lda finCnt
        sta finOrd,x
!:      rts
}

// the kart in the zero page back into the kart table
kWrite: {
        ldx kIdx
        lda zFr
        sta kZf,x
        lda zLo
        clc
        adc #CAMOFS
        sta kZl,x
        lda zHi
        adc #0
        ldy lap
        cmp #$20
        bcc !+
        and #$1f
        iny
!:      sta kZh,x
        tya
        sta kLap,x
        lda pxHi
        sta kX,x
        lda spdLo
        sta kSpL,x
        lda spdHi
        sta kSpH,x
        rts
}

// the opponents' arrays: the other three karts, seen from kart kIdx (its state
// is in the zero page)
buildView: {
        ldy #0
        ldx #0
bv:     cpx kIdx
        beq bn
        lda kZf,x
        sta oZf,y
        lda kZl,x
        sta oZl,y
        lda kZh,x
        sta oZh,y
        lda kLap,x
        sta oLap,y
        lda kX,x
        sta oOx,y
        lda kSpL,x
        sta oSpL,y
        lda kSpH,x
        sta oSpH,y
        lda kColT,x
        sta oCol,y
        iny
bn:     inx
        cpx #4
        bne bv
        jmp oppDist             // and their distances from this kart's camera
}
viewLocal: {
        lda local
        sta kIdx
        jmp buildView
}

// the zero page state of a kart <-> kState
.var SWAPV = List().add(curve, pxLo, pxHi, spdLo, spdHi, zFr, zLo, zHi, lap, manual,
    skyLo, skyHi, curveTk, crashT, score, score+1, cellNext, combo, maxSpd, boostT,
    jumpT, timeS, timeF, overT, gateFl, hopT, lastStep, pvLo, pvHi, posFin, kBit, rs)
.const SW_SCORE = 14
.if (SWAPV.size() > 32) .error "kart state too large"
swapIn: {
        lda kIdx
        asl
        asl
        asl
        asl
        asl
        tax
        .for (var i=0; i<SWAPV.size(); i++) {
            lda kState+i,x
            sta SWAPV.get(i)
        }
        rts
}
swapOut: {
        lda kIdx
        asl
        asl
        asl
        asl
        asl
        tax
        .for (var i=0; i<SWAPV.size(); i++) {
            lda SWAPV.get(i)
            sta kState+i,x
        }
        rts
}

// one C64, kart 0 is the player's (the network game sets these from the handoff)
initSeats: {
        lda #0
        sta local
        sta zpOwner
        sta netMode
        ldx #3
!:      sta kHum,x
        dex
        bpl !-
        lda #1
        sta kHum
        sta nHum
#if TEST4
        sta kHum+1              // test: four karts with full physics
        sta kHum+2
        sta kHum+3
        lda #4
        sta nHum
#endif
        lda #$80
        sta isLocal
        rts
}

// opponents' distance from the camera (also before the start)
oppDist: {
        ldx #2
!:      lda oZl,x
        sec
        sbc zLo
        sta oDl,x
        lda oZh,x
        sbc zHi
        and #$1f
        sta oDh,x
        dex
        bpl !-
        rts
}

vSub: {
        lda pvLo
        sec
        sbc #STEERACC
        sta pvLo
        lda pvHi
        sbc #0
        sta pvHi
        rts
}
vAdd: {
        lda pvLo
        clc
        adc #STEERACC
        sta pvLo
        lda pvHi
        adc #0
        sta pvHi
        rts
}

// --- player against roadside objects and energy cells at the player's step
objHit: {
        lda jumpT
        beq !+
        rts
!:      lda zLo
        clc
        adc #CAMOFS
        sta tLo
        lda zHi
        adc #0
        sta tHi
        lda tLo
        and #$c0
        clc
        adc #32
        sec
        sbc zLo                 // D of that step
        cmp #CAMOFS-7
        bcc none
        cmp #CAMOFS+8
        bcs none
        lda tLo
        asl
        rol tHi
        asl
        rol tHi
        lda tHi
        and #127
        tax
        lda objT,x
        beq none
        sta curT
        and #15
        cmp #7
        bcs cell
        // roadside objects stand at +-2*OBJK
        lda crashT
        bne none
        lda curT
        and #15
        beq tryR
        lda pxHi
        bpl tryR
        cmp #[[-2*OBJK+18] & $ff]
        bcs tryR
        jmp crash
tryR:   lda curT
        and #$f0
        beq none
        lda pxHi
        bmi none
        cmp #2*OBJK-18
        bcc none
crash:
        lda #SFX_CRASH
        jsr sfxStart
        lda #CRASHT
        sta crashT
        lda #0
        sta boostT
        sta spdLo
        lda #1
        sta spdHi
        lda pxHi                // thrown back towards the road
        bmi !+
        lda #60
        sta pxHi
        rts
!:      lda #[-60 & $ff]
        sta pxHi
none:   rts

cell:   lda curT
        and #15
        cmp #12
        bne notGate
        // time gate: more time (max 99), once per lap
        lda cellGot,x
        and kBit
        bne gDone
        lda cellGot,x
        ora kBit
        sta cellGot,x
        lda overT
        bne gDone
        php
        sei
        sed
        lda timeS
        clc
        adc #GATETIME
        bcc !+
        lda #$99
!:      sta timeS
        cld
        plp
        lda #100
        sta gateFl
        lda #SFX_GATE
        jsr sfxStart
        lda #$02                // 20 points
        jmp addScore
gDone:  rts
notGate:
        cmp #10
        bcc isCell
        // launch pad or rock: in its lane?
        lda curT
        lsr
        lsr
        lsr
        lsr
        tay
        lda laneX,y
        sec
        sbc pxHi
        bpl !+
        eor #$ff
        clc
        adc #1
!:      cmp #20
        bcc !+
        rts
!:      lda curT
        and #15
        cmp #11
        beq rock
        lda #JUMPT              // launch: a jump and 50 points
        sta jumpT
        lda #SFX_JUMP
        jsr sfxStart
        lda #$05
        jmp addScore
rock:   lda crashT
        beq !+
        rts
!:
      lda #SFX_CRASH
        jsr sfxStart
        lda #CRASHT
        sta crashT
        lda #0
        sta boostT
        sta spdLo
        lda #1
        sta spdHi
        rts
isCell: lda cellGot,x
        and kBit
        beq !+
        rts
!:
        lda curT
        lsr
        lsr
        lsr
        lsr
        tay
        lda laneX,y
        sec
        sbc pxHi
        bpl !+
        eor #$ff
        clc
        adc #1
!:      cmp #16
        bcc !+
        rts
!:
        lda cellGot,x
        ora kBit
        sta cellGot,x
        lda #$01                // 10 points
        jsr addScore
        lda #SFX_CELL
        jsr sfxStart
        lda curT
        and #15
        sec
        sbc #7
        cmp cellNext
        bne wrong
        inc combo
        inc cellNext
        lda cellNext
        cmp #3
        bne !+
        // the full set in the right order: boost and 500 points
        lda #0
        sta cellNext
        lda #BOOSTT
        sta boostT
        lda #$50
        jsr addScore
        lda #SFX_BOOST
        jsr sfxStart
!:      rts
wrong:  pha
        lda #SFX_WRONG
        jsr sfxStart
        pla
        ldx #0                  // wrong colour: start again (it may be a first)
        cmp #0
        bne !+
        inx
!:      stx cellNext
        lda #0
        sta combo
        rts
}

// score += A (BCD, in tens of points)
addScore: {
        php
        sei                     // the IRQ handlers must not run in decimal mode
        sed
        clc
        adc score
        sta score
        lda score+1
        adc #0
        sta score+1
        cld
        plp
        rts
}

// this kart's cells and gates come back (a new lap)
clearCells: {
        lda kBit
        eor #$ff
        sta tmp
        ldx #127
!:      lda cellGot,x
        and tmp
        sta cellGot,x
        dex
        bpl !-
        rts
}

slowDown: {
        sta tmp
        lda spdLo
        sec
        sbc tmp
        sta spdLo
        lda spdHi
        sbc #0
        sta spdHi
        bcs !+
        lda #0
        sta spdLo
        sta spdHi
!:      rts
}

autopilot: {
        // aim for the inside of the curve (or an energy cell), dodge racers ahead
        lda curve
        asl
        sta target
        lda zLo                 // steps 1-3 ahead of the player
        clc
        adc #CAMOFS+64
        sta tLo
        lda zHi
        adc #0
        sta tHi
        lda tLo
        asl
        rol tHi
        asl
        rol tHi
        ldy #3
ac:     lda tHi
        and #127
        tax
        lda objT,x
        and #15
        cmp #7
        bcc !+
        cmp #11
        beq rk
        cmp #12
        beq !+
        lda cellGot,x
        and kBit
        bne !+
        lda objT,x
        lsr
        lsr
        lsr
        lsr
        tax
        lda laneX,x
        sta target
        jmp acDone
rk:     lda objT,x              // a rock: aim beside it
        lsr
        lsr
        lsr
        lsr
        tax
        lda rockAvoid,x
        sta target
        jmp acDone
!:      inc tHi
        dey
        bne ac
acDone:
        ldx #2
al:     lda oDh,x
        bne skip
        lda oDl,x
        cmp #80
        bcc skip
        cmp #200
        bcs skip
        lda oOx,x
        sec
        sbc target
        bpl !+
        eor #$ff
        clc
        adc #1
!:      cmp #24
        bcs skip
        lda oOx,x
        bmi oppL
        sec
        sbc #44
        sta target
        jmp skip
oppL:   clc
        adc #44
        sta target
skip:   dex
        bpl al

        lda #$10                // fire: full throttle
        sta joy
        // diff = px + v/32 - target (16-bit): where the kart will be soon
        lda pvLo
        sta t2Lo
        lda pvHi
        ldx #5
!:      cmp #$80
        ror
        ror t2Lo
        dex
        bne !-
        lda pxHi
        ldy #0
        ora #0
        bpl !+
        dey
!:      sty tHi
        clc
        adc t2Lo
        sta tLo
        lda t2Lo
        ldy #0
        ora #0
        bpl !+
        dey
!:      tya
        adc tHi
        sta tHi
        lda target
        ldy #0
        ora #0
        bpl !+
        dey
!:      sty t2Hi
        lda tLo
        sec
        sbc target
        sta tLo
        lda tHi
        sbc t2Hi
        bmi isNeg
        bne steerL
        lda tLo
        cmp #4
        bcc done
steerL: lda joy
        ora #$04
        sta joy
        rts
isNeg:  cmp #$ff
        bne steerR
        lda tLo
        cmp #$fd
        bcs done
steerR: lda joy
        ora #$08
        sta joy
done:   rts
}

// =====================================================================
//  Sound: voice 1 = engine (pitch follows the speed), voice 2 = effects
// =====================================================================

initSound: {
        ldx #$18
        lda #0
!:      sta $d400,x
        dex
        bpl !-
        lda #$0f
        sta $d418               // volume 15
        lda #$08
        sta $d403               // engine: pulse 50%
        lda #$00
        sta $d405
        lda #$a0
        sta $d406
        lda #$41
        sta $d404
        lda #$00
        sta $d40c
        lda #$f0
        sta $d40d
        lda #$08
        sta $d40a               // effects pulse width
        rts
}

// once per tick
sound: {
        // engine: freq hi = 5 + speed/64, a little rumble in the low byte
        lda spdLo
        asl
        lda spdHi
        rol
        asl
        asl
        clc
        adc #5
        sta $d401
        lda tickCnt
        and #3
        asl
        asl
        asl
        asl
        asl
        sta $d400
        // effect
        lda sfxT
        beq done
        dec sfxT
        beq off
        lda sfxF
        clc
        adc sfxD
        sta sfxF
        sta $d408
done:   rts
off:    lda sfxW
        sta $d40b               // gate off
        rts
}

// A = effect number
sfxStart: {
        bit isLocal             // another C64's kart: no sound here
        bmi !+
        rts
!:      asl
        asl
        tax
        lda sfxTab,x
        sta sfxW
        lda sfxTab+1,x
        sta sfxF
        sta $d408
        lda sfxTab+2,x
        sta sfxD
        lda sfxTab+3,x
        sta sfxT
        lda #0
        sta $d407
        lda sfxW
        sta $d40b               // retrigger: gate off, then on
        ora #1
        sta $d40b
        rts
}
// waveform, start freq hi, change per tick, ticks
sfxTab:      .byte $10, $20, $06, 10        // cell: triangle chirp up
             .byte $40, $10, $fe, 10        // wrong colour: low buzz down
             .byte $20, $08, $03, 45        // boost: long saw sweep up
             .byte $80, $28, $ff, 30        // crash: noise falling
             .byte $80, $40, $f8, 6         // bump: short noise knock
             .byte $10, $10, $04, 16        // jump: triangle rising
             .byte $10, $30, $03, 24        // time gate: bright rising chime
             .byte $10, $40, $00, 8         // countdown beep
             .byte $10, $80, $00, 25        // GO
             .byte $10, $60, $04, 3         // bonus blip

// =====================================================================
//  Render into the back buffer
// =====================================================================
render: {
        lda pxHi                // the camera follows the kart half way
        cmp #$80
        ror
        sta camX
        // hill crest: rel = (CREST0 - z) & $7ff, cut line from a table
        lda #<CREST0
        sec
        sbc zLo
        sta tLo
        lda #>CREST0
        sbc zHi
        and #7
        asl
        asl
        asl
        asl
        sta tHi
        lda tLo
        lsr
        lsr
        lsr
        lsr
        ora tHi
        tax
        lda cutTab,x
        sta cutL
        lda frameCnt
        lsr
        lsr
        and #1
        sta anim
        jsr buildList
        jsr drawRoad
        jsr drawSlopes          // boundaries (the sprites need them)
        jsr drawSky
        inc hudCnt              // HUD: 2 renders (both buffers) out of 8
        lda hudCnt
        and #6
        bne !+
        jsr drawHud
!:
        jsr drawSprites
        jsr slopeRows
        rts
}

buildList: {
        ldx back
        lda d018Road,x
        sta scrBits
        lda listBaseTab,x
        tax
        ldy #0
fe:     lda fixLine,y
        sta Lline,x
        lda fix21,y
        sta L21,x
        lda fix22,y
        sta L22,x
        lda fix23,y
        sta L23,x
        lda fix18,y
        beq !+
        cmp #1
        beq !+
        ora scrBits
!:      sta L18,x
        // over a crest the far road takes the colour of the far ground
        cpy #FX_ROAD
        bne fx6
        lda cutL
        beq fnx
        jsr hideCols
        jmp fnx
fx6:    cpy #FX_ROAD+1
        bne fnx
        lda cutL
        cmp #8
        bcc fnx
        jsr hideCols
        inx                     // and the road shows again from the crest line
        ldy cutL
        lda lineRas,y
        sta Lline,x
        lda #0
        sta L18,x
        lda fix21+FX_ROAD+1
        sta L21,x
        lda fix22+FX_ROAD+1
        sta L22,x
        lda fix23+FX_ROAD+1
        sta L23,x
        ldy #FX_ROAD+1
fnx:    inx
        iny
        cpy #NFIX
        bne fe
        // stripes: bit 4 of D(l)+z flips at the first line where D(l) drops
        // to u = 16k-1-z, so each stripe edge is one table lookup
        lda #0
        sta tmp                 // charset switch entry not added yet
        ldy #FOGL
        jsr lineEntry
        lda #[round(KZ/[FOGL+1]) & $ff]
        clc
        adc zLo
        and #31
        sta tmp2
        lda #[round(KZ/[FOGL+1]) - 1]
        sec
        sbc tmp2
sLoop:  cmp #[round(KZ/NLINES)]
        bcc sEnd
        sta zx0
        tay
        lda firstLine,y
        tay
        jsr lineEntry
        lda zx0
        sec
        sbc #32
        jmp sLoop
sEnd:   lda tmp
        bne !+
        ldy #SWITCHL
        jsr swEntry
!:      lda #0
        sta Lline,x
        rts
}

hideCols: {
        lda farCol
        sta L21,x
        sta L22,x
        sta L23,x
        rts
}

// stripe entry for road line Y (adds the charset switch entry first when due)
lineEntry: {
        lda tmp
        bne add
        cpy #SWITCHL
        bcc add
        beq swEntry
        sty zx1
        ldy #SWITCHL
        jsr swEntry
        ldy zx1
add:    lda dLine,y
        clc
        adc zLo
        and #$20
        pha
        lda lineRas,y
        tay
        pla
        jmp addEntry
}
// entry at road line Y that also switches to the 3rd slope charset
swEntry: {
        inc tmp
        jsr lineEntry.add
        lda #[[SLOPECS2-$4000]/$800]<<1
        ora scrBits
        sta L18-1,x
        rts
}

// A = stripe bit, Y = raster line, X = list index (advanced)
addEntry: {
        sta prevBit
        tya
        sta Lline,x
        lda #0
        sta L18,x
        lda prevBit
        beq c0
        lda stCol+0
        sta L21,x
        lda stCol+1
        sta L22,x
        lda stCol+2
        sta L23,x
        inx
        rts
c0:     lda stCol+3
        sta L21,x
        lda stCol+4
        sta L22,x
        lda stCol+5
        sta L23,x
        inx
        rts
}

drawRoad: {
        ldx #0
rowLoop:
        stx rowI
        lda rowLo+12,x
        sta rowPtr
        lda rowHi+12,x
        clc
        adc backAdd
        sta rowPtr+1
        // curve shift (signed)
        lda cBaseLo,x
        sta ptrC
        lda cBaseHi,x
        sta ptrC+1
        lda curve
        clc
        adc #16
        tay
        lda (ptrC),y
        sta tmp
        // player shift (signed)
        lda pBaseLo,x
        sta ptrP
        lda pBaseHi,x
        sta ptrP+1
        lda camX
        cmp #$80
        ror
        clc
        adc #64
        tay
        lda (ptrP),y
        sta tmp2
        // centre = 80 + cs - ps
        lda tmp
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
        lda tmp2
        ldy #0
        ora #0
        bpl !+
        dey
!:      sty tmp
        lda cLo
        sec
        sbc tmp2
        sta cLo
        sta centerLo,x
        lda cHi
        sbc tmp
        sta cHi
        sta centerHi,x
        // same centre as last time this buffer was drawn? then the row is unchanged
        txa
        ora oBase
        tay
        sty oi
        lda cLo
        cmp oCLo,y
        bne changed
        lda cHi
        cmp oCHi,y
        bne changed
        jmp nextRow
changed:
        lda cLo
        sta oCLo,y
        lda cHi
        sta oCHi,y
        // fast path: whole road on screen, 8-bit maths and no clamping
        lda cHi
        bne slowEdges
        lda cLo
        sec
        sbc halfRoad,x
        bcc slowEdges
        sta eL1
        sbc rumble,x
        bcc slowEdges
        sta eL0
        lda cLo
        clc
        adc halfRoad,x
        bcs slowEdges
        sta eR0
        adc rumble,x
        bcs slowEdges
        cmp #161
        bcs slowEdges
        sta eR1
        jmp edgesDone
slowEdges:
        // L1 = c - half, L0 = L1 - rumble
        lda cLo
        sec
        sbc halfRoad,x
        sta eLo
        lda cHi
        sbc #0
        sta eHi
        clampTo(eL1)
        lda eLo
        sec
        sbc rumble,x
        sta eLo
        lda eHi
        sbc #0
        sta eHi
        clampTo(eL0)
        // R0 = c + half, R1 = R0 + rumble
        lda cLo
        clc
        adc halfRoad,x
        sta eLo
        lda cHi
        adc #0
        sta eHi
        clampTo(eR0)
        lda eLo
        clc
        adc rumble,x
        sta eLo
        lda eHi
        adc #0
        sta eHi
        clampTo(eR1)
edgesDone:
        // Spans, left to right. Only the cells that can differ from what this
        // buffer showed two frames ago are written (o* = old edges).
        // left grass: from min(oL0,L0) (cell aligned) to L0
        ldy oi
        lda oL0,y
        cmp eL0
        bcc !+
        lda eL0
!:      and #$fc
        sta zx0
        lda eL0
        sta zx1
        lda #$00
        sta pat
        jsr span
        // left rumble
        lda eL0
        sta zx0
        lda eL1
        sta zx1
        lda #$aa
        sta pat
        jsr span
        // road: cells inside both the old and the new road stay as they are
        ldy oi
        lda oL1,y
        cmp eL1
        bcs !+
        lda eL1
!:      clc
        adc #3
        and #$fc
        sta mL                  // roundup(max(oL1,L1))
        lda oR0,y
        cmp eR0
        bcc !+
        lda eR0
!:      and #$fc
        sta mR                  // rounddown(min(oR0,R0))
        lda #$55
        sta pat
        lda eL1
        sta zx0
        lda mL
        cmp mR
        bcs full
        sta zx1
        jsr span
        lda mR
        sta zx0
full:   lda eR0
        sta zx1
        jsr span
        // right rumble
        lda eR0
        sta zx0
        lda eR1
        sta zx1
        lda #$aa
        sta pat
        jsr span
        // right grass: R1 to roundup(max(oR1,R1))
        ldy oi
        lda oR1,y
        cmp eR1
        bcs !+
        lda eR1
!:      clc
        adc #3
        and #$fc
        sta zx1
        lda eR1
        sta zx0
        lda #$00
        sta pat
        jsr span
        // remember the edges for this buffer
        ldy oi
        lda eL0
        sta oL0,y
        lda eL1
        sta oL1,y
        lda eR0
        sta oR0,y
        lda eR1
        sta oR1,y
nextRow:
        ldx rowI
        inx
        cpx #1                  // only road row 0 (the horizon row) is flat
        beq !+
        jmp rowLoop
!:      rts
}

// ---------------------------------------------------------------------
//  Road rows 1-12 with slanted edges. The road edges are computed at the
//  14 row boundaries; inside a row they run in a straight line, drawn with
//  pre-built slope characters (4 steps of 2 raster lines per row).
//  Each edge (with its rumble strip) becomes a short run of cells from a
//  generated table: record = first cell (relative), count, char codes.
// ---------------------------------------------------------------------
drawSlopes: {
        // table pointers for this frame: centre = csT[curve] - ps[px] per boundary
        lda curve
        clc
        adc #16
        ldx #0
        stx ptrC+1
        .for (var i=0; i<4; i++) { asl; rol ptrC+1 }
        clc
        adc #<csT
        sta ptrC
        lda ptrC+1
        adc #>csT
        sta ptrC+1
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
        // boundaries 0..13 (unrolled; X = this buffer's offset)
        ldx oBase
        .for (var b=0; b<14; b++) {
            ldy #b
            lda (ptrC),y
            sec
            sbc (ptrP),y
            sta bCLo+b
            sta cLo
            lda #0
            sbc (ptrH),y
            sta bCHi+b
            ldy #0
            cmp oCBhi+b,x
            bne ch
            lda cLo
            cmp oCBlo+b,x
            beq same
ch:         lda cLo
            sta oCBlo+b,x
            lda bCHi+b
            sta oCBhi+b,x
            ldy #1
same:       sty bChg+b
            lda cLo
            sec
            sbc #round(64*bScale(b))
            sta bL1lo+b
            lda bCHi+b
            sbc #0
            sta bL1hi+b
            lda cLo
            clc
            adc #round(64*bScale(b))
            sta bR0lo+b
            lda bCHi+b
            adc #0
            sta bR0hi+b
        }

        rts
}

// the road edge rows, drawn last: they use the time the frame has left
slopeRows: {
        // rows near to far; when time runs out the rest waits a frame
        lda #0
        sta conn
        ldx #NROWS-1
rl:     stx rowI
        txa
        ora oBase
        tay
        lda bChg,x
        ora bChg+1,x
        ora rDirty,y
        bne want
        jmp next
want:   lda $d011               // lines 256-311 and 250-255: render just began
        bmi doRow
        lda $d012
        cmp #250
        bcs doRow
        cmp #SLOPEDL
        bcc doRow
defer:  lda #1
        sta rDirty,y
        // the first row that waits: the row below it was just drawn with the
        // new boundary between them, this one still shows the old one. Draw
        // that row again from the old boundary, so the edge has no corner
        lda conn
        bne dnext
        inc conn
        cpx #NROWS-1
        bcs dnext
        lda rbcLo,y
        sta bCLo+1,x
        sta cLo
        lda rbcHi,y
        sta bCHi+1,x
        lda cLo
        sec
        sbc halfB+1,x
        sta bL1lo+1,x
        lda bCHi+1,x
        sbc #0
        sta bL1hi+1,x
        lda cLo
        clc
        adc halfB+1,x
        sta bR0lo+1,x
        lda bCHi+1,x
        adc #0
        sta bR0hi+1,x
        inx
        stx rowI
        txa
        ora oBase
        tay
        lda #1                  // and draw it properly again next time
        sta conn2
        jmp doRow
dnext:  jmp next
doRow:  lda conn2
        sta rDirty,y
        lda #0
        sta conn2
        lda bCLo+1,x            // remember the bottom boundary as drawn
        sta rbcLo,y
        lda bCHi+1,x
        sta rbcHi,y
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
        // left edge: a = L1 - rumble, d = L1[r+1] - L1[r]
        lda bL1lo+1,x
        sec
        sbc bL1lo,x
        sta dd
        lda bL1lo,x
        sec
        sbc rowWT,x
        sta aLo
        lda bL1hi,x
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
        // right edge: a = R0, d = R0[r+1] - R0[r]
        ldx rowI
        lda bR0lo+1,x
        sec
        sbc bR0lo,x
        sta dd
        lda bR0lo,x
        sta aLo
        lda bR0hi,x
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
        // grass left of the edge: [oLs, nLs)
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

conn:        .byte 0
conn2:       .byte 0
// centre line character per row*4 + pixel: 1 pixel wide far, 2 nearer
.function clCodeOf(r, p) {
    .if (r < 3) .return $ff
    .if (rowBand(r) == 0) .return CL0 + p
    .return [rowBand(r) == 1 ? CL1 : CL2] + min(p, 2)
}
clCode:      .fill 13*4, clCodeOf(floor(i/4), mod(i, 4))

// One slanted edge. In: aLo/aHi (top position), dd (change over the row),
// Y = row*2+side. Draws its cells, out: ncs/nce = [first, end) clamped 0..40
.macro slopeEdge() {
        lda dd                  // clamp d into the range this row was built for
        eor #$80
        cmp dLoB,y
        bcs !+
        lda dLoB,y
!:      cmp dHiB,y
        bcc !+
        lda dHiB,y
!:      sec
        sbc dLoB,y
        asl
        asl
        sta tmp
        lda aLo
        and #3
        ora tmp
        asl
        sta tmp                 // 2 * ((d-lo)*4 + (a&3))
        lda subL,y
        sta pL
        lda subH,y
        sta pL+1
        ldy tmp
        lda (pL),y
        sta recP
        iny
        lda (pL),y
        sta recP+1
        lda aHi                 // a >> 2 (a is -256..511)
        and #3
        tax
        lda aLo
        lsr
        lsr
        ora hiBits,x
        ldy #0
        clc
        adc (recP),y            // + first cell
        sta ncs
        tax
        iny
        clc
        adc (recP),y            // + number of cells
        sta nce
        cmp #41
        bcs slow
        cpx #40
        bcs slow
fast:   iny                     // all cells on screen
        lda (recP),y
smcF:   sta $ffff,x
        inx
        cpx nce
        bne fast
        jmp done
slow:   lda (recP),y            // partly off screen (rare): clip per cell
        sta cnt
        sty tmp
sl:     inc tmp
        ldy tmp
        lda (recP),y
        cpx #40
        bcs sk
        stx tmp2
        ldy tmp2
        sta (rowPtr),y
sk:     inx
        dec cnt
        bne sl
        lda ncs
        bpl !+
        lda #0
!:      cmp #41
        bcc !+
        lda #40
!:      sta ncs
        lda nce
        bpl !+
        lda #0
!:      cmp #41
        bcc !+
        lda #40
!:      sta nce
done:
}
// eLo/eHi (signed) clamped to 0..160 -> dest (inline version)
.macro clampTo(dest) {
        lda eHi
        bmi lowV
        bne highV
        lda eLo
        cmp #161
        bcc ok
highV:  lda #160
        bne ok
lowV:   lda #0
ok:     sta dest
}

// eLo/eHi (signed) -> A clamped to 0..160
clamp: {
        lda eHi
        bmi lowV
        bne highV
        lda eLo
        cmp #161
        bcs highV
        rts
lowV:   lda #0
        rts
highV:  lda #160
        rts
}

// fill pixels [zx0, zx1) of the row with pattern 'pat'
span: {
        lda zx0
        cmp zx1
        bcs done
        and #3
        tax
        lda zx0
        lsr
        lsr
        tay
        lda (rowPtr),y
        and invMask,x
        sta tmp
        lda pat
        and startMask,x
        ora tmp
        sta (rowPtr),y
        lda zx1
        sec
        sbc #1
        lsr
        lsr
        sta tmp
        cpy tmp
        bcs done
        lda pat
!:      iny
        sta (rowPtr),y
        cpy tmp
        bne !-
done:   rts
}

drawSky: {
        // fine scroll per layer into this buffer's fixed list entries:
        // p = (T >> 5) pixels, coarse = (T >> 8) & 63, per layer:
        //   mountains T = S>>1 + px      (p = S/64 + px/32)
        //   mesas     T = S    + px*4    (p = S/32 + px/8)
        //   dunes     T = S<<2 + px*16   (p = S/8  + px/2)
        // the kart's sideways position shifts the near layers more than
        // the far ones, so steering shows parallax on straights too
        ldx back
        lda camX
        sta latLo
        ldy #0
        ora #0
        bpl !+
        dey
!:      sty latHi
        ldy listBaseTab,x
        // mountains
        lda skyHi
        lsr
        sta tHi
        lda skyLo
        ror
        clc
        adc latLo
        sta tLo
        lda tHi
        adc latHi
        sta tHi
        jsr fineV
        sta L16+FX_FAR,y
        lda tHi
        and #63
        sta cFar
        // mesas
        asl latLo
        rol latHi
        asl latLo
        rol latHi
        lda skyLo
        clc
        adc latLo
        sta tLo
        lda skyHi
        adc latHi
        sta tHi
        jsr fineV
        sta L16+FX_MID,y
        lda tHi
        and #63
        sta cMid
        // dunes
        asl latLo
        rol latHi
        asl latLo
        rol latHi
        lda skyLo
        asl
        sta tLo
        lda skyHi
        rol
        asl tLo
        rol
        sta tHi
        lda tLo
        clc
        adc latLo
        sta tLo
        lda tHi
        adc latHi
        sta tHi
        jsr fineV
        sta L16+FX_NEAR,y
        lda tHi
        and #63
        sta cNear
        lda #0                  // the stars stand still (drawn once per buffer)
        sta cStar
        lda #$18
        sta L16+FX_ROAD,y
        lda #$18
        sta starV,x
        // coarse: copy a layer only when its char position changed
        txa
        asl
        asl
        tay                     // layLast index: back*4
        lda cNear
        cmp layLast+0,y
        beq !+
        sta layLast+0,y
        tax
        jsr copyNear
!:      lda cMid
        cmp layLast+1,y
        beq !+
        sta layLast+1,y
        tax
        jsr copyMid
!:      lda cFar
        cmp layLast+2,y
        beq !+
        sta layLast+2,y
        tax
        jsr copyFar
!:      lda cStar
        cmp layLast+3,y
        beq !+
        sta layLast+3,y
        tax
        jsr copyStars
!:      rts

fineV:  lda tLo                 // $d016 = multicolour, 40 columns, 7 - (p & 7)
        lsr
        lsr
        lsr
        lsr
        lsr
        eor #7
        ora #$18
        rts
}

// X = first map column; draws into the back screen (Y is kept)
copyNear: {
        lda back
        beq !+
        jmp s1
!:      copyRow(SCREEN0+11*40, skyMap+3*128)
        rts
s1:     copyRow(SCREEN1+11*40, skyMap+3*128)
        rts
}
copyMid: {
        lda back
        beq !+
        jmp s1
!:      copyRow(SCREEN0+10*40, skyMap+2*128)
        rts
s1:     copyRow(SCREEN1+10*40, skyMap+2*128)
        rts
}
copyFar: {
        lda back
        beq !+
        jmp s1
!:      copyRow(SCREEN0+8*40, skyMap)
        copyRow(SCREEN0+9*40, skyMap+128)
        rts
s1:     copyRow(SCREEN1+8*40, skyMap)
        copyRow(SCREEN1+9*40, skyMap+128)
        rts
}
copyStars: {
        sty tmp2
        stx tmp
        lda #<[SCREEN0+2*40]
        sta dst
        lda #>[SCREEN0+2*40]
        clc
        adc backAdd
        sta dst+1
        ldy #0
cl:     tya
        clc
        adc tmp
        tax
        .for (var r=0; r<6; r++) {
            lda starMap+r*128,x
            .if (r > 0) {
                pha
                tya
                clc
                adc #40
                tay
                pla
            }
            sta (dst),y
        }
        tya
        sec
        sbc #199
        tay
        cpy #40
        bne cl
        ldy tmp2
        rts
}

.macro copyRow(screen, map) {
        .for (var c=0; c<40; c++) {
            lda map+c,x
            sta screen+c
        }
}

drawHud: {
        lda #<SCREEN0
        sta dst
        lda #>SCREEN0
        clc
        adc backAdd
        sta dst+1
        // lap
        lda lap
        cmp #3
        bcc !+
        lda #2
!:      clc
        adc #$31
        ldy #5
        sta (dst),y
        // position = 1 + racers ahead
        lda #$31
        sta numV
        // player progress = lap<<13 + z + CAMOFS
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
!:      ldx #2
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
ahead:  inc numV
behind: dex
        bpl pl
        lda numV
        ldy #13
        sta (dst),y
        // speed = spdHi*32 + spdLo/8
        lda spdLo
        lsr
        lsr
        lsr
        sta tmp
        lda spdHi
        asl
        asl
        asl
        asl
        asl
        ora tmp
        ldx #0
h:      cmp #100
        bcc hd
        sbc #100
        inx
        jmp h
hd:     sta tmp
        txa
        ora #$30
        ldy #23
        sta (dst),y
        lda tmp
        ldx #0
t:      cmp #10
        bcc td
        sbc #10
        inx
        jmp t
td:     ora #$30
        ldy #25
        sta (dst),y
        txa
        ora #$30
        dey
        sta (dst),y
#if DEBUG
        // row 1, cols 34-39: D of opponent 0 and its z hi (hex)
        lda oDh
        ldy #40+34
        jsr putHex
        lda oDl
        ldy #40+36
        jsr putHex
        lda zHi
        ldy #40+38
        jsr putHex
#endif
        // score (row 1, cols 30-33) and the energy cells still to take
        lda score+1
        lsr
        lsr
        lsr
        lsr
        ora #$30
        ldy #40+30
        sta (dst),y
        lda score+1
        and #15
        ora #$30
        iny
        sta (dst),y
        lda score
        lsr
        lsr
        lsr
        lsr
        ora #$30
        iny
        sta (dst),y
        lda score
        and #15
        ora #$30
        iny
        sta (dst),y
        ldx #0
        ldy #40+36
!:      lda #$2a                // "*" still to take, "-" taken
        cpx cellNext
        bcs hs
        lda #$2d
hs:     sta (dst),y
        iny
        inx
        cpx #3
        bne !-
        // AUTO / JOY
        ldx manual
        lda modeTxtIdx,x
        tax
        ldy #35
!:      lda modeTxt,x
        sta (dst),y
        inx
        iny
        cpy #39
        bne !-
        // time left: green after a gate, red below 10 s, UP at the end
        lda overT
        beq !+
        lda #$15                // "U"
        ldy #32
        sta (dst),y
        lda #$10                // "P"
        iny
        sta (dst),y
        lda frameCnt
        and #8
        beq tRed
        lda #1
        jmp tCol
!:      lda timeS
        lsr
        lsr
        lsr
        lsr
        ora #$30
        ldy #32
        sta (dst),y
        lda timeS
        and #15
        ora #$30
        iny
        sta (dst),y
        lda gateFl
        beq !+
        lda #13
        jmp tCol
!:      lda timeS
        cmp #$10
        bcs tWhite
tRed:   lda #2
        jmp tCol
tWhite: lda #1
tCol:   sta $d800+27
        sta $d800+28
        sta $d800+29
        sta $d800+30
        sta $d800+32
        sta $d800+33
        rts
}

// the player's pose follows the sideways velocity: hard left, left,
// straight, right, hard right; returns X = pose*2 + frame for pPtrL/pPtrR
pTurn: {
        lda pvLo
        sta pTmp
        lda pvHi
        ldx #5
!:      cmp #$80
        ror
        ror pTmp
        dex
        bne !-
        ldx #2
        lda pTmp                // v/32: -14..14
        bmi neg
        cmp #3
        bcc set
        inx
        cmp #9
        bcc set
        inx
        bne set
neg:    cmp #$fe
        bcs set
        dex
        cmp #$f8
        bcs set
        dex
set:    lda pWait
        beq !+
        dec pWait
        jmp show
!:      cpx pCur
        beq show
        lda #4
        sta pWait
        bcs !+
        dec pCur
        jmp show
!:      inc pCur
show:   lda pCur
        asl
        ora anim
        tax
        rts
}
// per pose*2 + frame; the turned poses have no tread frame
pPtrL:  .byte sp(PBUF), sp(PBUF), sp($5a40), sp($5a40), sp($5800), sp($59c0), sp($5b40), sp($5b40), sp(PBUF+128), sp(PBUF+128)
pPtrR:  .byte sp(PBUF+64), sp(PBUF+64), sp($5a80), sp($5a80), sp($5840), sp($5a00), sp(OPPTURN2), sp(OPPTURN2), sp(PBUF+192), sp(PBUF+192)
// opponent sprite pointers per pose*10 + frame*5 + size; R = EMPTYPTR when one sprite
.function sp(a) { .return [a-$4000]/64 }
oPtrL:  .byte sp($5800), sp($5880), sp($5900), sp($5940), sp($5980)
        .byte sp($59c0), sp($5880), sp($5900), sp($5940), sp($5980)
        .byte sp($5a40), sp($5ac0), sp($5900), sp($5940), sp($5980)
        .byte sp($5a40), sp($5ac0), sp($5900), sp($5940), sp($5980)
        .byte sp($5b40), sp(OPPTURN2+64), sp($5900), sp($5940), sp($5980)
        .byte sp($5b40), sp(OPPTURN2+64), sp($5900), sp($5940), sp($5980)
oPtrR:  .byte sp($5840), sp($58c0), EMPTYPTR, EMPTYPTR, EMPTYPTR
        .byte sp($5a00), sp($58c0), EMPTYPTR, EMPTYPTR, EMPTYPTR
        .byte sp($5a80), sp($5b00), EMPTYPTR, EMPTYPTR, EMPTYPTR
        .byte sp($5a80), sp($5b00), EMPTYPTR, EMPTYPTR, EMPTYPTR
        .byte sp(OPPTURN2), sp(OPPTURN2+128), EMPTYPTR, EMPTYPTR, EMPTYPTR
        .byte sp(OPPTURN2), sp(OPPTURN2+128), EMPTYPTR, EMPTYPTR, EMPTYPTR

drawSprites: {
        // sprite pointer area of the back screen
        lda #<[SCREEN0+$3f8]
        sta dst
        lda #>[SCREEN0+$3f8]
        clc
        adc backAdd
        sta dst+1
        // the kart on screen: x = 160 + (px - camX) * 2, it shakes after a crash
        lda pxHi
        sec
        sbc camX
        asl
        sta kOff
        ldy #0
        ora #0
        bpl !+
        dey
!:      clc
        adc #160
        sta kxLo
        tya
        adc #0
        sta kxHi
        lda crashT
        beq !+
        and #2
        asl
        asl
        sec
        sbc #4
        clc
        adc kxLo
        sta kxLo
!:      ldx shBase
        lda kxLo
        sta shadow+0,x
        clc
        adc #24
        sta shadow+2,x
        lda #0
        adc kxHi
        sta tmp                 // msb of the right half
        lda kxHi
        sta msb                 // bit 0: left half
        lda tmp
        beq !+
        lda msb
        ora #2
        sta msb
!:      lda frameCnt            // a slow hover bob; up in a jump or a hop
        lsr
        lsr
        lsr
        and #1
        eor #KARTY
        sec
        ldy jumpT
        sbc jumpH,y
        ldy hopT
        sbc hopH,y
        sta shadow+1,x
        sta shadow+3,x
        ldy myCol               // own colour; red flashes after a crash, white in a boost
        lda crashT
        and #4
        beq !+
        ldy #2
!:      lda boostT
        and #4
        beq !+
        ldy #1
!:      tya
        sta shadow+20,x
        sta shadow+21,x
        jsr pTurn
        lda pPtrL,x
        ldy #0
        sta (dst),y
        lda pPtrR,x
        iny
        sta (dst),y
        lda #3
        sta ena
        lda #0
        sta expo
        // opponents nearest first: drawObjects puts them on the multiplexer
        lda #0
        sta order
        lda #1
        sta order+1
        lda #2
        sta order+2
        jsr sort2
        jsr sort1
        jsr sort2
        jsr oppLines
        lda #0
        sta oppNext
        jsr drawObjects
        ldx shBase
        lda msb
        sta shadow+16,x
        lda ena
        sta shadow+17,x
        lda expo
        sta shadow+18,x
        rts
}

// road line of each opponent's bottom, $ff = not visible
oppLines: {
        ldx #2
ol:     lda #$ff
        sta oLnT,x
        lda oDh,x
        cmp #2
        bcs nx
        cmp #0
        bne !+
        lda oDl,x
        cmp #78
        bcc nx
!:      lda oDh,x
        lsr
        lda oDl,x
        ror
        tay
        lda lineFromD,y
        cmp cutL
        bcc nx
        sta oLnT,x
nx:     dex
        bpl ol
        rts
}
oLnT:        .fill 3, $ff

// ---------------------------------------------------------------------
//  Opponents nearer than the track step at dLo/dHi become multiplexer
//  uses (nearest first, as the objects): a kart is one or two sprites.
//  Called by drawObjects at every step.
// ---------------------------------------------------------------------
oppBefore: {
again:  lda nUse
        cmp #6
        bcc !+
        rts
!:      ldy oppNext
        cpy #3
        bcc !+
        rts
!:      ldx order,y
        lda oDh,x               // not nearer than this step: later
        cmp dHi
        bcc near
        beq !+
        rts
!:      lda oDl,x
        cmp dLo
        bcc near
        rts
near:   inc oppNext
        stx oIdx
        lda oDh,x               // visible from D 78 to 511
        cmp #2
        bcs again
        cmp #0
        bne !+
        lda oDl,x
        cmp #78
        bcc again
!:      lda oDh,x
        lsr
        lda oDl,x
        ror
        tay
        lda lineFromD,y
        cmp #$ff
        beq again
        cmp cutL                // beyond a hill crest
        bcc again
        sta oLine
        // x: road centre at the nearest row boundary + the opponent's offset
        lsr
        lsr
        lsr
        tay
        lda pBaseLo,y
        sta ptrP
        lda pBaseHi,y
        sta ptrP+1
        lda oLine
        clc
        adc #4
        lsr
        lsr
        lsr
        tay
        lda bCLo,y
        sta oHxLo
        lda bCHi,y
        sta oHxHi
        ldx oIdx
        lda oOx,x
        cmp #$80
        ror
        clc
        adc #64
        tay
        lda (ptrP),y
        ldy #0
        ora #0
        bpl !+
        dey
!:      clc
        adc oHxLo
        sta oHxLo
        tya
        adc oHxHi
        sta oHxHi
        // left sprite x = 2*centre + 24 - half width
        asl oHxLo
        rol oHxHi
        ldy oLine
        ldx kSize,y
        lda oHxLo
        clc
        adc #24
        sta oHxLo
        bcc !+
        inc oHxHi
!:      lda oHxLo
        sec
        sbc kHalfW,x
        sta oHxLo
        lda oHxHi
        sbc #0
        sta oHxHi
        bmi skip                // off the left edge
        cmp #2
        bcs skip
        cmp #1
        bne !+
        lda oHxLo
        cmp #[344-256]
        bcs skip
!:      // a slot where it fits above the nearer uses
        lda oLine
        clc
        adc #HORIZON
        sta oBot
        sec
        sbc #21
        sta oTop
        lda oBot
        clc
        adc #MUXGAP
        bcc !+
        lda #$ff
!:      cmp sTop0
        beq f0
        bcc f0
        cmp sTop1
        beq f1
        bcc f1
skip:   jmp again
f0:     lda oTop
        sta sTop0
        lda #0
        jmp rec
f1:     lda oTop
        sta sTop1
        lda #4
rec:    pha
        lda nUse
        ora uBase
        sta uw
        tay
        pla
        sta uSlot,y
        lsr
        lsr
        tax
        stx tmp                 // slot 0/1
        lda slotKeep,x
        sta uKeep,y
        lda oTop
        sta uY,y
        lda oBot
        sta uBot,y
        lda #0
        sta uExp,y
        sta tmp2                // msb bits
        lda oHxHi
        beq !+
        lda slotMsbL,x
        sta tmp2
!:      lda oHxLo
        sta uXL,y
        clc
        adc #24
        sta uXR,y
        lda oHxHi
        adc #0
        beq !+
        lda slotMsbR,x
        ora tmp2
        sta tmp2
!:      lda tmp2
        sta uMsb,y
        ldx oIdx
        lda oCol,x
        sta uCL,y
        sta uCR,y
        // pose from the screen position: on the left we see its right side
        ldx #0
        lda oHxHi
        bne opL
        lda oHxLo
        cmp #120
        bcs !+
        ldx #20
        bne opD
!:      cmp #200
        bcc opD
opL:    ldx #10
opD:    stx oPose
        ldx oLine
        lda kSize,x
        sta tmp2
        lda anim
        beq !+
        lda #5
!:      clc
        adc tmp2
        adc oPose
        tax
        lda oPtrL,x
        sta uPL,y
        lda oPtrR,x
        sta uPR,y
used:   inc nUse
        jmp again
done:   rts
}


// =====================================================================
//  Roadside objects: the nearest object pairs go on sprites 4-7 (two
//  "slots" of a left and a right sprite). A slot is reused further down
//  the screen by a raster event (sprite multiplexer). Nearest first, so
//  when there is no room the far objects are dropped.
// =====================================================================


drawObjects: {
        lda #$ff
        sta sTop0
        sta sTop1
        lda #0
        sta nUse
        sta e0n
        sta e1n
        // first step at D >= 78: s0 = (z+109)>>6, D0 = s0*64+32-z
        lda zLo
        clc
        adc #109
        sta tLo
        lda zHi
        adc #0
        sta tHi
        lda tLo
        and #$c0
        clc
        adc #32
        sec
        sbc zLo
        sta dLo
        lda #0
        sta dHi
        lda tLo
        asl
        rol tHi
        asl
        rol tHi
        lda tHi
        and #127
        sta objS
        lda #8                  // steps ahead (further objects are dots at the horizon)
        sta kStep
        // in the air: the kart's shadow on the ground is the nearest use
        lda jumpT
        bne !+
        jmp step
!:      ldy uBase               // nUse = 0, so this is use 0
        lda #0
        sta uSlot,y
        sta uMsb,y
        sta uCL,y
        lda slotKeep
        sta uKeep,y
        lda slotBits
        sta uExp,y
        lda #[HORIZON+100-8]
        sta uY,y
        sta sTop0
        lda #[HORIZON+100]
        sta uBot,y
        lda kxLo
        sta uXL,y
        sta uXR,y
        lda kxHi
        beq !+
        lda slotMsbL
        sta uMsb,y
!:
        lda #SHADOWPTR
        sta uPL,y
        lda #EMPTYPTR
        sta uPR,y
        inc nUse
step:
        jsr oppBefore           // opponents nearer than this step first
        lda nUse
        cmp #6
        bcc !+
        jmp emit
!:      ldx objS
        lda objT,x
        bne !+
        jmp nextStep
!:      sta curT
        and #15
        cmp #7
        bcc !+
        cmp #12
        beq !+
        lda cellGot,x           // energy cell already taken (by this C64's kart)
        and kBit
        beq !+
        jmp nextStep
!:      // road line from the distance
        lda dHi
        cmp #2
        bcs far
        lsr
        lda dLo
        ror
        tay
        lda lineFromD,y
        jmp gotL
far:    cmp #4
        bcc !+
        jmp emit
!:      lsr
        lda dLo
        ror
        lsr
        tay
        lda lineFromD4,y
gotL:   cmp #$ff
        bne !+
        jmp nextStep
!:      sta line
        cmp cutL
        bcs !+
        jmp emit                // beyond the hill crest: this one and all farther hidden
!:      tay
        clc
        adc #HORIZON
        sta bot
        sec
        sbc objH,y
        sta top
        // a slot where this pair fits above the nearer ones
        lda bot
        clc
        adc #MUXGAP
        bcc !+
        lda #$ff
!:      cmp sTop0
        beq fit0
        bcc fit0
        cmp sTop1
        beq fit1
        bcc fit1
        jmp nextStep
fit0:   lda top
        sta sTop0
        lda #0
        jmp rec
fit1:   // slot 1 only when it leaves room for the next opponent above
        ldy oppNext
f1n:    cpy #3
        bcs f1ok
        ldx order,y
        lda oLnT,x
        cmp #$ff
        bne !+
        iny
        jmp f1n
!:      clc
        adc #HORIZON+MUXGAP
        cmp top
        beq f1ok
        bcc f1ok
        jmp nextStep
f1ok:   lda top
        sta sTop1
        lda #4
rec:    pha
        lda nUse
        ora uBase
        sta uw
        tay
        pla
        sta uSlot,y
        lsr
        lsr
        tax                     // slot 0/1
        stx tmp
        lda slotKeep,x
        sta uKeep,y
        lda top
        sta uY,y
        lda bot
        sta uBot,y
        ldx line
        lda objExp,x
        beq !+
        ldx tmp
        lda slotBits,x
!:      sta uExp,y
        lda #0
        sta tmp2                // msb bits
        // screen x: base = 2*centre + 24 - halfW, left/right = base -/+ 2*shift
        ldy line
        ldx objB,y
        lda bCLo,x
        asl
        sta hxLo
        lda bCHi,x
        rol
        sta hxHi
        lda hxLo
        clc
        adc objAdd,y
        sta hxLo
        bcc !+
        inc hxHi
!:      // left object
        lda curT
        and #15
        beq noL
        tax
        cpx #7
        bcc !+
        cpx #12
        beq !+
        jmp cellX
!:
        lda hxLo
        sec
        sbc objPs2,y
        sta tLo
        lda hxHi
        sbc #0
lChk:   bmi noL
        bne lHi
        ldy uw
        lda tLo
        sta uXL,y
        jmp lOk
lHi:    cmp #1
        bne noL
        lda tLo
        cmp #[344-256]
        bcs noL
        ldy uw
        sta uXL,y
        ldx tmp
        lda slotMsbL,x
        sta tmp2
        lda curT
        and #15
        tax
lOk:    lda objCol,x
        sta uCL,y
        lda objPtrB,x
        ldx line
        clc
        adc objFrame,x
        sta uPL,y
        jmp right
noL:    ldy uw
        lda #EMPTYPTR
        sta uPL,y
right:  lda curT
        and #15
        cmp #7
        bcc !+
        cmp #12
        bne noR                 // a cell: the high nibble is its lane
!:
        lda curT
        lsr
        lsr
        lsr
        lsr
        beq noR
        tax
        ldy line
        lda hxLo
        clc
        adc objPs2,y
        sta tLo
        lda hxHi
        adc #0
        bne rHi
        ldy uw
        lda tLo
        sta uXR,y
        jmp rOk
rHi:    cmp #1
        bne noR
        lda tLo
        cmp #[344-256]
        bcs noR
        ldy uw
        sta uXR,y
        ldx tmp
        lda slotMsbR,x
        ora tmp2
        sta tmp2
        lda curT
        lsr
        lsr
        lsr
        lsr
        tax
rOk:    lda objCol,x
        sta uCR,y
        lda objPtrB,x
        ldx line
        clc
        adc objFrame,x
        sta uPR,y
        jmp used
noR:    ldy uw
        lda #EMPTYPTR
        sta uPR,y
        jmp used
        // energy cell: x = base + (lane-1) * lane width
cellX:  lda curT
        lsr
        lsr
        lsr
        lsr
        beq c0
        cmp #1
        beq c1
        lda hxLo
        clc
        adc cellPs2,y
        sta tLo
        lda hxHi
        adc #0
        jmp lChk
c1:     lda hxLo
        sta tLo
        lda hxHi
        jmp lChk
c0:     lda hxLo
        sec
        sbc cellPs2,y
        sta tLo
        lda hxHi
        sbc #0
        jmp lChk
used:   lda tmp2
        sta uMsb,y
        inc nUse
        lda nUse
        cmp #6
        beq emit
nextStep:
        lda dLo
        clc
        adc #64
        sta dLo
        bcc !+
        inc dHi
!:      lda objS
        clc
        adc #1
        and #127
        sta objS
        dec kStep
        beq emit
        jmp step

        // --- far to near: the first use of a slot goes into the shadow
        // registers, every next one becomes a reload event below the last
emit:   lda #$ff
        sta sTop0               // now: bottom of the last use per slot
        sta sTop1
        ldx nUse
        bne em
        jmp merge
em:     dex
        stx kStep
        txa
        ora uBase
        tay
        lda uSlot,y
        bne sl1
        lda sTop0
        cmp #$ff
        beq first
        clc
        adc #2
        ldx e0n
        sta e0R,x
        tya
        sta e0U,x
        inc e0n
        jmp emNext
sl1:    lda sTop1
        cmp #$ff
        beq first
        clc
        adc #2
        ldx e1n
        sta e1R,x
        tya
        sta e1U,x
        inc e1n
        jmp emNext
first:  // shadow: x/y at shadow+8+slot, colours +24+slot/2, pointers +28+slot/2
        lda uSlot,y
        clc
        adc shBase
        tax
        lda uXL,y
        sta shadow+8,x
        lda uXR,y
        sta shadow+10,x
        lda uY,y
        sta shadow+9,x
        sta shadow+11,x
        lda uSlot,y
        lsr
        clc
        adc shBase
        tax
        lda uCL,y
        sta shadow+24,x
        lda uCR,y
        sta shadow+25,x
        lda uPL,y
        sta shadow+28,x
        lda uPR,y
        sta shadow+29,x
        lda msb
        ora uMsb,y
        sta msb
        lda expo
        ora uExp,y
        sta expo
        lda uKeep,y
        eor #$ff
        ora ena
        sta ena
emNext: lda uSlot,y
        bne !+
        lda uBot,y
        sta sTop0
        jmp emL
!:      lda uBot,y
        sta sTop1
emL:    ldx kStep
        beq merge
        jmp em

        // --- merge the two sorted event lists into evLine/evUse
merge:  lda uBase
        sta uw
        ldx #0
        ldy #0
mg:     cpx e0n
        bcs take1
        cpy e1n
        bcs take0
        lda e0R,x
        cmp e1R,y
        bcc take0
        beq take0
take1:  cpy e1n
        bcs mdone
        lda e1R,y
        sta tmp
        lda e1U,y
        iny
        jmp put
take0:  lda e0R,x
        sta tmp
        lda e0U,x
        inx
put:    sta curT
        stx kStep
        ldx uw
        lda tmp
        sta evLine,x
        lda curT
        sta evUse,x
        inc uw
        ldx kStep
        jmp mg
mdone:  ldx uw
        lda #$ff
        sta evLine,x
        rts
}

slotKeep:    .byte $cf, $3f
slotBits:    .byte $30, $c0
slotMsbL:    .byte $10, $40
slotMsbR:    .byte $20, $80

#if DEBUG
putHex: {
        pha
        lsr
        lsr
        lsr
        lsr
        tax
        lda hexDigits,x
        sta (dst),y
        iny
        pla
        and #15
        tax
        lda hexDigits,x
        sta (dst),y
        rts
}
hexDigits: .text "0123456789ABCDEF"
#endif

// compare/swap order[0],order[1] and order[1],order[2]
sort1: {
        ldy #0
        jmp sortAt
}
sort2: {
        ldy #1
        jmp sortAt
}
sortAt: {
        ldx order,y
        lda oDh,x
        sta tHi
        lda oDl,x
        sta tLo
        ldx order+1,y
        lda oDh,x
        cmp tHi
        bcc swap
        bne ok
        lda oDl,x
        cmp tLo
        bcs ok
swap:   lda order,y
        pha
        lda order+1,y
        sta order,y
        pla
        sta order+1,y
ok:     rts
}

// =====================================================================
//  Tables
// =====================================================================
backAddTab:  .byte 0, [SCREEN1-SCREEN0]>>8
shBaseTab:   .byte 0, 32
oBaseTab:    .byte 0, 16
uBaseTab:    .byte 0, 8
listBaseTab: .byte 0, 64
d018Road:    .byte [[SCREEN0-$4000]/$400]<<4, [[SCREEN1-$4000]/$400]<<4
d018Hud:     .byte [[[SCREEN0-$4000]/$400]<<4] | 2, [[[SCREEN1-$4000]/$400]<<4] | 2
startMask:   .byte $ff, $3f, $0f, $03
invMask:     .byte $00, $c0, $f0, $fc
bitTab:      .byte 1, 2, 4, 8, 16, 32, 64, 128

// fixed colour-list entries: sky gradient + fog at the horizon
// (the last two only switch to the 1st/2nd slope charset at the end of
//  the last line of road rows 0 and 4)
// 1 in fix18 = a "late" entry: $d016 and the colours at the end of the line,
// for the next char row (parallax strips and the road)
// (the mountains' scroll is set in star row 7, which has no stars)
fixLine:     .byte 92, 108, 124, 130, 138, HORIZON-2, HORIZON+7, HORIZON+39
fix21:       .byte 6, 4, 10, 11, 9, 8, 8, 8
fix22:       .byte 11, 11, 11, 11, 11, 12, 12, 12
fix23:       .byte 9, 9, 9, 8, 8, 10, 10, 10
fix18:       .byte 0, 1, 0, 1, 1, 1, [[SLOPECS0-$4000]/$800]<<1, [[SLOPECS1-$4000]/$800]<<1

rowLo:       .fill 25, <[SCREEN0+i*40]
rowHi:       .fill 25, >[SCREEN0+i*40]

// opponents: ZEK-9, VARA, GLORB
// per kart: grid (camera z, x), the computer's speed, colour, cell bit
gridCam:     .byte 0, 60, 120, 170
gridX:       .byte 0, [-30 & $ff], 26, [-6 & $ff]
aiSpL:       .byte $20, $30, $60, $90
aiSpH:       .byte 4, 4, 4, 4
kColT:       .byte 14, 13, 4, 3
bitT:        .byte 1, 2, 4, 8
trkFast:     .byte 0, 32, 64, 64, 80    // per track: the computer's karts a little faster
oppStartZ:   .byte CAMOFS+60, CAMOFS+120, CAMOFS+170
oppSpL:      .byte $30, $60, $90
oppSpH:      .byte 4, 4, 4
oppOx:       .byte [-30 & $ff], 26, [-6 & $ff]
oppColor:    .byte 13, 4, 3

.encoding "screencode_upper"
modeTxtIdx:  .byte 0, 4
modeTxt:     .text "AUTOJOY "
hudText:     .text " LAP 1/3 POS 4/4 SPEED 000 TIME 30 AUTO "
             .text " NOVA ZEK-9 VARA GLORB  SCORE 00000 *** "
hudColor:    .fill 40, 1
             .fill 6, 14
             .fill 6, 13
             .fill 5, 4
             .fill 7, 3
             .fill 12, 1
             .byte 10, 3, 13, 1
laneX:       .byte [-32 & $ff], 0, 32
rockAvoid:   .byte 4, [-36 & $ff], [-4 & $ff]

// ---------------------------------------------------------------------
//  Generated tables (perspective)
// ---------------------------------------------------------------------
.function rowScale(i) { .return [i*8+4+1]/NLINES }
.function lineScale(l) { .return [l+1]/NLINES }

halfRoad:    .fill NROWS, round(64*rowScale(i))
rumble:      .fill NROWS, max(1, round(6*rowScale(i)))
cBaseLo:     .fill NROWS, <[curveShift+i*64]
cBaseHi:     .fill NROWS, >[curveShift+i*64]
pBaseLo:     .fill NROWS, <[pShift+i*128]
pBaseHi:     .fill NROWS, >[pShift+i*128]
zlo:         .fill NLINES, round(KZ/[i+1]) & $ff
dLine:       .fill NLINES, round(KZ/[i+1]) & $ff
.function lineR(l) { .if (((HORIZON+l) & 7) == 3) .return HORIZON+l+1
    .return HORIZON+l }
lineRas:     .fill NLINES, lineR(i)
.function firstL(v) {
    .for (var l=FOGL; l<NLINES; l++) .if ((round(KZ/[l+1]) & $ff) <= v) .return l
    .return NLINES-1
}
firstLine:   .fill 256, firstL(i)

// distance (D/2) -> road line, $ff = not visible
lineFromD:
.for (var i=0; i<256; i++) {
    .var d = i*2+1
    .var l = round(KZ/d) - 1
    .if (d < 78 || l > NLINES-1 || l < 8) {
        .byte $ff
    } else {
        .byte l
    }
}

// kart size per road line: 0 = full (48 px, two sprites) ... 4 = smallest
.var kScales = List().add(1.0, 0.75, 0.5, 0.35, 0.22).lock()
.function kSizeOf(l) {
    .var eff = lineScale(l)
    .var best = 0
    .var bestErr = 99
    .for (var k=0; k<kScales.size(); k++) {
        .if (abs(kScales.get(k)-eff) < bestErr) {
            .eval bestErr = abs(kScales.get(k)-eff)
            .eval best = k
        }
    }
    .return best
}
kSize:       .fill NLINES, kSizeOf(i)
kHalfW:      .byte 24, 24, 12, 12, 12
kOffL:       .byte 0, 2, 4, 5, 6           // sprite of the left half (or the only one)
kOffR:       .byte 1, 3, $ff, $ff, $ff     // right half, $ff = none

// distance (D in 512..1023, step 4) -> road line, $ff = not visible
lineFromD4:
.for (var i=0; i<128; i++) {
    .var d = 512+i*4+2
    .var l = round(KZ/d) - 1
    .if (l < 8) {
        .byte $ff
    } else {
        .byte l
    }
}

// roadside objects: 4 pre-scaled frames, the 2 biggest also expanded
.var oScales = List().add(0.3, 0.5, 0.75, 1.0).lock()
.var oOptIdx = List().add(0, 1, 2, 3).lock()
.var oOptExp = List().add(0, 0, 0, 0).lock()
.function objOpt(l) {
    .var eff = 1.15*lineScale(l)
    .var best = 0
    .var bestErr = 99
    .for (var o=0; o<oOptIdx.size(); o++) {
        .var e = oScales.get(oOptIdx.get(o)) * [oOptExp.get(o)==1 ? 2 : 1]
        .if (abs(e-eff) < bestErr) {
            .eval bestErr = abs(e-eff)
            .eval best = o
        }
    }
    .return best
}
objFrame:    .fill NLINES, oOptIdx.get(objOpt(i))
objExp:      .fill NLINES, oOptExp.get(objOpt(i))
objH:        .fill NLINES, oOptExp.get(objOpt(i))==1 ? 42 : 21
objHalfW:    .fill NLINES, oOptExp.get(objOpt(i))==1 ? 24 : 12
.var oHalfWL = List()
.for (var i=0; i<NLINES; i++) .eval oHalfWL.add(oOptExp.get(objOpt(i))==1 ? 24 : 12)

// object types: 1 rock spire, 2 light mast, 3 crystals, 4 sign "<<",
// 5 sign ">>", 6 bulb tree
objCol:      .byte 0, 4, 13, 3, 2, 2, 5, 10, 3, 13, 1, 9, 5
objOfs:      .byte 0, 56, 46, 58, 41, 41, 52     // distance from the centre / 2
objPtrB:     .fill 7, OBJPTR + max(0, i-1)*4
             .fill 3, CELLPTR
             .byte RAMPPTR, ROCKPTR, GATEPTR
jumpH:       .fill JUMPT+1, round(4*22*i*[JUMPT-i]/[JUMPT*JUMPT])
hopH:        .fill HOPT+1, round(4*8*i*[HOPT-i]/[HOPT*HOPT])
// crest cut line per 16 units of rel = (crest - camera z) & $7ff:
// coming up, the crest line itself (KZ/d - 1) down to CRESTLV;
// after the top, back up to the horizon over the 2048-CRESTUP units downhill
.function cutAt(i) {
    .var rel = i*16 + 8
    .var c = 0
    .if (rel < CRESTUP) {
        .eval c = min(CRESTLV, round(KZ/rel) - 1)
    } else {
        .eval c = round(CRESTLV * [1 - [2048-rel]/[2048-CRESTUP]])
    }
    .if (c < 3) .return 0
    .if (c <= 10) .return 7
    .return c
}
cutTab:      .fill 128, cutAt(i)
.const LANEX = 32
cellPs2:     .fill NLINES, 2*round(LANEX*rowScale(floor(i/8)))
objB:        .fill NLINES, min(13, floor([i+4]/8))         // nearest row boundary
objAdd:      .fill NLINES, 24 - oHalfWL.get(i)
objPs2:      .fill NLINES, 2*round(2*OBJK*rowScale(floor(i/8)))

// the track being raced: copied from trackData (front.asm) at the start
trackCurve:  .fill 128, 0

// roadside objects per track step: left type | right type << 4
.function objAt(s, cAt) {
    .var c  = cAt.get(s)
    .var ca = cAt.get([s+3] & 127)
    .var L = 0
    .var R = 0
    .var cc = c
    .if (cc == 0) .eval cc = ca
    .if ([s & 31] == 0) {
        // time gate: a post on both sides
        .eval L = 12
        .eval R = 12
    } else .if (s < 4) {
        .eval L = 2
        .eval R = 2
    } else .if (abs(c) <= 8 && abs(cAt.get([s+2] & 127)) <= 8 && [s & 7] == 1) {
        // launch pad, a rock two steps on in the same lane
        .eval L = 10
        .eval R = mod(s >> 3, 3)
    } else .if (abs(c) <= 8 && abs(cAt.get([s-2] & 127)) <= 8 && [s & 7] == 3) {
        .eval L = 11
        .eval R = mod(s >> 3, 3)
    } else .if ([s & 7] == 6) {
        // energy cell: colour cycles, lane wanders
        .eval L = 7 + mod(s >> 3, 3)
        .eval R = mod([s >> 3]*2 + 1, 3)
    } else .if (cc > 0) {
        // right turn: arrows on the outside (left), trees and crystals inside
        .eval L = 5
        .if ([s & 1] == 0) .eval R = 6
        .if ([s & 3] == 1) .eval R = 3
    } else .if (cc < 0) {
        .eval R = 4
        .if ([s & 1] == 0) .eval L = 6
        .if ([s & 3] == 1) .eval L = 3
    } else {
        .var zone = [s >> 4] & 3
        .if (zone == 0) {
            .eval L = 2
            .eval R = 2
        } else .if (zone == 1) {
            .if ([s & 1] == 0) .eval L = 1
            .if ([s & 1] == 1) .eval R = 1
        } else .if (zone == 2) {
            .eval L = 3
            .if ([s & 1] == 0) .eval R = 6
        } else {
            .eval L = 1
            .eval R = 1
            .if ([s & 1] == 1) .eval L = 6
        }
    }
    .return L + R*16
}
objT:        .fill 128, 0
// turned karts (nose left = the left side shows; R = mirrored), frames A/B
.var kL1A = List().add(
    "........................",
    "........................",
    "........................",
    ".........aaaa...........",
    "........abbbba..........",
    "........abbcca..........",
    "aaa.....aabbaa..aaaa....",
    "aaa..aaabbbbbaaaaaaa....",
    "aaaabbbbbbbbbbbbaaaa....",
    "...abbbbbbbbbbbbbbba....",
    "..aabbbbbbaaaabbbbaaa...",
    "aaaaaaabbbaccabbbba.aaaa",
    "acaaaabbbbbbbbbbbbbaaaca",
    "aaaaaabbccbbbbbbccbaaaaa",
    "acaaaaaaaaaaaaaaaaaaaaca",
    "aaaaaa.............aaaaa",
    ".aaaa...............aaa.",
    "..aaaaaaaaaaaaaaaaaaaaa.",
    "........................",
    "........................",
    "........................").lock()
.var kL1B = List().add(
    "........................",
    "........................",
    "........................",
    ".........aaaa...........",
    "........abbbba..........",
    "........abbcca..........",
    "aaa.....aabbaa..aaaa....",
    "aaa..aaabbbbbaaaaaaa....",
    "aaaabbbbbbbbbbbbaaaa....",
    "...abbbbbbbbbbbbbbba....",
    "..aabbbbbbaaaabbbbaaa...",
    "acaaaaabbbaccabbbba.aaca",
    "aaaaaabbbbbbbbbbbbbaaaaa",
    "acaaaabbccbbbbbbccbaaaca",
    "aaaaaaaaaaaaaaaaaaaaaaaa",
    "acaaaa.............aaaca",
    ".aaaa...............aaa.",
    "..aaaaaaaaaaaaaaaaaaaaa.",
    "........................",
    "........................",
    "........................").lock()
.var kL2A = List().add(
    "........................",
    "........................",
    "........................",
    "........aaaa............",
    ".......abbbba...........",
    ".......abbcca...........",
    "......aabbaa.aaaa.......",
    "...aaaabbbbbaaaaaa......",
    "..abbbbbbbbbbbaaaa......",
    "..abbbbbbbbbbbbbbbba....",
    ".aabbbbbbbbaaaabbbbaaa..",
    "aaaaaaabbbbbaccabbbaaaa.",
    "acacaaabbbbbbbbbbbbbaaca",
    "aaaaaaabbbccbbbbbbccbaaa",
    "acacaaaaaaaaaaaaaaaaaaca",
    "aaaaaaa.............aaaa",
    ".aaaaa..............aaa.",
    "..aaaaaaaaaaaaaaaaaaaaa.",
    "........................",
    "........................",
    "........................").lock()
.var kL2B = List().add(
    "........................",
    "........................",
    "........................",
    "........aaaa............",
    ".......abbbba...........",
    ".......abbcca...........",
    "......aabbaa.aaaa.......",
    "...aaaabbbbbaaaaaa......",
    "..abbbbbbbbbbbaaaa......",
    "..abbbbbbbbbbbbbbbba....",
    ".aabbbbbbbbaaaabbbbaaa..",
    "acacaaabbbbbaccabbbaaac.",
    "aaaaaaabbbbbbbbbbbbbaaaa",
    "acacaaabbbccbbbbbbccbaca",
    "aaaaaaaaaaaaaaaaaaaaaaaa",
    "acacaaa.............aaca",
    ".aaaaa..............aaa.",
    "..aaaaaaaaaaaaaaaaaaaaa.",
    "........................",
    "........................",
    "........................").lock()
.var kR1A = List().add(
    "........................",
    "........................",
    "........................",
    "...........aaaa.........",
    "..........abbbba........",
    "..........accbba........",
    "....aaaa..aabbaa.....aaa",
    "....aaaaaaabbbbbaaa..aaa",
    "....aaaabbbbbbbbbbbbaaaa",
    "....abbbbbbbbbbbbbbba...",
    "...aaabbbbaaaabbbbbbaa..",
    "aaaa.abbbbaccabbbaaaaaaa",
    "acaaabbbbbbbbbbbbbaaaaca",
    "aaaaabccbbbbbbccbbaaaaaa",
    "acaaaaaaaaaaaaaaaaaaaaca",
    "aaaaa.............aaaaaa",
    ".aaa...............aaaa.",
    ".aaaaaaaaaaaaaaaaaaaaa..",
    "........................",
    "........................",
    "........................").lock()
.var kR1B = List().add(
    "........................",
    "........................",
    "........................",
    "...........aaaa.........",
    "..........abbbba........",
    "..........accbba........",
    "....aaaa..aabbaa.....aaa",
    "....aaaaaaabbbbbaaa..aaa",
    "....aaaabbbbbbbbbbbbaaaa",
    "....abbbbbbbbbbbbbbba...",
    "...aaabbbbaaaabbbbbbaa..",
    "acaa.abbbbaccabbbaaaaaca",
    "aaaaabbbbbbbbbbbbbaaaaaa",
    "acaaabccbbbbbbccbbaaaaca",
    "aaaaaaaaaaaaaaaaaaaaaaaa",
    "acaaa.............aaaaca",
    ".aaa...............aaaa.",
    ".aaaaaaaaaaaaaaaaaaaaa..",
    "........................",
    "........................",
    "........................").lock()
.var kR2A = List().add(
    "........................",
    "........................",
    "........................",
    "............aaaa........",
    "...........abbbba.......",
    "...........accbba.......",
    ".......aaaa.aabbaa......",
    "......aaaaaabbbbbaaaa...",
    "......aaaabbbbbbbbbbba..",
    "....abbbbbbbbbbbbbbbba..",
    "..aaabbbbaaaabbbbbbbbaa.",
    ".aaaabbbaccabbbbbaaaaaaa",
    "acaabbbbbbbbbbbbbaaacaca",
    "aaabccbbbbbbccbbbaaaaaaa",
    "acaaaaaaaaaaaaaaaaaacaca",
    "aaaa.............aaaaaaa",
    ".aaa..............aaaaa.",
    ".aaaaaaaaaaaaaaaaaaaaa..",
    "........................",
    "........................",
    "........................").lock()
.var kR2B = List().add(
    "........................",
    "........................",
    "........................",
    "............aaaa........",
    "...........abbbba.......",
    "...........accbba.......",
    ".......aaaa.aabbaa......",
    "......aaaaaabbbbbaaaa...",
    "......aaaabbbbbbbbbbba..",
    "....abbbbbbbbbbbbbbbba..",
    "..aaabbbbaaaabbbbbbbbaa.",
    ".caaabbbaccabbbbbaaacaca",
    "aaaabbbbbbbbbbbbbaaaaaaa",
    "acabccbbbbbbccbbbaaacaca",
    "aaaaaaaaaaaaaaaaaaaaaaaa",
    "acaa.............aaacaca",
    ".aaa..............aaaaa.",
    ".aaaaaaaaaaaaaaaaaaaaa..",
    "........................",
    "........................",
    "........................").lock()

#if DETTEST
.assert "the code ends below the determinism test", * <= $3f80, true
#endif
*=$c000 "Big tables"
curveShift:
.for (var r=0; r<NROWS; r++) {
    .var kc = 48*pow(1-rowScale(r), 2)
    .for (var k=0; k<64; k++) {
        .var c = k-16
        .if (c > 16) .eval c = 0
        .byte round(c*kc/16) & $ff
    }
}
pShift:
.for (var r=0; r<NROWS; r++) {
    .for (var k=0; k<128; k++) {
        .byte round(2*[k-64]*rowScale(r)) & $ff
    }
}

// ---------------------------------------------------------------------
//  Parallax sky: tiles packed into the char codes the road never uses.
//  Each layer is its own strip of char rows with its own fine scroll:
//    rows 2-7   stars          (%11 white)                 speed 1/8
//    rows 8-9   far mountains  (%01 grey on %00 sky)       speed 1/4
//    row  10    mesas          (%10 brown on %00 grey)     speed 1/2
//    row  11    dunes          (%11 yellow on %00 brown)   speed 1
//  The grey and brown "sky" of rows 10 and 11 are $d021 set per strip,
//  so the gap a fine scroll opens at the left edge has the right colour.
// ---------------------------------------------------------------------
.function wrapDist(a, b) {
    .var d = abs(a-b)
    .return min(d, 256-d)
}
// heights in multicolour pixels, x = 0..255 (64 chars of 4 pixels)
.function farH(x)  { .return max(1, min(16, round(8 + 4*sin(2*PI*x*3/256) + 3*sin(2*PI*x*7/256+1.3) + 1.5*sin(2*PI*x*13/256+0.4)))) }
.function mesaH(x) {
    .var cs = List().add(30, 96, 150, 210)
    .var hw = List().add(10, 14, 6, 12)
    .var hs = List().add(7, 6, 8, 5)
    .var h = 1
    .for (var j=0; j<4; j++) {
        .var d = wrapDist(x, cs.get(j))
        .var v = 0
        .if (d <= hw.get(j)) {
            .eval v = hs.get(j)
        } else {
            .eval v = hs.get(j) - [d-hw.get(j)]*2
        }
        .if (v > h) .eval h = v
    }
    .return h
}
.function duneH(x) { .return max(1, min(7, round(3.5 + 2.2*sin(2*PI*x*4/256) + 1.2*sin(2*PI*x*9/256+2.1)))) }
// layer l, row r of the layer (0 = top), pixel x, line k -> 2-bit colour
.function skyPix(l, r, x, k) {
    .if (l == 0) {
        .var yb = 15 - [r*8+k]
        .if (yb < farH(x)) .return 1
        .return 0
    }
    .if (l == 1) {
        .if (7-k < mesaH(x)) .return 2
        .return 0
    }
    .if (7-k < duneH(x)) .return 3
    .return 0
}
.function hasPair11(c) {
    .for (var p=0; p<4; p++) .if (((c>>(p*2))&3) == 3) .return true
    .return false
}

.define CSDATA, SKYMAP, STARMAP {
    .var CSDATA = List()
    .for (var c=0; c<256; c++) .for (var r=0; r<8; r++) .eval CSDATA.add(c)
    .var freeCodes = List()
    .for (var c=0; c<256; c++) .if (hasPair11(c)) .eval freeCodes.add(c)
    .var seen = Hashtable()
    .var nFree = 0
    // 4 map rows: far top, far bottom, mesas, dunes; 64 chars, stored twice
    .var SKYMAP = List()
    .var lay = List().add(0, 0, 1, 2).lock()
    .var lrow = List().add(0, 1, 0, 0).lock()
    .for (var m=0; m<4; m++) {
        .var rowCodes = List()
        .for (var col=0; col<64; col++) {
            .var bytes = List()
            .var key = ""
            .for (var k=0; k<8; k++) {
                .var v = 0
                .for (var p=0; p<4; p++) .eval v = v*4 + skyPix(lay.get(m), lrow.get(m), col*4+p, k)
                .eval bytes.add(v)
                .eval key = key + toIntString(v) + ","
            }
            .var uniform = true
            .for (var k=1; k<8; k++) .if (bytes.get(k) != bytes.get(0)) .eval uniform = false
            .var code = 0
            .if (uniform && !hasPair11(bytes.get(0))) {
                .eval code = bytes.get(0)
            } else {
                .if (seen.containsKey(key)) {
                    .eval code = seen.get(key)
                } else {
                    .if (nFree >= freeCodes.size()) .error "too many sky tiles"
                    .eval code = freeCodes.get(nFree)
                    .eval nFree = nFree + 1
                    .eval seen.put(key, code)
                    .for (var k=0; k<8; k++) .eval CSDATA.set(code*8+k, bytes.get(k))
                }
            }
            .eval rowCodes.add(code)
        }
        .for (var col=0; col<128; col++) .eval SKYMAP.add(rowCodes.get(col & 63))
    }
    // three star tiles
    .var starCodes = List()
    .for (var s=0; s<3; s++) {
        .var code = freeCodes.get(nFree)
        .eval nFree = nFree + 1
        .for (var k=0; k<8; k++) .eval CSDATA.set(code*8+k, 0)
        .eval CSDATA.set(code*8+2+s*2, $30 >> [s*2 & 2])
        .eval starCodes.add(code)
    }
    .print "sky tiles used: " + nFree + " of " + freeCodes.size()
    // 6 star rows, 32 chars period, stored as 128 per row
    .var STARMAP = List()
    .var seed = 12345
    .for (var r=0; r<6; r++) {
        .var rowS = List()
        .for (var col=0; col<32; col++) {
            .eval seed = mod(seed*75 + 74, 65537)
            .if (mod(seed, 9) == 0 && r != 5) {
                .eval rowS.add(starCodes.get(mod(seed, 3)))
            } else {
                .eval rowS.add(0)
            }
        }
        .for (var col=0; col<128; col++) .eval STARMAP.add(rowS.get(col & 31))
    }
}

skyMap:      .fill 512, SKYMAP.get(i)
starMap:     .fill 768, STARMAP.get(i)

*=ROADCS "Road charset"
             .fill 2048, CSDATA.get(i)

// ---------------------------------------------------------------------
//  Sprites: hover kart seen from behind, scaled copies made here
//  . = transparent  a = black outline  b = racer colour  c = yellow glow
// ---------------------------------------------------------------------
// a go-kart from behind: front tyres high and small, big rear tyres with
// turning treads (two frames), the driver's helmet, tail lights, a shadow
.var kartA = List().add(
    "........................",
    "........................",
    "........................",
    "..........aaaa..........",
    ".........abbbba.........",
    ".........abccba.........",
    ".aaaa....aabbaa....aaaa.",
    ".aaaa..aaabbbbaaa..aaaa.",
    ".aaaa.abbbbbbbbbba.aaaa.",
    "......abbbbbbbbbba......",
    "....aaabbbbaaaabbbbaaa..",
    "aaaaa.abbbaccabbba.aaaaa",
    "aacaaabbbbbbbbbbbbaaacaa",
    "aaaaaabccbbbbbbccbaaaaaa",
    "aacaaaaaaaaaaaaaaaaaacaa",
    "aaaaa..............aaaaa",
    ".aaa................aaa.",
    "..aaaaaaaaaaaaaaaaaaaa..",
    "........................",
    "........................",
    "........................").lock()
.var kartB = List().add(
    "........................",
    "........................",
    "........................",
    "..........aaaa..........",
    ".........abbbba.........",
    ".........abccba.........",
    ".aaaa....aabbaa....aaaa.",
    ".aaaa..aaabbbbaaa..aaaa.",
    ".aaaa.abbbbbbbbbba.aaaa.",
    "......abbbbbbbbbba......",
    "....aaabbbbaaaabbbbaaa..",
    "aacaa.abbbaccabbba.aacaa",
    "aaaaaabbbbbbbbbbbbaaaaaa",
    "aacaaabccbbbbbbccbaaacaa",
    "aaaaaaaaaaaaaaaaaaaaaaaa",
    "aacaa..............aacaa",
    ".aaa................aaa.",
    "..aaaaaaaaaaaaaaaaaaaa..",
    "........................",
    "........................",
    "........................").lock()

.function sprPix(rows, x, y) {
    .var ch = rows.get(y).charAt(x)
    .if (ch == 'a') .return 1
    .if (ch == 'b') .return 2
    .if (ch == 'c') .return 3
    .return 0
}

.macro emitSprite(rows, f) {
    .var w = max(1, round(12*f))
    .var h = max(1, round(21*f))
    .var ox = floor([12-w]/2)
    .var oy = 21-h
    .for (var y=0; y<21; y++) {
        .for (var b=0; b<3; b++) {
            .var v = 0
            .for (var p=0; p<4; p++) {
                .var x = b*4+p
                .var pix = 0
                .if (x >= ox && x < ox+w && y >= oy) {
                    .var sx = min(11, floor([x-ox+0.5]/f))
                    .var sy = min(20, floor([y-oy+0.5]/f))
                    .eval pix = sprPix(rows, sx, sy)
                }
                .eval v = v*4 + pix
            }
            .byte v
        }
    }
    .byte 0
}

// one sprite of a 24-pixel-wide image scaled by f: the part from column x0
// (0 or 12) of a canvas cw wide (24: two sprites, 12: one), bottom aligned
.macro emitKart(rows, f, cw, x0) {
    .var w = max(1, round(24*f))
    .var h = max(1, round(21*f))
    .var ox = floor([cw-w]/2)
    .var oy = 21-h
    .for (var y=0; y<21; y++) {
        .for (var b=0; b<3; b++) {
            .var v = 0
            .for (var p=0; p<4; p++) {
                .var x = x0 + b*4+p - ox
                .var pix = 0
                .if (x >= 0 && x < w && y >= oy) {
                    .var sx = min(23, floor([x+0.5]/f))
                    .var sy = min(20, floor([y-oy+0.5]/f))
                    .eval pix = sprPix(rows, sx, sy)
                }
                .eval v = v*4 + pix
            }
            .byte v
        }
    }
    .byte 0
}


// frame A: full L/R, 3/4 L/R, 1/2, 0.35, 0.22; frame B: full L/R (treads turn);
// opponents turned: nose left full L/R, 3/4 L/R; nose right full L (rest at OPPTURN2)
*=SPRITES "Sprites"
    emitKart(kartA, 1.0, 24, 0)
    emitKart(kartA, 1.0, 24, 12)
    emitKart(kartA, 0.75, 24, 0)
    emitKart(kartA, 0.75, 24, 12)
    emitKart(kartA, 0.5, 12, 0)
    emitKart(kartA, 0.35, 12, 0)
    emitKart(kartA, 0.22, 12, 0)
    emitKart(kartB, 1.0, 24, 0)
    emitKart(kartB, 1.0, 24, 12)
    emitKart(kL1A, 1.0, 24, 0)
    emitKart(kL1A, 1.0, 24, 12)
    emitKart(kL1A, 0.75, 24, 0)
    emitKart(kL1A, 0.75, 24, 12)
    emitKart(kR1A, 1.0, 24, 0)
.assert "kart sprites end at the empty sprite", *, EMPTYSPR

// ---------------------------------------------------------------------
//  Roadside objects (same colour keys: a black, b own colour, c yellow)
// ---------------------------------------------------------------------
.var oSpire = List().add(
    "....aaa.....",
    "...abbba....",
    "..abbcbba...",
    "..abbcbbba..",
    "..abbbbbba..",
    "...abcbba...",
    "...abcbba...",
    "...abbbba...",
    "...abbcba...",
    "..abbbcbba..",
    "..abbbcbba..",
    "..abbbbbba..",
    "..abcbbbba..",
    ".abbcbbbbba.",
    ".abbcbbbbba.",
    ".abbbbbcbba.",
    "abbbbbbcbbba",
    "abbcbbbbbbba",
    "abbcbbbbcbba",
    "abbbbbbbcbba",
    "aaaaaaaaaaaa").lock()
.var oMast = List().add(
    "....cccc....",
    "...cbbbbc...",
    "..cbbccbbc..",
    "..cbbccbbc..",
    "...cbbbbc...",
    "....cccc....",
    ".....aa.....",
    ".....aa.....",
    ".....aa.....",
    ".....aa.....",
    ".....aa.....",
    ".....aa.....",
    ".....aa.....",
    ".....aa.....",
    ".....aa.....",
    ".....aa.....",
    ".....aa.....",
    "....aaaa....",
    "...abbbba...",
    "..abbbbbba..",
    "..aaaaaaaa..").lock()
.var oCrystal = List().add(
    "............",
    "............",
    "............",
    "......a.....",
    ".....aba....",
    ".....abba...",
    "..a..abcba..",
    ".aba.abcba..",
    ".abba.abba..",
    ".abcba.abba.",
    "..abba.abcba",
    "..abcbaabbba",
    "..abbba.abba",
    "a..abba.abba",
    "ba.abcba.aba",
    "bba.abba.aba",
    "abba.abbaaba",
    ".abbaabbbaba",
    ".abbbabbbbba",
    "..abbbbbbba.",
    ".aaaaaaaaaa.").lock()
.var oSignL = List().add(
    "aaaaaaaaaaaa",
    "abbbbbbbbbba",
    "abbbccbbbcca",
    "abbccbbbccba",
    "abccbbbccbba",
    "abbccbbbccba",
    "abbbccbbbcca",
    "abbbbbbbbbba",
    "aaaaaaaaaaaa",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    "aaaa....aaaa",
    "............").lock()
.var oSignR = List().add(
    "aaaaaaaaaaaa",
    "abbbbbbbbbba",
    "accbbbccbbba",
    "abccbbbccbba",
    "abbccbbbccba",
    "abccbbbccbba",
    "accbbbccbbba",
    "abbbbbbbbbba",
    "aaaaaaaaaaaa",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    ".aa......aa.",
    "aaaa....aaaa",
    "............").lock()
.var oTree = List().add(
    "....aaaa....",
    "..aabbbbaa..",
    ".abbcbbbbba.",
    ".abcbbbbbba.",
    "abbbbbbcbbba",
    "abbbbbbbcbba",
    "abbbbbbbbbba",
    ".abbcbbbbba.",
    "..aabbbbaa..",
    "....abba....",
    ".....ab.....",
    ".....ab.....",
    "....aba.....",
    "....ab..aa..",
    "....abaabba.",
    ".....abbbba.",
    ".....abaaa..",
    ".....ab.....",
    "....abba....",
    "...abbbba...",
    "..aaaaaaaa..").lock()

*=OBJSPR "Object sprites"
.var oArt = List().add(oSpire, oMast, oCrystal, oSignL, oSignR, oTree).lock()
.for (var t=0; t<6; t++) {
    .for (var s=0; s<4; s++) emitSprite(oArt.get(t), oScales.get(s))
}
.assert "object sprites fit below the screens", * <= SCREEN0, true

*=EMPTYSPR "Empty sprite"
             .fill 64, 0

.var oCell = List().add(
    "............",
    "............",
    "............",
    "............",
    ".....cc.....",
    "....cbbc....",
    "...cbbbbc...",
    "..cbbccbbc..",
    ".cbbccccbbc.",
    "..cbbccbbc..",
    "...cbbbbc...",
    "....cbbc....",
    ".....cc.....",
    "............",
    "............",
    "............",
    "............",
    "............",
    "....aaaa....",
    "..aaaaaaaa..",
    "....aaaa....").lock()
*=CELLSPR "Energy cell sprites"
.for (var s=0; s<4; s++) emitSprite(oCell, oScales.get(s))

.var oPad = List().add(
    "............", "............", "............", "............",
    "............", "............", "............", "............",
    "............", "............", "............", "............",
    "....aaaa....",
    "...acbbca...",
    "..acbccbca..",
    ".acbcbbcbca.",
    "acbcbccbcbca",
    "abcbbbbbbcba",
    "abbbbbbbbbba",
    "aaaaaaaaaaaa",
    "............").lock()
.var oRock = List().add(
    "............", "............", "............", "............",
    "............", "............", "............", "............",
    "............",
    "....aaaa....",
    "..aabbbbaa..",
    ".abbbcbbbba.",
    ".abbcbbbbbba",
    "abbbbbbbcbba",
    "abcbbbbbbbba",
    "abbbbbcbbbba",
    "abbbbbbbbbba",
    "aabbbbbbbbaa",
    ".aaaaaaaaaa.",
    "..aaaaaaaa..",
    "............").lock()
*=RAMPSPR "Pad and rock sprites"
.for (var s=0; s<4; s++) emitSprite(oPad, oScales.get(s))
.for (var s=0; s<4; s++) emitSprite(oRock, oScales.get(s))
.assert "pad and rock sprites end below the colour list", * <= SHADOWSPR, true

// shadow: a flat black ellipse in the top rows, shown expanded (48 x 8)
.var oShadow = List().add(
    "...aaaaaa...",
    ".aaaaaaaaaa.",
    ".aaaaaaaaaa.",
    "...aaaaaa...")
.for (var r=4; r<21; r++) .eval oShadow.add("............")
.eval oShadow.lock()
*=SHADOWSPR "Shadow sprite"
emitSprite(oShadow, 1.0)

// time gate post: a chequered banner on a pole
.var oGate = List().add(
    "aaaaaaaaaaaa",
    "abcbcbcbcbca",
    "acbcbcbcbcba",
    "abcbcbcbcbca",
    "acbcbcbcbcba",
    "aaaaaaaaaaaa",
    "....abba....",
    "....acca....",
    "....abba....",
    "....abba....",
    "....acca....",
    "....abba....",
    "....abba....",
    "....acca....",
    "....abba....",
    "....abba....",
    "....acca....",
    "....abba....",
    "...abbbba...",
    "..abbbbbba..",
    "..aaaaaaaa..").lock()
*=GATESPR "Gate sprites"
.for (var g=0; g<4; g++) emitSprite(oGate, oScales.get(g))
.assert "shadow sprite ends below the colour list", * <= $6000, true

// =====================================================================
//  Slanted road edges (rows 1-12): generated slope charsets and tables
// =====================================================================
.function bScale(b) { .return [8*b+1]/NLINES }          // scale at row boundary b
.function rowW(r) { .return r<5 ? 1 : [r<9 ? 2 : 3] }    // rumble width per row
// edge change per row the tables are built for (left side; right = mirrored)
.var dLoL = List().add(0,-21,-21,-21,-20,-15,-14,-13,-13,-14,-13,-12,-11).lock()
.var dHiL = List().add(0, 10, 10, 10,  9,  5,  4,  3,  3,  3,  2,  2,  1).lock()
.function sideLo(r, s) { .return s==0 ? dLoL.get(r) : -dHiL.get(r) }
.function sideHi(r, s) { .return s==0 ? dHiL.get(r) : -dLoL.get(r) }
.for (var r=1; r<13; r++) .if (dHiL.get(r)-dLoL.get(r)+1 > 32) .error "slope range too wide for row " + r
.function rowBand(r) { .return r<5 ? 0 : [r<9 ? 1 : 2] }

.define SL_CS, SL_POOL, SL_RECOFS, SL_SUBOFS {
    .var SL_CS = List()
    .for (var i=0; i<3*2048; i++) .eval SL_CS.add(0)
    .var codeMap = List()
    .var nextCode = List()
    .for (var b=0; b<3; b++) {
        .var h = Hashtable()
        .eval h.put("0,0,0,0,", 0)
        .eval h.put("85,85,85,85,", $55)
        .for (var l=0; l<8; l++) .eval SL_CS.set(b*2048 + $55*8 + l, $55)
        .eval codeMap.add(h)
        .eval nextCode.add(1)
    }
    .var SL_POOL = List()
    .var SL_RECOFS = List()
    .var SL_SUBOFS = List()
    .var recSeen = Hashtable()
    .for (var r=0; r<13; r++) {
        .for (var s=0; s<2; s++) {
            .eval SL_SUBOFS.add(SL_RECOFS.size())
            .if (r > 0) {
                .var band = rowBand(r)
                .var h = codeMap.get(band)
                .var w = rowW(r)
                .for (var d=sideLo(r,s); d<=sideHi(r,s); d++) {
                    .for (var f=0; f<4; f++) {
                        // edge position per 2-line step k, relative to cell 0
                        .var xs = List()
                        .var rmin = 999
                        .var rmax = -999
                        .for (var k=0; k<4; k++) {
                            .var x = f + floor(d*[2*k+1]/8)
                            .eval xs.add(x)
                            .eval rmin = min(rmin, x)
                            .eval rmax = max(rmax, x+w)
                        }
                        .var j0 = floor(rmin/4)
                        .var j1 = floor([rmax-1]/4)
                        .var rec = List().add(j0 & $ff, j1-j0+1)
                        .var rkey = "" + j0 + ":"
                        .for (var j=j0; j<=j1; j++) {
                            .var bytes = List()
                            .var key = ""
                            .for (var k=0; k<4; k++) {
                                .var v = 0
                                .for (var p=0; p<4; p++) {
                                    .var x = 4*j+p
                                    .var m = 0
                                    .if (s == 0) {
                                        // left: grass | rumble | road
                                        .eval m = x < xs.get(k) ? 0 : [x < xs.get(k)+w ? 2 : 1]
                                    } else {
                                        // right: road | rumble | grass
                                        .eval m = x < xs.get(k) ? 1 : [x < xs.get(k)+w ? 2 : 0]
                                    }
                                    .eval v = v*4 + m
                                }
                                .eval bytes.add(v)
                                .eval key = key + toIntString(v) + ","
                            }
                            .var code = 0
                            .if (h.containsKey(key)) {
                                .eval code = h.get(key)
                            } else {
                                .eval code = nextCode.get(band)
                                .if (code == $55) .eval code = code+1
                                .if (code > 255) .error "slope charset " + band + " full"
                                .eval nextCode.set(band, code+1)
                                .eval h.put(key, code)
                                .for (var k=0; k<4; k++) {
                                    .eval SL_CS.set(band*2048 + code*8 + 2*k, bytes.get(k))
                                    .eval SL_CS.set(band*2048 + code*8 + 2*k+1, bytes.get(k))
                                }
                            }
                            .eval rec.add(code)
                            .eval rkey = rkey + toIntString(code) + ","
                        }
                        .if (recSeen.containsKey(rkey)) {
                            .eval SL_RECOFS.add(recSeen.get(rkey))
                        } else {
                            .eval recSeen.put(rkey, SL_POOL.size())
                            .eval SL_RECOFS.add(SL_POOL.size())
                            .for (var i=0; i<rec.size(); i++) .eval SL_POOL.add(rec.get(i))
                        }
                    }
                }
            }
        }
    }
    .eval SL_SUBOFS.add(SL_RECOFS.size())
    .for (var b=0; b<3; b++) .print "slope charset " + b + ": " + nextCode.get(b) + " codes"
    .if (nextCode.get(0) > CL0 || nextCode.get(1) > CL1 || nextCode.get(2) > CL2) .error "no room for the centre line characters"
    // road ($55) with pixels in the rumble colour (%10)
    .for (var l=0; l<8; l++) {
        .for (var p=0; p<4; p++) .eval SL_CS.set(CL0*8 + p*8 + l, $55 ^ [$c0 >> [2*p]])
        .for (var p=0; p<3; p++) {
            .var v = $55 ^ [$f0 >> [2*p]]
            .eval SL_CS.set(2048 + CL1*8 + p*8 + l, v)
            .eval SL_CS.set(4096 + CL2*8 + p*8 + l, v)
        }
    }
    .if (nextCode.get(0) > [OPPTURN2-SLOPECS0]/8) .error "slope charset 0 runs into the kart sprites"
    .if (nextCode.get(2) > [PBUF-SLOPECS2]/8) .error "slope charset 2 runs into the player's sprites"
    .print "slope records: " + SL_RECOFS.size() + ", pool " + SL_POOL.size() + " bytes"
}

*=SLOPECS0 "Slope charsets"
             .fill OPPTURN2-SLOPECS0, SL_CS.get(i)
    emitKart(kR1A, 1.0, 24, 12)
    emitKart(kR1A, 0.75, 24, 0)
    emitKart(kR1A, 0.75, 24, 12)
             .fill 2048, SL_CS.get(2048+i)
             .fill PBUF-SLOPECS2, SL_CS.get(4096+i)
    emitKart(kL2A, 1.0, 24, 0)          // PBUF: the player's hard turns
    emitKart(kL2A, 1.0, 24, 12)
    emitKart(kR2A, 1.0, 24, 0)
    emitKart(kR2A, 1.0, 24, 12)

*=$8000 "Slope tables"
rowWT:       .fill 13, rowW(i)
halfB:       .fill 14, round(64*bScale(i))
dLoB:        .fill 26, sideLo(floor(i/2), i&1) + 128
dHiB:        .fill 26, sideHi(floor(i/2), i&1) + 128
subL:        .fill 26, <[slRecPairs + 2*SL_SUBOFS.get(i)]
subH:        .fill 26, >[slRecPairs + 2*SL_SUBOFS.get(i)]
hiBits:      .byte $00, $40, $80, $c0
// 80 + curve shift per boundary: [curve+16][boundary], 16 bytes per curve
csT:
.for (var k=0; k<33; k++) {
    .for (var b=0; b<16; b++) {
        .var kc = 48*pow(max(0, 1-bScale(min(b,13))), 2)
        .byte 80 + round([k-16]*kc/16)
    }
}
.function psSign(k, b) { .if (psVal(k, b) < 0) .return $ff
    .return 0 }
.function recByte(i) {
    .var adr = slPool + SL_RECOFS.get(floor(i/2))
    .if ([i&1] == 0) .return <adr
    .return >adr
}
.function psVal(k, b) { .return max(-128, min(127, round(2*[k-64]*bScale(min(b,13))))) }
.align $100
psLoT:       .fill 128*16, psVal(floor(i/16), i&15) & $ff
psHiT:       .fill 128*16, psSign(floor(i/16), i&15)
slRecPairs:  .fill 2*SL_RECOFS.size(), recByte(i)
slPool:      .fill SL_POOL.size(), SL_POOL.get(i)

#import "front.asm"
#if NET
#import "netgame.asm"
#else
#import "vdc.asm"
#endif
