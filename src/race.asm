// =====================================================================
//  NEBULA KART - C64 race prototype (pseudo-3D road + racers)
//  Kick Assembler 5.x
//
//  Screen layout (char rows):
//    0-3   skyline: mountains/mesas/dunes (multicolor, scrolls in curves)
//    4-16  road (multicolor; every char code IS its own 4-pixel pattern)
//    17-24 the panel: race data and the track map (VIC bank 3, panel.asm)
//  Multicolor chars: %00=$d021 ground  %01=$d022 road  %10=$d023 rumble
//                    %11=colour RAM (only used by the sky tiles)
//
//  Raster IRQ chain: frame (252) -> colour list entries -> panel (184).
//  The colour list changes $d021/$d022/$d023 per raster line to draw the
//  moving stripes. Game logic runs in the main loop (one tick per frame),
//  the IRQ only displays: ready for lockstep networking later.
// =====================================================================

.const KZ       = 8000          // perspective constant: distance = KZ/(line+1)
.const HORIZON  = 83            // raster line where road row 4 starts
.const NLINES   = 104           // road raster lines (13 rows * 8)
.const FOGL     = 40            // stripes start at this road line
.const NROWS    = 13
.const CAMOFS   = 79            // player craft sits this far ahead of the camera
.const STRIPEL  = 28            // the first road line with stripes on the edges (3 lines tall there)
.const HALFW    = 58            // half the road at the kart (multicolour pixels)
.const CAMFREE  = 56            // the camera follows the kart only beyond this sideways distance
// the panel below the road (panel.asm)
.label PSCR    = $f000
.label PANELSPR = $f400
.label PANELCS  = $f800
.const PROW     = 17
.const PLINE    = 51+8*PROW     // the panel's first raster line (a badline)
.const MCLINE   = PLINE+7        // the message row's last raster line (multicolour on after it)
.const LCOLMAX  = PLINE-4-HORIZON // the last road line with a colour change: below it the
                                //   interrupt would not reach the panel split in time
.const D018P    = [[[PSCR-$c000]/$400]<<4] | [[[PANELCS-$c000]/$800]<<1]
.const MAPCOL   = 12            // the map: 28 x 7 cells = 112 x 56 multicolour pixels
.const MAPROW   = 18
.const MAPW     = 28
.const MAPH     = 7
.const CH_MAP0  = 64
.const CH_LAST  = 252
.const CH_BLOCK = 253
.const CH_FILL  = 254
.const ICONPTR  = [PANELSPR-$c000]/64
.const PEMPTYPTR = ICONPTR+1
.const MSGCOL   = MAPCOL+3      // the message line: row 17, 22 characters
.label pIcX     = $cea0         // kart icons: x, y, colour (4 each), msb bits, enable bits
.label pIcY     = $cea4
.label pIcC     = $cea8
.label pIcM     = $ceac
.label pIcE     = $cead
.label timeM    = $ceae         // minutes of the race time (alone on the track)
.label pNext    = $ceaf         // next free map character
.label mapXp    = $d0           // 2: this track's map points (mapX, mapY)
.label mapYp    = $d2           // 2
.label psrc     = $d4           // 2: a character's bytes (or colour RAM)

.const FRAMELINE = 252          // raster line of the frame IRQ (after the road)
.const LATEDLY  = 6             // delay loop: fine scroll entries write at the end of their line
.const SWITCHL  = 71            // road line of the switch to the 3rd slope charset
.const NFIX     = 8             // fixed colour-list entries
.const FX_FAR   = 1             // their indexes that set a fine scroll
.const FX_MID   = 3
.const FX_NEAR  = 4
.const FX_ROAD  = 5
// slope charsets: road rows 1-4, 5-8, 9-12 (row 0 uses the flat charset)
.label SLOPECS0 = $6800
.label SLOPECS1 = $7000
.label SLOPECS2 = $7800

.label ROADCS   = $4000
.label HUDCS    = $4800         // (free: the panel has the font) the starter's sprites
.label FIGSPR   = $4800         // the starter: an alien on a hover saucer (multicolour)
.label RODSPR   = $4840         // its fishing rod and the line to the start light (hires)
.const FIGPTR   = [FIGSPR-$4000]/64
.const RODPTR   = [RODSPR-$4000]/64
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
.label roadCurve = $6280        // the track's curve per step, smoothed (front.asm: setupTrack)
.label layLast  = $6340         // per buffer: char position of the 4 sky layers as last drawn (2 x 4)
.label L16      = $6380         // colour list: $d016 for the late (end of line) entries, 2 x 64
// slanted road (rows 1-12): edges at the 14 row boundaries
.label bCLo     = $6400         // road centre per boundary (16-bit signed)
.label bCHi     = $6410
.label bChg     = $6460         // boundary changed since this buffer was drawn
.label oCBlo    = $6480         // boundary centre per buffer as last drawn (2 x 16)
.label oCBhi    = $64a0
.label oLs      = $64c0         // per buffer/row: left edge cells [oLs,oLe),
.label oLe      = $64e0         //   right edge cells [oRs,oRe) as last drawn
.label oRs      = $6500
.label oRe      = $6520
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
.label mPtr     = $9a           // title music: pattern pointer ($9a/$9b)
.label fireLock = $9c
.label titleLo  = $9d
.label titleHi  = $9e
.label posFin   = $9f           // finishing position 0-3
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
.label kTgL     = $ce80         // the computer's top speed per kart
.label kTgH     = $ce84
.label kHum     = $cedc         // 1: a person's kart (physics), 0: the computer's
.label kIn      = $cee0         // input per kart for this tick (joy bits, active high)
.label oCol     = $cee4         // colours of the three karts in the view
.label finOrd   = $cee8         // per kart: 1-4 = the order it finished in, 0 = not yet
.label finCnt   = $ceec
.label kState   = $cf00         // per kart 32 bytes: the zero page below while it is not ticked

