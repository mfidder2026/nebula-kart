# Nebula Kart

A pseudo-3D kart racer for the Commodore 64, written in 6502 assembly (Kick Assembler).
Four karts race on five flat circuits on alien worlds at a steady 25 frames per second. The road
is on top, with a parallax sky; below it a panel shows the race data and a map of the whole track
with every kart on it.

Nebula Kart has its own theme, characters and tracks. Classic arcade racers inspired some of
the techniques, not the graphics, names or levels.

![title and demo](docs/title.png)

![racing](docs/race.png)

## Play it

Download `nebula-kart.d64` or `nebula-kart.prg` from the [latest release](../../releases/latest).

- **Real C64:** `LOAD"*",8,1` and `RUN`. The program is packed (108 blocks) and unpacks itself
  after loading; a fast loader cartridge or an SD2IEC/Ultimate still helps.
- **VICE:** drag the `.prg` or `.d64` onto `x64sc`, or run `x64sc -autostart nebula-kart.prg`.

Joystick in **port 2**. Fire or up accelerates, down brakes, left and right steer.

## The game

Nebula Kart is being rebuilt as a kart simulation. You race three karts driven by the computer;
the energy cells, launch pads, rocks and roadside objects are off in a one-player game for now
(the network game still has them).

- **Choose your race** after the title: the cup (all five tracks, a 5000-point bonus when you
  complete it) or one track.
- **Five kart circuits**, narrow and twisty, each with its own colour theme:
  - **Dune Run**: easy and flowing, a desert under a purple sky.
  - **Ice Ridge**: two hairpins, snow and ice (red edge lines).
  - **Lava Rift**: technical, dark rocks and a red glow.
  - **Neon Canyon**: tight S-bends at night.
  - **Moss Moon**: fast sweepers and one hairpin through green hills.
- **Three laps per track.** The clock counts your race time in minutes, seconds and hundredths.
- **The grid:** the four karts start in two rows of two, behind the start/finish line. You start
  at the back; the computer's karts speed up as you do.
- **The starter:** a little green alien of our own, with one big eye and two feelers, comes down
  on its hover saucer. On the line of its fishing rod hangs the start light: three round lamps
  turn red one by one from the top, then all three jump to green: GO! A second later it flies
  away, and it stays away for the rest of the race.
- **Start/finish line:** a white band across the track; the first time over it starts lap 1.
- **The panel** below the road: the lap, the race time, your position as a big number, your
  speed, a message line, and a map of the whole track with all four karts on it.
- **Brake for the bends:** the force that pushes you out of a curve grows with the square of
  your speed. At top speed a hairpin pushes harder than you can steer: brake first.
- **Off the road** (beyond the edge lines) you slow down.
- **Engine sound:** a low pulse wave in three gears (about 35-95 Hz) through a fixed low-pass
  filter: within a gear the pitch climbs with your speed, at each shift it drops back.
- **Title screen** with music, a high-score table with name entry, and a demo race when nobody
  presses fire.
- **Title music:** an original tune in the style of the mid-80s C64 composers. A pulse bass
  bounces between octaves under a slowly sweeping filter. Chord arpeggios at frame rate are cut
  by kick, snare and hi-hat. The lead has a pulse-width sweep and delayed vibrato, fast runs, and
  a note that dives at the end of a phrase. Every note uses a hard restart. The tune carries on
  across the title, the demo and the menus instead of starting again.

## Technical notes

