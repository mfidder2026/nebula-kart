# Nebula Kart

A pseudo-3D kart racer for the Commodore 64, written in 6502 assembly (Kick Assembler).
Karts race across five alien worlds at a steady 25 frames per second, with parallax skies,
hills, jumps, time gates and a sprite multiplexer for everything along the road.

Nebula Kart has its own theme, characters and tracks. Classic arcade racers such as Buggy Boy
inspired some of the mechanics (time gates, jumps, rocks to avoid), not the graphics, names
or levels.

![title and demo](docs/title.png)

![racing](docs/race.png)

## Play it

Download `nebula-kart.d64` or `nebula-kart.prg` from the [latest release](../../releases/latest).

- **Real C64:** `LOAD"*",8,1` and `RUN`. The program is packed (107 blocks) and unpacks itself
  after loading; a fast loader cartridge or an SD2IEC/Ultimate still helps.
- **VICE:** drag the `.prg` or `.d64` onto `x64sc`, or run `x64sc -autostart nebula-kart.prg`.

Joystick in **port 2**. Fire or up accelerates, down brakes, left and right steer.

## The game

- **A cup of five tracks**, each with its own colour theme and layout:
  - **Dune Run**: a desert with orange mesas and yellow dunes under a purple sky.
  - **Ice Ridge**: white peaks, ice-blue mesas and snow.
  - **Lava Rift**: dark rocks, a red glow and rivers of lava.
  - **Neon Canyon**: a night track with tight S-bends, pink mesas and purple and cyan kerbs.
  - **Moss Moon**: long fast sweepers through green hills under a pale sky.

  ![Neon Canyon and Moss Moon](docs/new-tracks.png)
- **Three laps per track** against three rivals: ZEK-9, VARA and GLORB. You are NOVA.
- **Countdown:** 3-2-1-GO! before every race.
- **The finish:**
  - You get a bonus for your place: 2000, 1000 or 500 points.
  - Every second left on the clock is worth another 100 points.
  - Finish all five tracks for a 5000-point cup bonus.
- **The clock:** you start each track with 30 seconds.
  - **Time gates** (a post on both sides of the road, [picture](docs/gates.png)) add 10 seconds.
  - When the clock runs out, it is game over.
- **Energy cells:**
  - Red, cyan and green cells float on the road.
  - Take them in the order shown top right (`***`) for 500 points and a speed boost.
- **Launch pads and rocks:** a pad throws your kart into the air, over the rock that follows it.
  In the air you cannot hit anything, and your kart's shadow stays on the ground
  ([picture](docs/jump.png)).
- **Hills:** the road disappears behind each crest ([picture](docs/hills.png)). Rivals and
  objects beyond the crest stay hidden until you are over the top. Go over a crest fast and
  your kart makes a little hop.
- **Risk:** hit a roadside object and you spin out. You can also bump into rivals, and driving
  off the road slows you down.
- **Title screen** with music, a high-score table with name entry, and a demo race when nobody
  presses fire.

## Technical notes

- **Road:**
  - The road is built from multicolour characters: every character code *is* its own 4-pixel
    pattern, so drawing a road row means writing bytes.
  - Curves are built the way OutRun builds them (`src/road.asm`). The track is a list of
    64-unit steps, each with a curve, smoothed over four steps so that bends fade in and out.
    From the kart up to the horizon, each road row adds the curve at its own distance to a
    slope, and the slope to a sideways shift. A bend first shows at the horizon and comes
    towards you, and the road under the kart always points straight ahead.
  - Rows 1-12 have slanted edges, drawn with three generated slope character sets
    ([before and after](docs/road-before-after.png)).
  - Every frame shows one whole road: all rows that changed are drawn into the back buffer
    before it is shown. Only the cells that differ from what that buffer showed are written.
  - The display swaps buffers on even frames only, so the game runs at a steady 25 frames per
    second (two game ticks per frame). The raster interrupts for the stripes take about a
    third of the CPU, so 50 complete frames per second do not fit.
  - A dashed centre line and narrow rumble strips use the same colour register, so both move
    with the stripes. The centre line characters sit after the slope codes in each set.
- **Stripes and hills cost no drawing:** a raster interrupt changes `$d021`-`$d023` per line.
  - The stripe edges come from a single lookup table.
  - A hill crest is a colour change: the road above the crest line gets the colour of the far
    land.
- **Parallax sky** ([three moments in a curve](docs/parallax.png)):
  - Mountains, mesas and dunes each have their own fine horizontal scroll (`$d016`), set by the
    raster interrupt at the end of the line above each strip.
  - The layers move at ratios 1:2:8, in curves and when you steer.
- **Handling** (after studying Pitstop II, see [docs/pitstop2-study.md](docs/pitstop2-study.md)):
  - Steering builds up a sideways velocity; reversing is twice as quick, and without steering
    it dies down.
  - The curve pushes the kart outwards with about a third of full steering.
  - The camera stays put while the kart is on the road, as in Pitstop II: the kart moves
    across the screen and steering costs no road drawing. Beyond 56 pixels from the centre
    the camera follows.
- **Sprites:**
  - The kart (`src/kart.asm`) is one drawing of 48 x 21 pixels, seen from behind: helmet,
    front wheels, bodywork, big rear tyres with turning treads, a bumper with tail lights and
    a shadow. The player's kart is four sprites: two hires sprites with the bodywork in the
    racer's colour, over two multicolour sprites with the tyres, metal, lights and the black
    outline. Gaps in the hires layer show the black below as fine panel lines.
  - The kart turns with you: when you steer, it shows its side in five poses (hard left, left,
    straight, right, hard right), following the sideways velocity.
  - Rival karts come in five sizes (two sprites near, one far away). Near rivals turn too: on
    the left of the screen you see their right side, on the right their left side. Roadside
    objects are never expanded.
  - The turned poses lean the top of the kart (helmet, front wheels) sideways. All poses sit in
    the video bank, partly in the unused codes at the end of the slope character sets, so a
    pose change only changes a sprite pointer.