.label MAPSPR   = $6d40         // the track map sprite (codes 168-175 of slope charset 0)
.const MAPPTR   = [MAPSPR-$4000]/64
.label LIGHTSPR = $7dc0         // start light / map dot (codes 184-191 of slope charset 2)
.const LIGHTPTR = [LIGHTSPR-$4000]/64
.label HOUSESPR = $6780         // the start light's housing (work RAM, copied in)
.const HOUSEPTR = [HOUSESPR-$4000]/64
.const LAMPX    = 13            // start light: the lamps' centre (hires sprite pixels)
// the starter group (sprites 4-7, all expanded): the alien on its saucer, its
// rod, and the start light hanging from the rod
.const LIGHTX   = 124           // the light (sprites 6, 7): centre at x 150
.const LIGHTY   = 62
.const FIGX     = LIGHTX-60     // the alien (sprite 4): its hand at x 110, y 75
.const FIGY     = 54
.const RODX     = FIGX+44       // the rod and the line (sprite 5)
.const RODY     = LIGHTY-14
.label PBUF     = $7f00         // 4 of the player's sprites (kart.asm)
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

#import "kart.asm"                // the kart drawing (no code)
#if SHOT
.const SHOT_Z = cmdLineVars.containsKey("SHOT_Z") ? cmdLineVars.get("SHOT_Z").asNumber() : 0
#endif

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
        sta PANELCS,x
        lda $d100,x
        sta PANELCS+$100,x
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
#if SHOT
        jmp shotStart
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

        lda #$fc                // all sprites multicolour, but the kart's hires layer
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
        jsr panelInit
        jsr initSound
        jsr initRace
        // nothing drawn yet: every road row is drawn in full
        ldx #31
!:      lda #$80
        sta oCBhi,x
        lda #0
        sta oLs,x
        sta oLe,x
        sta oRs,x
        lda #40
        sta oRe,x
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
#if SHOT
        jsr shotHistAdd
#endif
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
#if SHOT
        jsr shotCheck
#endif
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
        lda #$18
        sta $d016
        lda $dd00               // back to bank 1 (the panel is in bank 3)
        and #$fc
        ora #2
        sta $dd00
        lda swapPend            // a finished frame is shown on even frames only:
        beq noswap              // a steady 25 frames per second, each one complete
        lda frameCnt
        and #1
        bne noswap
        lda front
        eor #1
        sta front
        lda #0
        sta swapPend
noswap:
        // every frame: the multiplexer and the panel changed the sprites
        jsr copySprites
        ldx front
        lda d018Road,x
        sta $d018
        inc frameCnt
        lda listBaseTab,x
        sta listIdx
        tay
        lda Lline,y
        sec
        sbc #2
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
        cmp zc                  // the earlier one first, but a colour change
        bcs doCol               // within 4 lines before a reload (it takes ~2
        lda zc                  // lines, and a reload may wait 7)
        sec
        sbc $d012
        bcc doCol
        cmp #5
        bcc doCol
        jmp doSpr
doCol:
        lda zc
        cmp #$ff
        bne !+
        jmp toFrame
!:      lda L18,y
        lsr
        bcc !+
        jmp late
!:      ldx L21,y
        lda L22,y
        sta z23                 // (here: $d022)
        lda L23,y
        pha
        lda Lline,y
        tay
        dey                     // Y = the line before
        pla
        // the IRQ came two lines early: wait for the target line in a 7-cycle
        // loop, so the writes land at known cycles (r = 0-6, when the loop
        // saw the new line): $d023 at r+6 (before the CPU stops on a
        // badline: a stripe may start there), $d022 at r+13 (left border, no
        // grey dot on an edge line), $d021 at r+21, and a charset switch at
        // r+56, at the end of this line (after its last character fetch,
        // before the next line: the badline of a new char row)
w:      cpy $d012               // until the target line (or later: never a
        bcs w                   // frame-long wait when a line was missed)
go:     sta $d023
        lda z23
        sta $d022
#if IRQCHKC
        lda $d012
        sta chkLn
#endif
        cpy #HORIZON-1          // the ground never changes below the horizon:
        bcs s1                  // no write, no grey dot in the grass
        stx $d021
        bcc s2                  // (always)
s1:     nop                     // the same 11 cycles either way
        nop
        nop
s2:     ldy listIdx
        lda L18,y
        beq nsw
        ldx #3                  // 19 cycles
d1:     dex
        bne d1
