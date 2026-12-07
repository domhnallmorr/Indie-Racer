"""Bake June Texas variants from the 2001 box score and ESPN broadcast.

https://www.imscdn.com/indycar_media/documents/2016-06-08/Texas%20Trackside.pdf#page=84
https://www.youtube.com/watch?v=DkwKmCzQA58&t=397s
https://www.theautochannel.com/news/2001/06/07/022772.html

The #51 and #77 colors follow the starting-grid footage. The #11 and #6
adapt existing team artwork. The #30 and #81 paint layouts are estimates.
"""

import numpy as np

from build_beechler_livery import build as build_beechler
from build_herb_livery import build as build_tristar
from build_phoenix_liveries import BLUE, INK, NAVY, WHITE, bake_car, erwin_paint, number_panel, overlay
from livery_baker import bake, lettering


SILVER = (185, 198, 205)
LIME = (219, 242, 28)
ROE_BLUE = (34, 96, 142)
GOLD = (224, 172, 43)


def build_cheever(filename="eddie_cheever_2001_texas_june.png", paint_top=None, *, nose_badge=None):
    number = number_panel("51", INK, SILVER)
    infiniti = lettering("INFINITI", INK, True)
    team = lettering("CHEEVER INDY RACING", WHITE, True)
    menards = lettering("MENARDS", GOLD, True)

    def paint(points, normal, panel):
        x, y, z = points.T
        colours = np.tile(SILVER, (len(points), 1)).astype(np.uint8)
        if panel.startswith(("FrontWing", "FrontEndplate", "RearEndplate")):
            colours[:] = INK
        if panel == "Nose" or panel.startswith("SidepodExit"):
            lower_edge = .41 - .035 * np.clip(z, 0, 1.65)
            nose_edge = .115 + .16 * np.clip((z + 2.27) / 1.49, 0, 1)
            colours[y < np.where(z < -.78, nose_edge, lower_edge)] = INK
        if panel == "Nose" and abs(normal[0]) > .45:
            facing = -np.sign(normal[0])
            exterior = x * normal[0] > 0
            for art, centre_z, centre_y, width, height in [
                (team, .26, .286, 1.02, .082),
                (menards, .72, .210, .41, .042),
                (number, .34, .833, .24, .148),
            ]:
                u = .5 + (z - centre_z) * facing / width
                overlay(colours, art, np.where(exterior, u, -1), .5 - (y - centre_y) / height)
        if normal[1] > .45 and panel == "Nose":
            overlay(colours, number, .5 - x / .244, .5 - (z + 1.63) / .245)
            if nose_badge is None:
                overlay(colours, infiniti, .5 - x / .18, .5 - (z + 1.95) / .095)
            else:
                nose_badge(colours, points)
            if paint_top is not None:
                paint_top(colours, points)
        if normal[1] > .45 and panel == "RearWing":
            overlay(colours, infiniti, .5 - x / .84, .5 - (z - 2.30) / .14)
        return colours

    bake(paint, filename)


def roe_paint(colours, points, panel):
    x, y, z = points.T
    if "Wing" in panel or "Endplate" in panel:
        colours[:] = ROE_BLUE
        return
    edge = .48 + .08 * np.clip((z - .35) / .95, 0, 1)
    colours[((z > -.80) & (y < edge)) | (z < -1.90 + .42 * abs(x))] = ROE_BLUE
    colours[(z > -.80) & (abs(y - edge) < .012)] = GOLD


def lazier_paint(colours, points, panel):
    x, y, z = points.T
    if panel == "RearWing" or panel.startswith("RearEndplate"):
        colours[:] = INK
        return
    if panel == "Nose" or panel.startswith("SidepodExit"):
        edge = .423 - .045 * np.clip(z, 0, 1.5)
        lower_side = (z > -.85) & (abs(x) > .37) & (y < edge)
        colours[lower_side | (z < -1.99) | ((z > .27) & (y > .68))] = INK


if __name__ == "__main__":
    build_cheever()
    build_beechler("11", "donnie_beechler_2001_texas_june.png")
    build_tristar("JERET SCHROEDER", "jeret_schroeder_2001_texas_june.png")
    bake_car("brandon_erwin_2001_texas_june.png", "30", NAVY, NAVY, WHITE, WHITE,
             erwin_paint, ("TEAM CALCIUM", WHITE, True), [
                 (("McCORMACK MOTORSPORTS", WHITE, True), (.48, .237, .74, .039)),
                 (("Oldsmobile", WHITE), (.79, .715, .39, .041)),
             ])
    bake_car("billy_roe_2001_texas_june.png", "81", WHITE, INK, WHITE, WHITE,
             roe_paint, ("ZALI RACING", WHITE, True), [
                 (("Oldsmobile", INK), (.78, .638, .41, .045)),
                 (("BILLY ROE", BLUE, True), (-.34, .504, .28, .033)),
             ])
    bake_car("jaques_lazier_2001_texas_june.png", "77", LIME, INK, LIME, WHITE,
             lazier_paint, ("Classmates.com", WHITE, True), [
                 (("JONATHAN BYRD'S", LIME, True), (.82, .722, .56, .046)),
                 (("CAFETERIA", INK, True), (.80, .626, .37, .042)),
             ])
