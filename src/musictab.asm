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
// ---------------------------------------------------------------------
//  The tune (A minor). Patterns: iN instrument, dN length in sixteenths,
//  a note name (C4 = MIDI 60) or r for a rest. Order lists: transpose/pattern.
// ---------------------------------------------------------------------
.function ntOf(s) {
    .var l = s.charAt(0)
    .var v = 0
    .if (l == "D") .eval v = 2
    .if (l == "E") .eval v = 4
    .if (l == "F") .eval v = 5
    .if (l == "G") .eval v = 7
    .if (l == "A") .eval v = 9
    .if (l == "B") .eval v = 11
    .var i = 1
    .if (s.charAt(1) == "#") {
        .eval v = v + 1
        .eval i = 2
    }
    .return v + 12 * [s.substring(i, i+1).asNumber() + 1]
}
.function tokens(s) {
    .var out = List()
    .var tok = ""
    .for (var i=0; i<=s.size(); i++) {
        .var c = " "
        .if (i < s.size()) .eval c = s.charAt(i)
        .if (c == " ") {
            .if (tok.size() > 0) .eval out.add(tok)
            .eval tok = ""
        } else {
            .eval tok = tok + c
        }
    }
    .return out
}
.function patBytes(s) {
    .var t = tokens(s)
    .var out = List()
    .for (var i=0; i<t.size(); i++) {
        .var k = t.get(i)
        .var c = k.charAt(0)
        .if (c == "i") {
            .eval out.add($60 + k.substring(1, k.size()).asNumber())
        } else .if (c == "d") {
            .eval out.add($7f + k.substring(1, k.size()).asNumber())
        } else .if (c == "r") {
            .eval out.add(0)
        } else {
            .eval out.add(ntOf(k))
        }
    }
    .eval out.add($ff)
    .return out
}
// "tr/pat ..." for the intro and the part that repeats
.function ordBytes(intro, loop) {
    .var out = List()
    .var cur = 999
    .for (var part=0; part<2; part++) {
        .var t = tokens(part == 0 ? intro : loop)
        .if (part == 1) .eval cur = 999
        .var lp = out.size()
        .for (var i=0; i<t.size(); i++) {
            .var k = t.get(i)
            .var sl = 0
            .for (var j=0; j<k.size(); j++) .if (k.charAt(j) == "/") .eval sl = j
            .var tr = k.substring(0, sl).asNumber()
            .if (tr != cur) .eval out.add($a0 + tr)
            .eval cur = tr
            .eval out.add(k.substring(sl+1, k.size()).asNumber())
        }
        .if (part == 1) {
            .eval out.add($ff)
            .eval out.add(lp)
        }
    }
    .return out
}

.var ORD = List().add(
    ordBytes("0/0 0/0 -4/0 -2/1",
             "0/0 -4/0 3/0 -2/1 0/0 -4/0 -2/0 -5/1  0/0 -4/0 3/0 -2/1 0/0 -4/0 -2/0 -5/1  5/0 0/0 5/0 -5/1 -4/0 -2/0 0/0 0/1  -4/0 -2/0 -5/0 0/1"),
    ordBytes("-12/6 -12/6 -12/6 -12/6",
             "-12/7 -12/7 -12/8 -12/9"),
    ordBytes("0/2 0/2 -4/4 -2/4",
             "0/3 -4/4 3/4 -2/4 0/3 -4/4 -2/4 -5/5  0/3 -4/4 3/4 -2/4 0/3 -4/4 -2/4 -5/5  5/3 0/3 5/3 -5/4 -4/4 -2/4 0/3 0/3  -4/4 -2/4 -5/3 0/3")
)

.var ordAdr = List()
.for (var v=0; v<3; v++) {
    .eval ordAdr.add(*)
    .var b = ORD.get(v)
    .fill b.size(), b.get(i)
}
ordLo:       .fill 3, <ordAdr.get(i)
ordHi:       .fill 3, >ordAdr.get(i)
.assert "music tables fit below the object sprites", * <= OBJSPR, true