#if IRQCHKS
        bit $d012               // (3 cycles less: the check reads the line instead)
        ldy $d012
        sty chkLn
d18w:   sta $d018
#else
        bit z23
d18w:   sta $d018
#endif
        .assert "the timed IRQ code stays in one page (branches)", >w, >d18w
#if IRQCHKS
        ldy listIdx             // (test: the switch was written on its line)
        lda Lline,y
        cmp chkLn
        beq nsw
        inc chkSw
        lda chkLn
        sta chkSwL
#endif
nsw:
#if IRQCHKC
        ldy listIdx             // (test: the colours were written on their line)
        lda Lline,y
        cmp chkLn
        beq !+
        inc chkCol
        sta chkColL
        lda chkLn
        sta chkColL+3
!:
#endif
        inc listIdx
        jmp sched
late:   // end of this line: fine scroll and colours for the next char row
        lda L18,y
        sta zc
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
lg:     ldy #LATEDLY            // towards the end of the line
!:      dey
        bne !-
        ldy z16                 // background first: it shows on the next line
        stx $d021
        sty $d016
        sta $d022
        lda z23
        sta $d023
        lda zc                  // and a charset switch for the next line
        cmp #1                  // (written by cycle 8 of that line: a badline)
        beq lnext
lsw:    sta $d018
        // the road's first char row: its first two lines in the ground's
        // colours (the edge lines meet there), the road from the third
        ldx #HORIZON+2
lwr:    cpx $d012
        beq lrd
        bcs lwr
lrd:    lda fix22+6
        sta $d022
        lda fix23+6
        sta $d023
lnext:  inc listIdx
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
        lda uKeep,y             // multicolour (sprite 6 is hires in the start light)
        eor #$ff
        ora $d01c
        sta $d01c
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
        // trigger two lines before a colour entry, one before a sprite reload
        ldy listIdx
        lda Lline,y
        bne !+
        lda #$ff
        bne sc1
!:      sec
        sbc #1
sc1:    cmp sprLine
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
toFrame:                        // (the list is done: the panel next)
        lda $d012
        cmp #PLINE-4
        bcc !+
        jmp irqPanel.body       // already late: split now
!:      lda #PLINE-3
        sta $d012
        lda #<irqPanel
        sta $fffe
        lda #>irqPanel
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
        lda shadow+19,x         // multicolour: sprite 6 is hires in the start light
        sta $d01c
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
        // skyline row 0: %11 = white; rows 1-3: %11 = the dunes (colour by track)
        ldx #39
!:      lda #9
        sta $d800,x
        dex
        bpl !-
        ldx #119
!:      lda duneCol
        sta $d800+40,x
        dex
        bpl !-
        // road rows 4-16
        ldx #0
        lda #9
!:      sta $d800+4*40,x
        sta $d800+4*40+264,x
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
        sta kLap,x
        lda gridL,x
        sta kZl,x
        lda gridH,x
        sta kZh,x
        lda gridX,x
        sta kX,x
        ldy trackNo             // the computer's top speed; it starts from 0
        lda trkFast,y
        clc
        adc aiSpL,x
        sta kTgL,x
        lda aiSpH,x
        adc #0
        sta kTgH,x
        lda #0
        sta kSpL,x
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
        lda gridL,x             // the camera: CAMOFS behind the kart
        sec
        sbc #CAMOFS
        sta zLo
        lda gridH,x
        sbc #0
        sta zHi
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
        lda #0                  // alone: the clock counts up from 0
        ldy netMode
        beq !+
        lda #TIME0
!:      sta timeS
        lda #50
        sta timeF
        lda #0
        sta zFr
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
#if SHOT
        lda #<SHOT_Z            // the test build may start elsewhere on the lap
        clc
        adc zLo
        sta zLo
        lda #>SHOT_Z
        adc zHi
        and #$1f
        sta zHi
#endif
        rts
}