- **Road:**
  - The road is built from multicolour characters: every character code *is* its own 4-pixel
    pattern, so drawing a road row means writing bytes.
  - Curves are built the way OutRun builds them (`src/road.asm`). The track is a list of
    64-unit steps, each with a curve, smoothed over four steps so that bends fade in and out.
    From the kart up to the horizon, each road row adds the curve at its own distance to a
    slope, and the slope to a sideways shift. A bend first shows at the horizon and comes
    towards you, and the road under the kart always points straight ahead.
  - Every row has slanted edges, drawn with three generated slope character sets, 4 steps
    of 2 raster lines per row. In each step the edge line runs from where the edge is at the
    step's top to where it is at its bottom, so the line stays unbroken also where a bend
    makes it nearly flat. The range of slopes each row is built for was measured in the game
    (a test build records the slope every row asks for, over whole laps on every track).
  - **Thin edge lines:** a step is only as wide as the edge moves in it, at least one
    multicolour pixel, so a distant line stays thin; towards the kart the edge slants more and
    the stripes get taller. Only at the steepest slope of a row's range, where the game may
    have cut the slope, the first and last step of the row get one pixel more, so the line
    still meets the next row.
  - **Red and white stripes** on the edges: the edge line is `$d023`, and the colour list
    changes it at the raster line where each 32-unit stripe begins. From road line 28 on (where
    a stripe is at least 3 lines tall); further away the edge keeps the track's colour.
  - The first two raster lines of the road get the colour of the ground: up there the two
    edge lines meet, so the road starts just below the horizon as a narrow point.
  - The start/finish line is a colour change too: two extra entries in the colour list make
    the asphalt white between two raster lines.
  - Every frame shows one whole road: all rows that changed are drawn into the back buffer
    before it is shown. Only the cells that differ from what that buffer showed are written.
  - The display swaps buffers on even frames only, so the game runs at a steady 25 frames per
    second (two game ticks per frame). The raster interrupts for the stripes take about a
    third of the CPU, so 50 complete frames per second do not fit.
- **Screen:** rows 0-3 the sky, rows 4-16 the road, rows 17-24 the panel (`src/panel.asm`).
  - The VIC bank `$4000`-`$7FFF` is full, so the panel lives in bank 3: its screen at `$F000`, its
    character set at `$F800`, its sprites at `$F400` (the KERNAL is off, so the CPU sees RAM
    there).
  - At the end of the road's last raster line an interrupt switches the background (cycle 61,
    in the right border), the VIC bank `$dd00` and `$d018` (cycles 2 and 6 of the badline). The
    frame interrupt switches back.
  - That timing only works when nothing steals the CPU around the split. No colour change is
    placed below raster line 183 (road line `LCOLMAX`): a stripe or the start/finish line
    further down would keep the interrupt busy until the panel's first row had already been
    fetched from the road's screen (a row of junk). The nearest karts are drawn with their
    bottom at raster line 184 at most (`LSPRMAX`), so no sprite DMA falls on the line the split
    waits for.
  - The message row (row 17) is hires: the kart names are in colours 8-15, which multicolour
    would turn into blocks. A second interrupt switches multicolour back on at the end of that
    row's last line (cycle 61-68), for the map below; no sprite is on those lines.
  - The map is drawn when a race starts, from 128 points per track (`tools/trackmap.py`): a
    brush puts multicolour pixels into characters that are taken as they are needed (the edge
    first, then the asphalt over it, then the start/finish line).
  - Each track is turned to the angle at which it fills the wide map best. It is drawn as large
    as fits with at least 4 pixels free above and below it.
  - The four kart icons on the map are sprites 0-3, used again below the player's kart: their
    positions are set right after the split.
- **Colour changes per raster line** (`$d021`-`$d023`, `$d016`, `$d018`) come from a sorted list
  that the raster interrupt works through:
  - The interrupt comes two lines early and waits for its line in a 7-cycle loop, so every
    write lands on a known cycle: the colours in the left border, before the first pixel of the
    road.
  - A switch to the next slope character set is written at the end of the line before a new
    character row (cycles 56-62), after the last character fetch and before the badline.
    Sprites on the next line can stop the CPU just before that write, so it may land a line
    late. That is made harmless: every character of the first row after a switch (rows 4 and
    9) has a code whose top pixel line is the same in the character set before, so that line
    looks the same whichever set draws it.
  - `$d023` is written first, at cycle 6-12. Stripes keep off badlines, where the CPU may get
    no cycle at all when sprites are on the line.
  - Two colour changes need a little room: a stripe or the start/finish line that falls within
    two lines of another change shares its entry. The wait for a line never waits a whole frame
    when a line was missed.
  - A colour change close by goes before a sprite reload (a reload may wait seven lines). On
    lines with many sprites the sprite fetches can still delay a change by some cycles: then a
    stripe may start one line lower on one side.
