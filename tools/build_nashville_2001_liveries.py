"""Bake Ward's Heritage #35 and Roe's Belterra #81 for Nashville.

The Nashville box score identifies both entries and their sponsors.
https://doctorindy.com/wp-content/uploads/2026/04/2001_IRL_OfficialBoxScores.pdf#page=9

Ward's silver and orange layout follows his May Heritage car. Roe's white
and orange-red base comes from Pikes Peak. Nashville decal placement and
small artwork are approximations.
https://indymotorspeedway.com/images/2001-05-06-track-Jeff-Ward-pits.JPG
https://www.youtube.com/watch?v=f75ZtXIDcik&t=478s
"""

import numpy as np

from build_phoenix_liveries import INK, SILVER, WHITE, YELLOW, bake_car
from build_pikes_peak_2001_liveries import roe_paint


ORANGE = (223, 73, 24)


def paint_heritage(colours, points, panel):
    x, y, z = points.T
    if "Wing" in panel or "Endplate" in panel:
        colours[:] = INK
        return
    if panel == "Nose":
        nose = (z < -1.68 + .46 * abs(x)) & (y < .27)
        colours[nose] = INK
        shoulder = (z > -.45) & (z < .28) & (abs(x) > .19) & (y > .51) & (y < .66)
        engine_cover = (z > .31) & (z < 1.22)
        stripe_edge = .74 - .21 * np.clip(z - .65, 0, .6)
        colours[shoulder | (engine_cover & (y > stripe_edge))] = ORANGE
        colours[engine_cover & (y > stripe_edge + .067)] = YELLOW


if __name__ == "__main__":
    bake_car("jeff_ward_2001_nashville.png", "35", SILVER, INK, WHITE, WHITE,
             paint_heritage, ("HERITAGE", INK, True), [
                 (("MOTORSPORTS", INK, True), (.42, .228, .70, .047)),
                 (("MENARDS", INK, True), (.80, .821, .44, .045)),
                 (("Firestone", INK, True), (-.34, .455, .32, .047)),
                 (("OLDSMOBILE", INK), (.87, .656, .36, .034)),
             ])
    bake_car("billy_roe_2001_nashville.png", "81", WHITE, INK, WHITE, WHITE,
             roe_paint, ("BELTERRA", INK, True, "Georgia"), [
                 (("CASINO RESORT", INK, True), (.42, .228, .69, .047)),
                 (("ZALI RACING", INK, True), (.82, .708, .38, .041)),
                 (("Oldsmobile", INK), (.78, .638, .41, .045)),
                 (("BILLY ROE", INK, True), (-.34, .504, .28, .033)),
             ])