// =====================================================================
//  Game tick (deterministic: input -> state)
// =====================================================================
tick: {
        inc tickCnt
#if SHOT
        inc shotT               // the test build counts every tick
        bne !+
        inc shotT+1
!:
#endif
        jsr flow                // countdown, finish, demo: C set = no race tick
        bcc !+
        rts
!:      lda netMode             // a network game: netTick filled kIn
        bne !+
#if SHOT
        jsr shotJoy
#else
        lda $dc00
        eor #$ff
        and #$1f
#endif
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
        lda netMode             // alone: the clock was the race time, done at once
        beq !+
        lda timeS
        bne sw
!:      inc doneCnt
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
        lda netMode             // alone: the clock shows the race time, no points
        beq kt1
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
        lda netMode             // alone on the track: the clock counts up, no time limit
        bne tDown
        php
        sei
        sed
        lda timeS
        clc
        adc #1
        cmp #$60                // minutes and seconds
        bcc !+
        inc timeM
        lda #0
!:      sta timeS
        cld
        plp
        jmp tOk
tDown:  php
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
        // --- off road: |px| > HALFW+2 brakes hard (not in the air)
        lda jumpT
        bne onRoad
        lda pxHi
        bpl !+
        eor #$ff
        clc
        adc #1
!:      cmp #HALFW+3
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
        // centrifugal: grows with the square of the speed. At top speed in a
        // sharp curve it beats full steering: brake before the bend.
        // f = |curve| * sq(speed) (1/256 px per tick), sq(5) = 38
        lda spdLo
        lsr
        lsr
        lsr
        lsr
        lsr
        sta tLo
        lda spdHi
        asl
        asl
        asl
        ora tLo                 // speed * 8 (0..55)
        tax
        lda #0
        sta tLo
        sta tHi
        lda curve
        bpl !+
        eor #$ff
        clc
        adc #1
!:      tay
        beq fDone
!:      lda tLo
        clc
        adc sqTab,x
        sta tLo
        bcc !+
        inc tHi
!:      dey
        bne !--
        lda curve               // the sign of the curve
        bpl fDone
        lda #0
        sec
        sbc tLo
        sta tLo
        lda #0
        sbc tHi
        sta tHi
fDone:  lda pxLo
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
        lda kSpH,x              // speeding up as the player does, to its top speed
        cmp kTgH,x
        bcc acc
        bne run
        lda kSpL,x
        cmp kTgL,x
        bcs run
acc:    lda kSpL,x
        clc
        adc #$06
        sta kSpL,x
        bcc run
        inc kSpH,x
run:    lda kZf,x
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
        cmp #4                  // (the first time over the line starts lap 1)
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
        // slow down for the sharpest curve in the next 6 steps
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
        lda #0
        sta t2Lo                // the largest |curve|
        ldy #6
cl:     inc tHi
        lda tHi
        and #127
        tax
        lda trackCurve,x
        bpl !+
        eor #$ff
        clc
        adc #1
!:      cmp t2Lo
        bcc !+
        sta t2Lo
!:      dey
        bne cl
        ldx t2Lo
        lda spdHi
        cmp vLim,x
        bcc vOk
        beq vCoast
        lda #$02                // too fast: brake
        sta joy
        bne vOk
vCoast: lda #0
        sta joy
vOk:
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
        lda #$61                // the engine through the filter (resonance 6)
        sta $d417
        lda #$1f
        sta $d418               // low pass, volume 15
        lda #$30                // a fixed cutoff: the engine's buzz filtered off
        sta $d416
        lda #$04
        sta $d403               // engine: pulse 25%
        lda #$00
        sta $d405
        lda #$70                // (sustain 7: under the effects and the music)
        sta $d406
        lda #$41                // engine: pulse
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
        // engine: a low pulse wave in three gears (about 35-95 Hz): within
        // a gear the pitch climbs with the speed, at a shift it drops back.
        // No vibrato; a little grit from the pulse width changing per tick.
        // pitch = base + d + d >> k, d = speed - the gear's start
        ldx #2
gl:     lda spdLo
        sec
        sbc gearSL,x
        sta engT
        lda spdHi
        sbc gearSH,x
        bcs !+
        dex
        bpl gl
!:      sta engT+1
        sta engT+3
        lda engT
        sta engT+2
        ldy gearK,x
        beq !+
sh:     lsr engT+3
        ror engT+2
        dey
        bne sh
!:      lda engT
        clc
        adc engT+2
        sta engT
        lda engT+1
        adc engT+3
        tay
        lda engT
        clc
        adc gearBL,x
        sta $d400
        tya
        adc gearBH,x
        sta $d401
        lda tickCnt             // pulse width $0400 / $0480 in turn
        and #1
        ror
        ror
        sta $d402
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

// (the engine's tables, engT and gear*, are in music.asm: room after the music player)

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
#if PROF
        jsr profStart
#endif
        // the camera stays put while the kart is on the road (the kart moves
        // across the screen, the road needs no redraw); beyond CAMFREE it follows
        lda pxHi
        bmi cNeg
        sec
        sbc #CAMFREE
        bcs cSet
        lda #0
        beq cSet
cNeg:   clc
        adc #CAMFREE
        bcc cSet
        lda #0
cSet:   sta camX
        lda #0                  // kart tracks are flat: no hill crest hides the road
        sta cutL
        lda frameCnt
        lsr
        lsr
        and #1
        sta anim
        jsr buildList
#if PROF
        ldx #0
        jsr profMark
#endif
        jsr roadGeom            // centre and edges per row boundary (the sprites need them)
#if PROF
        ldx #1
        jsr profMark
#endif
        jsr roadRows
#if PROF
        ldx #2
        jsr profMark
#endif
        jsr drawSky
#if PROF
        ldx #3
        jsr profMark
#endif
        jsr panelIcons          // the karts on the map, every frame
        inc hudCnt              // HUD: 2 renders (both buffers) out of 8
        lda hudCnt
        and #6
        bne !+
        jsr drawHud
#if PROF
        ldx #4
        jsr profMark
#endif
!:
#if PROF
        jsr drawSprites
        ldx #5
        jmp profMark
#else
        jmp drawSprites
#endif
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
fnx:    inx
        iny
        cpy #NFIX
        bne fe
        lda #0
        sta Lline,x
        stx gt
        jsr stripes             // the red and white stripes on the edges (road.asm)
        ldx gt
        jmp startLine           // (road.asm)
}

#import "road.asm"
#import "panel.asm"

