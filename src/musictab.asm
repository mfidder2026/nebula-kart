// =====================================================================
//  NEBULA KART - title music: tables, instruments and player state
//  (in the free part of the old HUD charset, after the starter sprites)
// =====================================================================
.function noteReg(n) { .return round(440 * pow(2, [n-69]/12) * 16777216 / 985248) }
topLo:       .fill 12, <noteReg(84+i)
topHi:       .fill 12, >noteReg(84+i)
sidOff:      .byte 0, 7, 14
triTab:      .byte 0, 1, 2, 1, 0, $ff, $fe, $ff
chords:      .byte 0, 3, 7, 0, 4, 7

// instruments: AD, SR, waveform, pulse width/16, pulse speed (drum: pitch fall),
// vibrato shift (drum: second waveform), flags (1 drum, 2 arpeggio, 4 dive),
// parameter (drum: start pitch, arpeggio: chord, dive: speed)
//                  bass  lead stacc  dive arpMi arpMa  kick snare   hat
iAD:         .byte  $08,  $09,  $06,  $09,  $00,  $00,  $08,  $08,  $02
iSR:         .byte  $a8,  $a9,  $50,  $a9,  $a0,  $a0,  $00,  $00,  $00
iWv:         .byte  $41,  $41,  $41,  $41,  $41,  $41,  $41,  $81,  $81
iPw:         .byte  $40,  $80,  $50,  $80,  $20,  $20,  $80,  $80,  $80
iPs:         .byte  $10,  $20,  $40,  $20,  $0c,  $0c,  $03,  $06,  $00
iVb:         .byte    0,    6,    0,    6,    0,    0,  $41,  $81,  $81
iFx:         .byte    0,    0,    0,    4,    2,    2,    1,    1,    1
iPa:         .byte    0,    0,    0,   90,    0,    3,  $20,  $d0,  $f0


// ---------------------------------------------------------------------
//  Player state (three voices each)
// ---------------------------------------------------------------------
vOrd:  .fill 3, 0
vTr:   .fill 3, 0
vPl:   .fill 3, 0
vPh:   .fill 3, 0
vDur:  .fill 3, 0
vTk:   .fill 3, 0
vIns:  .fill 3, 0
vNote: .fill 3, 0
vFx:   .fill 3, 0
vF:    .fill 3, 0
vAc:   .fill 3, 0
vDl:   .fill 3, 0
vDh:   .fill 3, 0
vPwl:  .fill 3, 0
vPwh:  .fill 3, 0
vDrum: .fill 3, 0
vWav:  .fill 3, 0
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
.assert "music tables fit below the object sprites", * <= OBJSPR, true