- **Parallax sky** ([three moments in a curve](docs/parallax.png)):
  - Mountains, mesas and dunes each have their own fine horizontal scroll (`$d016`), set by the
    raster interrupt at the end of the line above each strip.
  - The layers move at ratios 1:2:8, in curves and when you steer.
- **Handling** (after studying Pitstop II, see [docs/pitstop2-study.md](docs/pitstop2-study.md)):
  - The tracks are flat: no hills, no hops. The kart sits on the road.
  - Steering builds up a sideways velocity; reversing is twice as quick, and without steering
    it dies down.
  - The curve pushes the kart outwards with a force that grows with the square of the speed:
    at top speed a sharp bend beats full steering. The demo's autopilot brakes for bends.
  - The camera stays put while the kart is on the road, as in Pitstop II: the kart moves
    across the screen and steering costs no road drawing. Beyond 56 pixels from the centre
    the camera follows.
- **The starter:** sprites 4-7, all expanded: the alien (4, multicolour), its rod and line (5,
  hires), the lit lamps (6, hires) over the housing with the dark lamps (7, multicolour).
  While it is there, the multiplexer puts rival karts in those sprites only below it.
- **Laps:** the grid stands just before the end of the lap, so the first time over the line
  starts lap 1 and the fourth is the finish.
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
  - The front end (title, music, high scores, game flow, tracks) follows the slope tables (from
    about `$A348`).
  - The title music is split over three free blocks: the init, play routine and tune in the
    front end, the player's core after the big tables (up to `$CE7F`), and its tables,
    instruments and state after the starter sprites (`$48C0`-`$49FF`).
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
  `:SHOT_Z=n` starts n units further on the lap. Ticks are counted from the countdown.
- `SHOTMENU` (with `SHOT`): shows the choice of race and stays there.
- `SHOT_ONE` (with `SHOT`): the race counts as one chosen track, not as part of the cup.
- `PROF` (with `SHOT`): the longest and the total time of each part of the render in cycles
  (CIA 2 timer A), and how many ticks each render took.
- `DSTAT` (with `SHOT`): per road row and side the smallest and largest slope asked for
  (`dsMin`, `dsMax`), to check the slope character sets.
- `IRQCHKC`, `IRQCHKS` (with `SHOT`): count the colour changes and charset switches that did not
  land on their raster line (`chkCol`, `chkSw`).
- `PANELCHK` (with `SHOT`): counts the panel splits that came after the panel's first line
  (`chkPan`, of `chkPanN`).
- `NOSTRIPES`: no stripes on the edges.
- `MUSICTEST`: stays on the title screen, so the whole tune can be recorded.
- After every render the program passes the label `sweep_brk`: a tool can stop there and read
  the road rows just drawn.

## Sources

| File | What |
|---|---|
| `src/race.asm` | Raster interrupts, sprite multiplexer, game tick, sound, HUD, sky |
| `src/road.asm` | The road: OutRun-style curves and drawing the road rows |
| `src/kart.asm` | The kart drawing and the sprites made from it |
| `src/shot.asm` | Test build: scripted races, screenshots and timing |
| `src/panel.asm` | The panel below the road: race data, the track map, the kart icons, the split |
| `src/gen/maps.asm` | The map points per track and step, made by `tools/trackmap.py` from `front.asm` |
| `tools/trackmap.py` | Walks each lap, turns it and scales it to the panel's map |
| `src/music.asm`, `src/musictab.asm`, `src/musictune.asm` | The title music: player, instruments, the tune |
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