// One slanted edge. In: aLo/aHi (top position), dd (change over the row),
// Y = row*2+side. Draws its cells, out: ncs/nce = [first, end) clamped 0..40
.macro slopeEdge() {
        lda dd                  // clamp d into the range this row was built for
        eor #$80
#if DSTAT
        cmp dsMin,y             // (test: the range each row really needs)
        bcs !+
        sta dsMin,y
!:      cmp dsMax,y
        bcc !+
        sta dsMax,y
!:
#endif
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
        lda #$18
        sta L16+FX_ROAD,y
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
!:      copyRow(SCREEN0+3*40, skyMap+3*128)
        rts
s1:     copyRow(SCREEN1+3*40, skyMap+3*128)
        rts
}
copyMid: {
        lda back
        beq !+
        jmp s1
!:      copyRow(SCREEN0+2*40, skyMap+2*128)
        rts
s1:     copyRow(SCREEN1+2*40, skyMap+2*128)
        rts
}
copyFar: {
        lda back
        beq !+
        jmp s1
!:      copyRow(SCREEN0+0*40, skyMap)
        copyRow(SCREEN0+1*40, skyMap+128)
        rts
s1:     copyRow(SCREEN1+0*40, skyMap)
        copyRow(SCREEN1+1*40, skyMap+128)
        rts
}
.macro copyRow(screen, map) {
        .for (var c=0; c<40; c++) {
            lda map+c,x
            sta screen+c
        }
}

// the player's pose follows the sideways velocity: hard left, left,
// straight, right, hard right; returns X = pose*2 + frame for pOvL..pMcR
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
// per pose*2 + frame: the hires layer (sprites 0, 1) and the multicolour
// layer (2, 3); only the straight pose has a second tread frame
pOvL:   .fill 10, pSpr(2*floor(i/2))
pOvR:   .fill 10, pSpr(2*floor(i/2)+1)
pMcL:   .fill 10, i==5 ? pSpr(20) : pSpr(10+2*floor(i/2))
pMcR:   .fill 10, i==5 ? pSpr(21) : pSpr(11+2*floor(i/2))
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
        sta shadow+0,x          // sprites 0 and 2: the left half
        sta shadow+4,x
        clc
        adc #24
        sta shadow+2,x          // sprites 1 and 3: the right half
        sta shadow+6,x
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
!:      lda msb                 // the same for sprites 2 and 3
        asl
        asl
        ora msb
        sta msb
        lda #KARTY              // on the ground; up in a jump (network game: pads)
        sec
        ldy jumpT
        sbc jumpH,y
        sta shadow+1,x
        sta shadow+3,x
        sta shadow+5,x
        sta shadow+7,x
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
        sta shadow+20,x         // the bodywork (hires layer)
        sta shadow+21,x
        lda #11                 // tyres and metal (multicolour layer)
        sta shadow+22,x
        sta shadow+23,x
        jsr pTurn
        ldy #0
        lda pOvL,x
        sta (dst),y
        iny
        lda pOvR,x
        sta (dst),y
        iny
        lda pMcL,x
        sta (dst),y
        iny
        lda pMcR,x
        sta (dst),y
        lda #15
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
        jsr mapSprites          // the start light first: it keeps slot 1 at the top
        jsr drawObjects
        ldx shBase
        lda msb
        sta shadow+16,x
        lda ena
        sta shadow+17,x
        lda expo
        sta shadow+18,x
        lda #$fc                // multicolour: all but the kart's hires layer,
        ldy lightOn             // and the rod and the lit lamps of the starter
        beq !+
        lda #$9c
!:      sta shadow+19,x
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
        beq f0s
        bcc f0s
f1t:    cmp sTop1
        beq f1s
        bcc f1s
skip:   jmp again
f0s:    pha                     // slot 0 only below the starter (in the start)
        lda lightOn
        beq f0p
        lda oTop
        cmp #FIGY+42+MUXGAP
        bcs f0p
        pla
        jmp f1t
f0p:    pla
        jmp f0
f1s:    lda lightOn             // slot 1 only below the start light
        beq f1
        lda oTop
        cmp #LIGHTY+42+MUXGAP
        bcc skip
        bcs f1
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
        lda lightOn             // the starter and the light: the first uses
        beq !+
        lda #FIGY+42
        sta sTop0
        lda #LIGHTY+42
        sta sTop1
!:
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
fixLine:     .byte 28, 44, 60, 66, 74, HORIZON-1, HORIZON+31, HORIZON+SWITCHL
fix21:       .byte 6, 4, 10, 11, 9, 8, 8, 8
fix22:       .byte 11, 11, 11, 11, 11, 12, 12, 12
fix23:       .byte 9, 9, 9, 8, 8, 10, 10, 10
// $d018 per entry: 0 = keep, bit 0 = an entry at the end of its line (also with
// a charset switch: the road's first char row)
fix18:       .byte 0, 1, 0, 1, 1, [[[SLOPECS0-$4000]/$800]<<1] | 1, [[SLOPECS1-$4000]/$800]<<1, [[SLOPECS2-$4000]/$800]<<1

