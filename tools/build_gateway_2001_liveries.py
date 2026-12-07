"""Bake the six Gateway 2001 driver and paint variants.

Gateway broadcast references: Barron 15:08, Menninga 24:21, McGehee 27:32,
Lazzaro 40:16, and Lazier 50:48. Roe's sponsors are in the box score.
https://www.youtube.com/watch?v=JxA2KtvUrlU
https://doctorindy.com/wp-content/uploads/2026/04/2001_IRL_OfficialBoxScores.pdf#page=11

Fine decal placement is approximate, and Roe carries over the Pikes Peak
base colours pending a clear Gateway photo.
"""

import numpy as np

from build_jaques_livery import build as build_schmidt
from build_phoenix_liveries import BLUE, INK, PURPLE, RED, WHITE, bake_car
from build_pikes_peak_2001_liveries import roe_paint
from build_ray_livery import build as build_menard


PARSONS_ORANGE = (234, 103, 44)
CARDINAL_RED = (163, 23, 36)


def paint_menninga(colours, points, panel):
    _, y, z = points.T
    if "Wing" in panel or "Endplate" in panel:
        colours[:] = PURPLE
    elif panel == "Nose" or panel.startswith("SidepodExit"):
        edge = .437 - .065 * np.clip(z, 0, 1.6)
        edge -= .16 * np.clip((-z - .5) / 1.55, 0, 1)
        colours[y > edge] = PURPLE
        colours[(z > -.72) & (y > edge - .028) & (y < edge + .016)] = RED
        colours[(z > .25) & (y > .79 - .16 * np.clip(z - .45, 0, 1.2))] = WHITE
        colours[(z < -1.73) & (y > .20)] = WHITE


def paint_parsons(colours, points, panel):
    x, y, z = points.T
    if panel == "Nose" or panel.startswith("SidepodExit"):
        sweep = z - (.97 + .36 * abs(x) - .55 * (y - .45))
        colours[(sweep > -.06) & (sweep < .025)] = WHITE
        colours[(sweep > .025) & (sweep < .048)] = INK


def paint_cardinals(colours, points, panel):
    x, y, z = points.T
    if panel == "Nose" or panel.startswith("SidepodExit"):
        colours[(z > -.8) & (y < .14)] = CARDINAL_RED
        across_body = abs(x) + np.clip(.54 - y, 0, .45)
        for centre, bend in [(-.51, -.86), (1.10, .77)]:
            seam = z - (centre + bend * (across_body - .42) ** 2)
            stitch = (across_body + .75 * seam) % .061
            colours[(abs(seam) < .008) & (y > .19)] = CARDINAL_RED
            colours[(abs(seam) < .047) & (stitch < .018) & (y > .19)] = CARDINAL_RED


if __name__ == "__main__":
    build_menard("JAQUES LAZIER", "jaques_lazier_2001_gateway.png")
    build_schmidt("ALEX BARRON", "alex_barron_2001_gateway.png")
    bake_car("chris_menninga_2001_gateway.png", "92", WHITE, INK, WHITE, WHITE,
             paint_menninga, ("METRO RACING", PURPLE, True), [
                 (("HEMELGARN", WHITE, True), (.91, .635, .46, .048)),
             ])
    bake_car("anthony_lazzaro_2001_gateway.png", "44", PARSONS_ORANGE, INK, WHITE, INK,
             paint_parsons, ("PARSONS' PROJECT", INK, True), [
                 (("SAM SCHMIDT MOTORSPORTS", INK, True), (.82, .655, .47, .040)),
                 (("ANTHONY LAZZARO", INK, True), (-.34, .508, .31, .035)),
             ], rear_wing_text="PARSONS", rear_wing_faces_back=True)
    bake_car("robby_mcgehee_2001_gateway.png", "10", WHITE, INK, WHITE, CARDINAL_RED,
             paint_cardinals, ("Cardinals", CARDINAL_RED, True, "Segoe Script"), [
                 (("ST. LOUIS", CARDINAL_RED, True), (.41, .422, .40, .037)),
                 (("ATLAS VAN LINES", BLUE, True), (.86, .701, .46, .051)),
                 (("ABC MOVING & STORAGE", BLUE, True), (.87, .634, .41, .035)),
                 (("COMPTON ROOFING", INK, True), (-.40, .468, .32, .033)),
             ], rear_wing_text="ST. LOUIS CARDINALS")
    bake_car("billy_roe_2001_gateway.png", "81", WHITE, INK, WHITE, WHITE,
             roe_paint, ("JUNO", INK, True), [
                 (("ONLINE SERVICES", INK, True), (.42, .233, .73, .043)),
                 (("BLAIR.COM", INK, True), (.42, .164, .73, .045)),
                 (("ZALI RACING", INK, True), (.82, .708, .38, .041)),
                 (("Oldsmobile", INK), (.78, .638, .41, .045)),
             ])
