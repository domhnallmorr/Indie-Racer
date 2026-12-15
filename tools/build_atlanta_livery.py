"""Bake Jack Miller's #11 Cahill car onto the shared open-wheel atlas.

The Atlanta box score confirms the entry and sponsors. Paint and decal
placement follow the 2001 Johnny Lightning diecast where visible.
https://doctorindy.com/wp-content/uploads/2026/04/2001_IRL_OfficialBoxScores.pdf#page=3
https://metalfuelandrubber.com/diecast-archives/indycar/2001-irl-various/
"""

import numpy as np

from build_phoenix_liveries import number_panel, overlay
from livery_baker import bake, lettering


BLACK = (21, 22, 24)
BLUE = (29, 49, 112)
WHITE = (235, 236, 229)
SILVER = (170, 179, 192)
YELLOW = (237, 191, 55)


def build_livery():
    number = number_panel("11", BLACK, WHITE)
    olympus = lettering("OLYMPUS", WHITE, True)
    opalescence = lettering("Opalescence", WHITE)
    ultradent = lettering("ULTRADENT", WHITE, True)
    oldsmobile = lettering("Oldsmobile", SILVER)
    firehawk = lettering("FIREHAWK", YELLOW, True)
    side_decals = [
        (olympus, .27, .262, 1.02, .082),
        (opalescence, .76, .694, .58, .063),
        (ultradent, .76, .634, .59, .055),
        (oldsmobile, .715, .768, .27, .031),
        (number, .465, .81, .21, .143),
    ]

    def paint(points, normal, panel):
        x, y, z = points.T
        colours = np.tile(BLACK, (len(points), 1)).astype(np.uint8)
        if panel == "RearWing" or panel.startswith("RearEndplate"):
            colours[:] = BLUE
        if panel == "Nose" or panel.startswith("SidepodExit"):
            sidepod_edge = .35 + .14 * np.clip((z - .48) / .86, 0, 1)
            sidepods = (z > -.83) & (abs(x) > .40)
            colours[sidepods & (y < sidepod_edge)] = BLUE
        if panel == "Nose":
            nose_stripe = ((z > -2.44) & (z < -1.84)
                           & (abs(y - (.20 + .24 * (z + 2.44))) < .025))
            colours[nose_stripe & (abs(x) > .072)] = SILVER
            if abs(normal[0]) > .45:
                exterior = x * normal[0] > 0
                facing = -np.sign(normal[0])
                for art, centre_z, centre_y, width, height in side_decals:
                    u = .5 + (z - centre_z) * facing / width
                    v = .5 - (y - centre_y) / height
                    overlay(colours, art, np.where(exterior, u, -1), v)
            if normal[1] > .45:
                overlay(colours, number, .5 - x / .244, .5 - (z + 1.62) / .242)
        if normal[1] > .45 and panel == "RearWing":
            overlay(colours, olympus, .5 - x / .82, .5 - (z - 2.30) / .17)
        if normal[1] > .45 and panel == "FrontWing":
            wing_centre_x = np.sign(x) * .55
            overlay(colours, firehawk, .5 - (x - wing_centre_x) / .33, .5 - (z + 2.04) / .085)
        return colours

    bake(paint, "jack_miller_2001_atlanta.png")


if __name__ == "__main__":
    build_livery()