// autopilot: the speed (spdHi) not to exceed for a curve of this size
vLim:        .fill 17, i < 10 ? 7 : [i < 14 ? 4 : 3]
// centrifugal force per unit of curve: 1.536 * (speed*8)^2 / 64 (speed 5: 38)
sqTab:       .fill 64, round(1.536*i*i/64)
rowLo:       .fill 25, <[SCREEN0+i*40]
rowHi:       .fill 25, >[SCREEN0+i*40]

// opponents: ZEK-9, VARA, GLORB
// per kart: grid (place on the lap, x), the computer's speed, colour, cell bit.
// The grid is behind the start/finish line, in two columns: the first time
// over the line starts lap 1, the fourth is the finish.
.const GRIDBACK = List().add(190, 190, 130, 130).lock()   // two rows of two
gridL:       .fill 4, <[$2000-GRIDBACK.get(i)]
gridH:       .fill 4, >[$2000-GRIDBACK.get(i)]
gridX:       .byte 28, [-28 & $ff], 28, [-28 & $ff]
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

pBaseLo:     .fill NROWS, <[pShift+i*128]
pBaseHi:     .fill NROWS, >[pShift+i*128]
zlo:         .fill NLINES, round(KZ/[i+1]) & $ff
.function lineR(l) { .if (((HORIZON+l) & 7) == 3) .return HORIZON+l+1
    .return HORIZON+l }
lineRas:     .fill NLINES, lineR(i)

