"""Reconstruct the Kansas #9 AMVETS paint and #51 Infiniti decals.

Schroeder side view: https://www.youtube.com/watch?v=bg0NJIBWrec&t=3894s
Cheever onboard: https://www.youtube.com/watch?v=bg0NJIBWrec&t=5230s
Official box score: https://doctorindy.com/wp-content/uploads/2026/04/2001_IRL_OfficialBoxScores.pdf#page=8

The box score supplies the High Plains name. Its placement and the details
on surfaces that the broadcast does not show clearly are approximate.
"""

import numpy as np

from build_phoenix_liveries import INK, NAVY, RED, SILVER, WHITE, bake_car, overlay
from build_texas_2001_liveries import build_cheever
from livery_baker import infiniti_logo


def build_kansas_cheever():
    white_badge = infiniti_logo(WHITE)
    dark_badge = infiniti_logo(INK)

    def paint_sidepods(colours, points):
        x, y, z = points.T
        outward = abs(x)
        inner_edge = .35 + .075 * np.clip(.15 - z, -.35, .50)
        shoulder = (z > -.35) & (z < .87) & (y > .45) & (y < .66)
        deck = shoulder & (outward >= inner_edge) & (outward < .70)
        stripe = shoulder & (outward >= inner_edge - .026) & (outward < inner_edge)
        colours[deck] = INK
        colours[stripe] = RED
        for side in (-1, 1):
            u = .5 + (x - side * .53) / .30
            v = .5 + (z - .17) / .18
            overlay(colours, white_badge, np.where(deck, u, -1), v)

    def paint_nose_badge(colours, points):
        x, _, z = points.T
        overlay(colours, dark_badge, .5 + x / .23, .5 + (z + 1.21) / .14)

    build_cheever("eddie_cheever_2001_kansas.png", paint_sidepods, nose_badge=paint_nose_badge)


def paint_schroeder(colours, points, panel):
    x, y, z = points.T
    if "Wing" in panel:
        colours[:] = NAVY
        return
    if "RearEndplate" in panel:
        colours[:] = RED
        colours[y > .75] = NAVY
        return
    if "FrontEndplate" in panel:
        colours[y < .14] = RED
        return
    if panel == "Nose" or panel.startswith("SidepodExit"):
        edge = .448 - .035 * np.clip(z, 0, 1.55)
        sidepod = (z > -.62) & (abs(x) > .27)
        colours[sidepod & (y < edge)] = NAVY
        colours[sidepod & (y >= edge) & (y < edge + .016)] = WHITE


if __name__ == "__main__":
    build_kansas_cheever()
    bake_car("jeret_schroeder_2001_kansas.png", "9", SILVER, INK, SILVER, WHITE,
             paint_schroeder, ("AMVETS", WHITE, True, "Impact"), [
                 (("HIGH PLAINS CORP.", NAVY, True), (.80, .695, .48, .047)),
                 (("PDM RACING", NAVY, True), (.92, .57, .34, .040)),
                 (("Firestone", NAVY, True), (-.33, .466, .33, .044)),
             ])
