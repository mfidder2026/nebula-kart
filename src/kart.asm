// =====================================================================
//  The kart, seen from behind: one drawing, 48 x 21 hires pixels
//  (the left half here, mirrored), made into sprites when assembling.
//    .  transparent        k  black ($d025)
//    g  dark grey: tyres and metal (the colour of the player's
//       multicolour sprites)
//    y  yellow ($d026): tail lights, helmet stripe
//    b  bodywork in the racer's colour
//
//  The player's kart is four sprites: two hires sprites (0, 1) with the
//  bodywork in the racer's colour, over two multicolour sprites (2, 3)
//  with the tyres, metal, lights and the black outline. Where the hires
//  layer has a gap, the black below shows: fine panel lines.
//  The rivals are one layer (multicolour, the bodywork in their colour),
//  scaled down by emitKart.
//  Turned poses lean the top of the kart (helmet, front wheels) sideways.
// =====================================================================
.var kartLeft = List().add(
    "....................kkkk",
    "..................kkbbbb",
    ".................kbbbbbb",
    "........kkkkkk...kbbbbyy",
    "........kkggkk...kbbbbyy",
    "........kkkkkk...kbbbbbb",
    "........kkggkk....kkbbbb",
    "........kkkkkk.kkkkkkkkk",
    "..........kkkkkbbbbbbbbb",
    "kkkkkkkkkkbbbkbbbbbbbbbb",
    "kkggggggkkbbbkbbbbbbbbbb",
    "kkkkkkkkkkbbbbkbbbbbbbbb",
    "kkggggggkkbbbbbkkkkkkkkk",
    "kkkkkkkkkkbbbbbbbbbbkkkk",
    "kkggggggkkkkkkkkkkkkkyyy",
    "kkkkkkkkkkggggggyyyykkkk",
    "kkggggggkkggggggyyyykkgg",
    "kkkkkkkkkkkkkkkkkkkkkkkk",
    "kkggggggkk.kkkkkkkkkkkkk",
    "kkkkkkkkkk..............",
    "..kkkkkkkkkkkkkkkkkkkkkk").lock()

.function kartFull() {
    .var rows = List()
    .for (var y=0; y<21; y++) {
        .var l = kartLeft.get(y)
        .var r = l
        .for (var x=23; x>=0; x--) .eval r = r + l.charAt(x)
        .eval rows.add(r)
    }
    .return rows
}
// lean the top s*2 pixel pairs sideways (s < 0: to the left)
.function kartLean(rows, s) {
    .var out = List()
    .for (var y=0; y<21; y++) {
        .var sh = 2*round(s*max(0, 13-y)/7)
        .var r = rows.get(y)
        .var n = ""
        .for (var x=0; x<48; x++) {
            .var sx = x - sh
            .if (sx >= 0 && sx < 48) .eval n = n + r.charAt(sx)
            else .eval n = n + "."
        }
        .eval out.add(n)
    }
    .return out
}
// the other tread phase: the rear tyres' rows move down by one
.function kartTread(rows) {
    .var out = List()
    .for (var y=0; y<21; y++) {
        .var r = rows.get(y)
        .if (y >= 10 && y <= 18) {
            .var up = rows.get(y-1)
            .var n = ""
            .for (var x=0; x<48; x++) {
                .if ((x >= 2 && x < 8) || (x >= 40 && x < 46)) .eval n = n + up.charAt(x)
                else .eval n = n + r.charAt(x)
            }
            .eval r = n
        }
        .eval out.add(r)
    }
    .return out
}
// a rival: 24 multicolour pixels in the a/b/c keys of emitKart
.function kartRival(rows) {
    .var out = List()
    .for (var y=0; y<21; y++) {
        .var r = rows.get(y)
        .var n = ""
        .for (var x=0; x<24; x++) {
            .var p = r.substring(2*x, 2*x+2)
            .var c = "."
            .if (p.charAt(0)=='y' || p.charAt(1)=='y') .eval c = "c"
            else .if (p.charAt(0)=='b' || p.charAt(1)=='b') .eval c = "b"
            else .if (p != "..") .eval c = "a"
            .eval n = n + c
        }
        .eval out.add(n)
    }
    .return out
}
.var kartBase = kartFull()
.var kartA = kartRival(kartBase)
.var kartB = kartRival(kartTread(kartBase))
.var kL1A  = kartRival(kartLean(kartBase, -1))
.var kR1A  = kartRival(kartLean(kartBase, 1))

// the player's 22 sprites: hires layer per pose 0-4 (hard left .. hard
// right), L and R half (0-9); multicolour layer the same (10-19); the
// multicolour layer of the straight pose in the other tread phase (20, 21)
.var playerRows = List()
.for (var p=0; p<5; p++) .eval playerRows.add(kartLean(kartBase, p-2))
.var playerTread = kartTread(kartBase)
.macro emitPlayer(i) {
    .var hires = i < 10
    .var k = i < 10 ? i : i-10
    .var rows = k < 10 ? playerRows.get(floor(k/2)) : playerTread
    .var x0 = mod(k, 2)*24
    .for (var y=0; y<21; y++) {
        .var r = rows.get(y)
        .for (var b=0; b<3; b++) {
            .var v = 0
            .if (hires) {
                .for (var x=0; x<8; x++) .eval v = v*2 + [r.charAt(x0+b*8+x)=='b' ? 1 : 0]
            } else {
                .for (var x=0; x<4; x++) {
                    .var c0 = r.charAt(x0+b*8+2*x)
                    .var c1 = r.charAt(x0+b*8+2*x+1)
                    .var m = 0
                    .if (c0=='y' || c1=='y') .eval m = 3
                    else .if (c0=='g' || c1=='g') .eval m = 2
                    else .if (c0!='.' || c1!='.') .eval m = 1
                    .eval v = v*4 + m
                }
            }
            .byte v
        }
    }
    .byte 0
}
// where the 22 sprites live: gaps in the video bank (the unused codes at
// the end of the three slope charsets, PBUF, $67c0 after the work RAM, and
// $4880 in the old HUD font)
.var playerAdr = List().add($6d80, $6dc0, $6e00, $6e40, $6e80, $6ec0,
    $4880, $7600, $7640, $7680, $76c0, $7700, $7740, $7780,
    $7e00, $7e40, $7e80, $7f00, $7f40, $7f80, $7fc0, $67c0).lock()
.function pSpr(i) { .return [playerAdr.get(i)-$4000]/64 }