// distance (D/2) -> road line, $ff = not visible. The nearest lines are
// held at LSPRMAX: a sprite reaching down to the raster line before the
// panel would steal the cycles of its timed split (the panel's first row
// would then show the wrong screen).
.const LSPRMAX = PLINE-3-HORIZON
lineFromD:
.for (var i=0; i<256; i++) {
    .var d = i*2+1
    .var l = round(KZ/d) - 1
    .if (d < 78 || l > NLINES-1 || l < 8) {
        .byte $ff
    } else {
        .byte min(l, LSPRMAX)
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

#if DETTEST
.assert "the code ends below the determinism test", * <= $3f80, true
#endif
*=$c000 "Big tables"
// the stripes on the edges: half the distance per road line, and per value
// the first road line (from STRIPEL on) that is nearer
hD2:         .fill NLINES, round(KZ/[i+1]/2)
.function firstBelow(v) {
    .for (var l=STRIPEL; l<NLINES; l++) .if (round(KZ/[l+1]/2) < v) .return l
    .return $ff
}
firstBelow2: .fill 256, firstBelow(i)
// road.asm: 4.5 k and 8 k for a road curve k = -32..32 (index k + 32)
k45L:        .fill 65, <floor(4.5*[i-32])
k45H:        .fill 65, >floor(4.5*[i-32])
k8L:         .fill 65, <[8*[i-32]]
k8H:         .fill 65, >[8*[i-32]]
// road.asm (startLine): // road line for a distance 4*i+2 (NLINES: under the kart, $ff: beyond row 1)
.function lnFor(i) {
    .var l = round(KZ/[4*i+2]) - 1
    .if (l >= NLINES) .return NLINES
    .if (l < 8) .return $ff
    .return l
}
lnD4:        .fill 256, lnFor(i)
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

#import "music.asm"             // title music player code (up to $CE7F)

*=ROADCS "Road charset"
             .fill 2048, CSDATA.get(i)

// ---------------------------------------------------------------------
//  Sprites: hover kart seen from behind, scaled copies made here
//  . = transparent  a = black outline  b = racer colour  c = yellow glow
// ---------------------------------------------------------------------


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

// the starter (an alien of our own on a hover saucer) and its rod
.var figArt = List().add(
    "..y......y..",
    "..k......k..",
    "...k....k...",
    "....gggg....",
    "..gggggggg..",
    ".gggyyyyggg.",
    ".ggyykkyygg.",
    ".ggyykkyygg.",
    ".gggyyyyggg.",
    "..ggkkkkgg..",
    "...gggggg..g",
    "..gggggggggg",
    "..gggggggg..",
    "kkkkkkkkkkkk",
    "kykkykkykkyk",
    "kkkkkkkkkkkk",
    ".kkkkkkkkkk.",
    "...kkkkkk...",
    "....y..y....",
    "............",
    "............").lock()
.function figByte(y, b) {
    .var v = 0
    .for (var m=0; m<4; m++) {
        .var c = figArt.get(y).charAt(b*4+m)
        .eval v = v*4 + [c=='k' ? 1 : [c=='g' ? 2 : [c=='y' ? 3 : 0]]]
    }
    .return v
}
// the rod: from the hand to a tip above the light's centre, then the line
.var rodBits = List()
.for (var i=0; i<21*24; i++) .eval rodBits.add(0)
.function rodSet(x, y) { .if (x>=0 && x<24 && y>=0 && y<21) .eval rodBits.set(y*24+x, 1)
    .return 0 }
.const RHX = round([FIGX+46-RODX]/2)
.const RHY = round([FIGY+21-RODY]/2)
.const RTX = round([LIGHTX+26-RODX]/2)
.const RTY = 2
.for (var k=0; k<=40; k++) .eval rodSet(round(RHX + [RTX-RHX]*k/40), round(RHY + [RTY-RHY]*k/40))
.for (var y=RTY; y<round([LIGHTY-RODY]/2); y++) .eval rodSet(RTX, y)
.function rodByte(y, b) {
    .var v = 0
    .for (var x=0; x<8; x++) .eval v = v*2 + rodBits.get(y*24+b*8+x)
    .return v
}
*=FIGSPR "Starter sprites"
        .fill 63, figByte(floor(i/3), mod(i,3))
        .byte 0
        .fill 63, rodByte(floor(i/3), mod(i,3))
        .byte 0
    emitPlayer(6)                   // (at $4880: room in slope charset 1)
#import "musictab.asm"          // title music tables and state ($48C0-$49FF)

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
//  Slanted road edges (rows 0-12): generated slope charsets and tables
//  An edge is grass (%00) | a white line (%10: $d023, one colour per track) | asphalt (%01)
// =====================================================================
.function bScale(b) { .return [8*b+1]/NLINES }          // scale at row boundary b
.function rowW(r) { .return 1 }                         // edge line width: thin everywhere (codes)
.function rowSL(r) { .return 2 }                        // raster lines per step of the edge (1 needs too many codes)
// edge change per row the tables are built for (left side; right = mirrored)
.var dLoL = List().add(-17,-17,-17,-15,-17,-15,-15,-14,-13,-13,-14,-12,-10).lock()
.var dHiL = List().add(  9,  8,  7,  7,  7,  7,  6,  5,  5,  4,  5,  5, 4).lock()
.function sideLo(r, s) { .return s==0 ? dLoL.get(r) : -dHiL.get(r) }
.function sideHi(r, s) { .return s==0 ? dHiL.get(r) : -dLoL.get(r) }
.for (var r=0; r<13; r++) .if (dHiL.get(r)-dLoL.get(r)+1 > 32) .error "slope range too wide for row " + r
.function rowBand(r) { .return r<4 ? 0 : [r<9 ? 1 : 2] }

.define SL_CS, SL_POOL, SL_RECOFS, SL_SUBOFS {
    .var SL_CS = List()
    .for (var i=0; i<3*2048; i++) .eval SL_CS.add(0)
    .var codeMap = List()
    .var nextCode = List()          // (here: one more than the highest code used)
    .var usedB = List()             // per charset: the codes taken
    .for (var b=0; b<3; b++) {
        .var h = Hashtable()
        .eval h.put("0,0,0,0,", 0)
        .eval h.put("85,85,85,85,", $55)
        .for (var l=0; l<8; l++) .eval SL_CS.set(b*2048 + $55*8 + l, $55)
        .eval codeMap.add(h)
        .eval nextCode.add(1)
        .var u = Hashtable()
        .eval u.put("0", 1)
        .eval u.put("85", 1)
        .eval usedB.add(u)
    }
    .var SL_POOL = List()
    .var SL_RECOFS = List()
    .var SL_SUBOFS = List()
    .var recSeen = Hashtable()
    .for (var r=0; r<13; r++) {
        .for (var s=0; s<2; s++) {
            .eval SL_SUBOFS.add(SL_RECOFS.size())
            .if (true) {
                .var band = rowBand(r)
                .var h = codeMap.get(band)
                .var w = rowW(r)
                .for (var d=sideLo(r,s); d<=sideHi(r,s); d++) {
                    .for (var f=0; f<4; f++) {
                        // per step k (rowSL raster lines) the line runs from the edge
                        // at the step's top to the edge at its bottom: one unbroken line,
                        // also where the edge is nearly flat. Far rows (w = 1):
                        // just that, at least one pixel wide, so that a distant
                        // line stays thin; nearer rows: plus w, thicker towards
                        // the kart
                        .var xs = List()
                        .var xe = List()
                        .var rmin = 999
                        .var rmax = -999
                        .var sl = rowSL(r)
                        .for (var k=0; k<8/sl; k++) {
                            .var xa = f + floor(d*sl*k/8)
                            .var xb = f + floor(d*sl*[k+1]/8)
                            .var x0 = min(xa, xb)
                            // (at the steepest slope of a row's range the game may
                            // have cut the slope: there the first and last step keep
                            // the width on top, to meet the next row)
                            .var cut = d == sideLo(r,s) || d == sideHi(r,s)
                            .var inner = !cut || [k > 0 && k < 8/sl-1]
                            .var wk = w
                            .var x1 = wk == 1 && inner ? max(max(xa, xb), x0+1) : max(xa, xb) + wk
                            .eval xs.add(x0)
                            .eval xe.add(x1)
                            .eval rmin = min(rmin, x0)
                            .eval rmax = max(rmax, x1)
                        }
                        .var j0 = floor(rmin/4)
                        .var j1 = floor([rmax-1]/4)
                        .var rec = List().add(j0 & $ff, j1-j0+1)
                        .var rkey = "" + j0 + ":"
                        .for (var j=j0; j<=j1; j++) {
                            .var bytes = List()
                            .var key = ""
                            .for (var k=0; k<8/sl; k++) {
                                .var v = 0
                                .for (var p=0; p<4; p++) {
                                    .var x = 4*j+p
                                    .var m = 0
                                    .if (s == 0) {
                                        // left: grass | white line | road
                                        .eval m = x < xs.get(k) ? 0 : [x < xe.get(k) ? 2 : 1]
                                    } else {
                                        // right: road | white line | grass
                                        .eval m = x < xs.get(k) ? 1 : [x < xe.get(k) ? 2 : 0]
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
                                // The first row after a charset switch (4: line 115,
                                // 9: line 155): a code whose top pixel line is the
                                // same in the charset before. Sprite DMA can push the
                                // switch past the badline; then that line is drawn
                                // with the old charset and still looks right.
                                .eval code = -1
                                .var ub = usedB.get(band)
                                .if (r == 4 || r == 9) {
                                    .var ua = usedB.get(band-1)
                                    .for (var c=1; c<256 && code<0; c++) {
                                        .if (!ub.containsKey("" + c) && ua.containsKey("" + c)
                                             && SL_CS.get([band-1]*2048 + c*8) == bytes.get(0)) .eval code = c
                                    }
                                    .if (code < 0) {
                                        // none: a code free in both, the pattern in both
                                        .for (var c=1; c<256 && code<0; c++) {
                                            .if (!ub.containsKey("" + c) && !ua.containsKey("" + c)) .eval code = c
                                        }
                                        .eval ua.put("" + code, 1)
                                        .eval nextCode.set(band-1, max(nextCode.get(band-1), code+1))
                                        .for (var l=0; l<8; l++) .eval SL_CS.set([band-1]*2048 + code*8 + l, bytes.get(floor(l/sl)))
                                    }
                                } else {
                                    .for (var c=1; c<256 && code<0; c++) .if (!ub.containsKey("" + c)) .eval code = c
                                }
                                .if (code < 0) .error "slope charset " + band + " full"
                                .eval ub.put("" + code, 1)
                                .eval nextCode.set(band, max(nextCode.get(band), code+1))
                                .eval h.put(key, code)
                                .for (var l=0; l<8; l++) .eval SL_CS.set(band*2048 + code*8 + l, bytes.get(floor(l/sl)))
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
    .for (var b=0; b<3; b++) .print "slope charset " + b + ": codes up to " + nextCode.get(b) + ", " + [usedB.get(b).keys().size()-2] + " used"
    .if (nextCode.get(0) > [$6d80-SLOPECS0]/8) .error "slope charset 0 runs into the player's sprites"
    .if (nextCode.get(1) > [$7600-SLOPECS1]/8) .error "slope charset 1 runs into the player's sprites"
    .if (nextCode.get(2) > [LIGHTSPR-SLOPECS2]/8) .error "slope charset 2 runs into the light sprite"
    .print "slope records: " + SL_RECOFS.size() + ", pool " + SL_POOL.size() + " bytes"
}

*=SLOPECS0 "Slope charsets"
             .fill $6d80-SLOPECS0, SL_CS.get(i)
    .for (var i=0; i<6; i++) emitPlayer(i)          // the player's kart (kart.asm)
             .fill OPPTURN2-$6f00, SL_CS.get($6f00-SLOPECS0+i)
    emitKart(kR1A, 1.0, 24, 12)
    emitKart(kR1A, 0.75, 24, 0)
    emitKart(kR1A, 0.75, 24, 12)
             .fill $7600-$7000, SL_CS.get(2048+i)
    .for (var i=7; i<14; i++) emitPlayer(i)
             .fill $7800-$77c0, SL_CS.get(2048+$7c0+i)
             .fill $7e00-$7800, SL_CS.get(4096+i)
    .for (var i=14; i<17; i++) emitPlayer(i)
             .fill PBUF-$7ec0, SL_CS.get(4096+$6c0+i)
    .for (var i=17; i<21; i++) emitPlayer(i)
*=$67c0 "Player sprite"
    emitPlayer(21)

*=$8000 "Slope tables"
rowWT:       .fill 13, rowW(i)
halfB:       .fill 14, round(HALFW*bScale(i))
dLoB:        .fill 26, sideLo(floor(i/2), i&1) + 128
dHiB:        .fill 26, sideHi(floor(i/2), i&1) + 128
subL:        .fill 26, <[slRecPairs + 2*SL_SUBOFS.get(i)]
subH:        .fill 26, >[slRecPairs + 2*SL_SUBOFS.get(i)]
hiBits:      .byte $00, $40, $80, $c0
.function psSign(k, b) { .if (psVal(k, b) < 0) .return $ff
    .return 0 }
.function recByte(i) {
    .var adr = slPool + SL_RECOFS.get(floor(i/2))
    .if ([i&1] == 0) .return <adr
    .return >adr
}
.function psVal(k, b) { .return max(-128, min(127, round(2*[k-32]*bScale(min(b,13))))) }
.align $100
psLoT:       .fill 64*16, psVal(floor(i/16), i&15) & $ff     // camX/2 + 32 (0..63)
psHiT:       .fill 64*16, psSign(floor(i/16), i&15)
slRecPairs:  .fill 2*SL_RECOFS.size(), recByte(i)
slPool:      .fill SL_POOL.size(), SL_POOL.get(i)

#import "front.asm"
#if SHOT
#import "shot.asm"
#endif
#if NET
#import "netgame.asm"
#else
#import "vdc.asm"
#endif
