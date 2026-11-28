# What Pitstop II does differently

Notes from studying Pitstop II (Epyx, 1984) as a reference for how a C64 racer should feel.
The snapshot and the online patches live in
[Commodore64_Gameserver/games/pitstop2](https://github.com/mfidder2026/Commodore64_Gameserver/tree/main/games/pitstop2).
Only the techniques matter here: Nebula Kart keeps its own graphics, names and tracks.

This study followed a test on a C64 Ultimate. Nebula Kart felt too coarse and too big, and
steering in curves felt strange.

## Screen

- **Multicolour text mode, like ours:**
  - charset at `$C800`, screen at `$C000`, 38-column mode;
  - two views of 12 character rows each: 2 rows of sky and hills, 9 rows of road, 1 row of HUD.
- **The road never shifts sideways.** It is always centred, and the **car moves across the
  screen** when you steer. Only the curves change the road's shape.
- **Precomputed road shapes:**
  - The road is one of about 31 screen layouts, one per curve state.
  - `$408D` copies a layout into the view only when the curve state changes.
  - So most frames draw no road at all.
- **Motion without colour bands:**
  - The grass is one flat colour.
  - The road shows speed through the red/white rumble blocks and the dashed centre line, done by
    changing character definitions.
  - Nebula Kart instead changes `$D021`-`$D023` per raster line, which gives wide alternating
    bands over the whole screen width.

## Sprites

- **Sprites are not expanded.** A car is three multicolour sprites side by side:
  - wide (about 60 pixels) but low;
  - finely detailed: one multicolour pixel is 2 screen pixels wide.
- **Nebula Kart's kart is too big and too coarse:** one sprite expanded in both directions,
  48 x 42 pixels, with multicolour pixels 4 screen pixels wide. The roadside objects use the
  same doubling at short range.

## Steering (logic block `$3835-$3EC9`)

| | Pitstop II | Nebula Kart now |
|---|---|---|
| Steering | Builds up a lateral **velocity** (`$70/$6E`): +0.75 per tick while held, up to 17. A quick reversal when you change direction. | Moves the kart a fixed 1.5 pixels per tick while held, with no build-up. |
| Curve force | The curve value `$6C/$6A` divided by 8, added to the position. Always much smaller than full steering. | `curve x speed x 4 / 256`: up to 1.25 pixels per tick, almost as strong as steering (1.5). |
| What you see | The car slides across a fixed road. | The road shifts under a fixed kart, row by row. |

Nebula Kart's main problem is the curve force: it almost equals the steering force, so in a
sharp curve at speed the kart hardly responds. Pitstop II keeps the curve force at a fraction
of the steering, and the steering has inertia, so it feels smooth but direct.

## Plan for Nebula Kart

1. **Steering:**
   - lateral velocity with build-up and a quick reversal;
   - a curve force of about a third of full steering;
   - steering that works from low speed.
2. **Camera:** let the kart move across the screen, with the road following at half the
   distance. This gives the direct feel of Pitstop II and some of the OutRun look.
3. **Smaller, finer sprites:**
   - a kart of two unexpanded multicolour sprites (48 x 21, low and wide);
   - opponents and roadside objects without expansion, in more pre-scaled sizes.
4. **Road look:**
   - flat grass, or subtle bands in close colours;
   - narrow rumble strips;
   - a dashed centre line that moves with the speed.
5. **Test with a real joystick** on the C64 Ultimate after each step, not only with the
   autopilot.