- **Sprite multiplexer** ([objects along the road](docs/roadside.png)):
  - Sprites 4-7 form two slots of a left/right pair. They are reused further down the screen
    for the rival karts, roadside objects, energy cells, pads, rocks, gates and the jump shadow.
  - Rival karts come first: an object only takes the second slot when that leaves room for the
    next rival.
  - The interrupt works through a sorted list of reload lines between the colour changes.
- **Deterministic game logic:**
  - The game runs as a fixed tick in the main loop, and the interrupt only displays.
  - This is the basis for a lockstep network version.
- **Memory:**
  - The front end (title, music, high scores, game flow, tracks) lives at `$ABD0`.
  - The C128 monitor code is stored at `$5000` and `$6000` in the file and copied to `$E000`
    at start.

## C128 race monitor

On a Commodore 128 in C64 mode, the 80-column VDC chip stays reachable at `$D600`. Nebula Kart
checks for a C128 at start (`$D030`) and then uses the 80-column screen as a second monitor:

- the map of the current track;
- the four karts moving on that map;
- the standings, time, score and speed.

On a plain C64 nothing changes. Tested in VICE (`x128 -go64`), not yet on a real C128.

![the race monitor on the 80-column screen](docs/c128-monitor.png)

## Building

You need Java, [Kick Assembler](http://theweb.dk/KickAssembler/) and, to test,
[VICE](https://vice-emu.sourceforge.io/).

```powershell
$env:KICKASS_JAR = "C:\path\to\KickAss.jar"   # or keep it at ..\..\kick\KickAss.jar
$env:VICE_DIR    = "C:\path\to\vice\bin"      # or keep it at ..\..\vice\bin
.\build.ps1 -Disk -Run
```

The build writes:

- `build/race.prg`: the program as assembled;
- `build/nebula-kart.prg`: the same, packed to about half the size (it unpacks itself);
- `build/nebula-kart.d64` with `-Disk`, with the packed program.

Packing uses the LZ packer of
[Commodore64_Gameserver](https://github.com/mfidder2026/Commodore64_Gameserver)
(`framework/c64/packer`) and needs Python and cc65. The build looks for it in `$env:GAMESERVER_DIR`
or `....Commodore64_Gameserver`; without it, the disk gets the unpacked program.

With `-Timing`, the border turns red while the CPU is busy, so you can see how much of each frame
is left.

Test defines (`src/shot.asm`, pass `-define SHOT` and `:NAME=value` to Kick Assembler):

- `SHOT`: straight into a race on track `:SHOT_TRACK=n` with a scripted joystick
  (`:SHOT_PAT=0`: full throttle, hard right and hard left in turn; `1`: the demo's autopilot).
  After `:HALT_AT=n` race ticks the program stops at the label `shot_halt`, so a tool can take
  a screenshot through VICE's remote monitor.
- `PROF` (with `SHOT`): the longest and the total time of each part of the render in cycles
  (CIA 2 timer A), and how many ticks each render took.

## Sources

| File | What |
|---|---|
| `src/race.asm` | Raster interrupts, sprite multiplexer, game tick, sound, HUD, sky |
| `src/road.asm` | The road: OutRun-style curves and drawing the road rows |
| `src/kart.asm` | The kart drawing and the sprites made from it |
| `src/shot.asm` | Test build: scripted races, screenshots and timing |
| `src/front.asm` | Title screen, music, high scores, game flow, the cup, colour themes, track layouts |
| `src/vdc.asm` | The C128 80-column race monitor |
| `src/netgame.asm`, `src/netgame.inc` | The network build (`-define NET`) for Commodore64_Gameserver |
| `tools/pack.py` | Packs the program with the packer of Commodore64_Gameserver |

## Network play: up to four C64s

![four C64s in one race, each from its own kart](docs/network-4players.png)

Nebula Kart is one of the games of
[Commodore64_Gameserver](https://github.com/mfidder2026/Commodore64_Gameserver)
([games/nebulakart](https://github.com/mfidder2026/Commodore64_Gameserver/tree/main/games/nebulakart)),
which builds the network version from this source and puts it on a disk with its standard lobby:

- Up to four racers, each on their own C64 (C64 Ultimate, WiC64, or VICE), each with their
  own view of the race. The computer drives the empty karts.
- In the lobby a host opens a table: the cup, or one track. The others sit down.
- The HUD shows the racers' names from the lobby in their karts' colours. After each race it
  shows the finishing order, after the cup the standings by score.
- **Lockstep:** only the joystick inputs cross the network. Every C64 runs the whole race:
  - every person's kart gets the full physics, in the same order on every C64;
  - a kart's 32 bytes of state are swapped through the zero page;
  - the display only reads the game state.
- **Network code:** `src/netgame.asm` and `src/netgame.inc` connect the game to the framework's
  `net.s`. Build with `-define NET`, after assembling `net.s` for `$E000`; the Gameserver's
  `tools/build.py` does that.
- **Tests:** determinism (four bots, PAL, NTSC and network-like delays give the same game
  state) and end-to-end with 2 and 4 VICEs over WiC64.
- With four players the picture runs at 25 frames per second, the game at 50 ticks.
- Not yet tested on real hardware or over RR-Net.

## Roadmap

- **C128 monitor:** test it on a real C128.
- **Network play:** test it on real C64 Ultimates.
- **Real valleys** and a horizon that moves with the hills: not planned for now. The road is
  built from fixed character rows and every frame is already full; valleys would need a different
  road renderer.
