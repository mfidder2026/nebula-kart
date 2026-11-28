#!/usr/bin/env python3
"""
Pack build/race.prg into build/nebula-kart.prg (about half the size, so it loads about twice as fast).

    python tools/pack.py <packer dir>

Uses the LZ packer with a self-extracting loader of Commodore64_Gameserver
(framework/c64/packer/pack.py, which needs ca65/ld65 from cc65). The game's
RAM image $0400-$FFFA is packed; the unpacker starts it at $080D.
"""
import os
import sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
build = os.path.join(root, "build")
sys.path.insert(0, sys.argv[1])
import pack  # noqa: E402

with open(os.path.join(build, "race.prg"), "rb") as f:
    data = f.read()
load = data[0] | data[1] << 8
image = bytearray(0xFFFB - 0x0400)
image[load - 0x0400:load - 0x0400 + len(data) - 2] = data[2:]
img = os.path.join(build, "race-image.prg")
with open(img, "wb") as f:
    f.write(bytes([0x00, 0x04]) + image)
pack.pack(img, os.path.join(build, "nebula-kart.prg"), entry=0x080D)
