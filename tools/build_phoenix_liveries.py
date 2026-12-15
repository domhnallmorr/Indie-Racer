"""Bake the four additional 2001 Phoenix liveries onto the shared car atlas.

Grégoire and Mears follow 2001 photo references. Wattles uses an approximate
Hemelgarn scheme. Erwin's colours and layout are temporary; the number and
WorldBestBuy.com sponsor are documented in the Phoenix entry list.

Grégoire: https://www.speedsport-magazine.com/motorsport/formula-level1/indycar/2001/photo-dick-simon-racing-dallara-ir-01-oldsmobile-gregoire-77_-_77.html
Mears photo: https://www.speedsport-magazine.com/media/images/meldeliste/zoom1000/galles-racing-g-force-gf05-oldsmobile-mears-67.jpg
Mears diecast: https://metalfuelandrubber.com/diecast-archives/indycar/2001-irl-various/
Wattles media guide: https://www.abebooks.com/photographs/Buddy-Lazier-%2391-Stan-Wattles-%2392/22750821024/bd
Phoenix entry list: https://au.motorsport.com/indycar/news/irl-phoenix-entry-list-for-pennzoil-copper-world-indy-200/1863911/
"""

import numpy as np
from PIL import Image

from livery_baker import bake, lettering


WHITE = (241, 241, 232)
INK = (20, 23, 29)
RED = (199, 25, 35)
YELLOW = (249, 208, 17)
PURPLE = (57, 32, 105)
SILVER = (208, 212, 222)
NAVY = (24, 43, 82)
BLUE = (45, 116, 176)


def number_panel(number, foreground, background):
    digits = Image.fromarray(lettering(number, foreground, True, "Impact"))
    digits.thumbnail((225, 160), Image.Resampling.LANCZOS)
    panel = Image.new("RGBA", (250, 180), (*background, 255))
    panel.alpha_composite(digits, ((250 - digits.width) // 2, (180 - digits.height) // 2))
    return np.asarray(panel)


def overlay(colours, art, u, v):
    visible = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
    pixels = art[(v[visible] * art.shape[0]).astype(int), (u[visible] * art.shape[1]).astype(int)]
    alpha = pixels[:, 3:4] / 255
    colours[visible] = pixels[:, :3] * alpha + colours[visible] * (1 - alpha)


def gregoire_paint(colours, points, panel):
    x, y, z = points.T
    if "Wing" in panel or "Endplate" in panel:
        colours[:] = RED
        return
    colours[(z < -1.82 + .5 * abs(x)) | ((z > -.86) & (y < .19))] = RED
    engine_sweep = .73 - .19 * (z - .27)
    colours[(z > .27) & (y > engine_sweep)] = RED
    colours[(z > .27) & (abs(y - engine_sweep) < .012)] = WHITE


def wattles_paint(colours, points, panel):
    x, y, z = points.T
    if "Wing" in panel or "Endplate" in panel:
        colours[:] = SILVER
        return
    shoulder = .43 - .045 * np.clip(z, 0, 1.7)
    colours[(z > -.8) & (y > shoulder) & (y < shoulder + .15)] = SILVER
    nose_band = z - (-1.87 + .3 * abs(x))
    colours[(nose_band > -.015) & (nose_band < .05)] = SILVER


def mears_paint(colours, points, panel):
    x, y, z = points.T
    if "Wing" in panel or "Endplate" in panel:
        colours[:] = RED
        return
    engine_sweep = .60 - .10 * (z - .3)
    colours[(z > .21) & (y > engine_sweep)] = RED
    colours[(z < -1.82 + .38 * abs(x)) | (y < .132)] = RED


def erwin_paint(colours, points, panel):
    x, y, z = points.T
    if "Wing" in panel or "Endplate" in panel:
        colours[:] = NAVY
        return
    shoulder = .48 - .06 * np.clip(z, 0, 1.8)
    colours[(y > shoulder) | (z < -1.82 + .4 * abs(x))] = BLUE
    colours[(z > -.8) & (abs(y - shoulder) < .013)] = WHITE


def bake_car(filename, number, base, digits, panel_colour, wing_colour, body_paint, sponsor, side_decals,
             *, rear_wing_text="FIREHAWK", rear_wing_faces_back=False, decorate=None):
    number_art = number_panel(number, digits, panel_colour)
    wing = lettering(rear_wing_text, wing_colour, True)
    wing_facing = 1 if rear_wing_faces_back else -1
    decals = [(lettering(*label), *placement) for label, placement in side_decals]
    decals.append((number_art, .49, .818, .21, .135))
    if sponsor is not None:
        decals.append((lettering(*sponsor), .36, .329, 1.05, .114))

    def paint(points, normal, panel):
        x, y, z = points.T
        colours = np.tile(base, (len(points), 1)).astype(np.uint8)
        body_paint(colours, points, panel)
        if abs(normal[0]) > .50 and "Wing" not in panel:
            if "RearEndplate" in panel:
                overlay(colours, number_art, .5 - (z - 2.30) / .20 * np.sign(x), .5 - (y - .80) / .14)
            elif panel == "Nose":
                exterior = x * normal[0] > 0
                facing = -np.sign(normal[0])
                for art, centre_z, centre_y, width, height in decals:
                    u = .5 + (z - centre_z) / width * facing
                    v = .5 - (y - centre_y) / height
                    overlay(colours, art, np.where(exterior, u, -1), v)
        if normal[1] > .45 and panel == "Nose":
            overlay(colours, number_art, .5 - x / .24, .5 - (z + 1.61) / .25)
        if normal[1] > .45 and panel == "RearWing":
            overlay(colours, wing, .5 + wing_facing * x / .87, .5 + wing_facing * (z - 2.30) / .19)
        if decorate is not None:
            decorate(points, normal, panel, colours)
        return colours

    bake(paint, filename)


if __name__ == "__main__":
    bake_car("stephan_gregoire_2001_phoenix.png", "7", YELLOW, INK, YELLOW, WHITE,
             gregoire_paint, ("TOKHEIM", INK, True), [
                 (("JACK K. ELROD CO.", WHITE, True), (.84, .703, .45, .05)),
                 (("NADA GUIDES", INK, True), (.42, .232, .47, .044)),
             ])
    bake_car("stan_wattles_2001_phoenix.png", "92", PURPLE, INK, SILVER, PURPLE,
             wattles_paint, ("HEMELGARN", WHITE, True), [
                 (("RACING", WHITE, True), (.42, .23, .54, .045)),
                 (("Oldsmobile", SILVER), (.89, .72, .41, .049)),
             ])
    bake_car("casey_mears_2001_phoenix.png", "31", WHITE, RED, WHITE, WHITE,
             mears_paint, ("SportsLine.com", INK, True), [
                 (("Budweiser", WHITE, True, "Segoe Script"), (.86, .703, .51, .080)),
                 (("GALLES RACING", RED, True), (.43, .237, .57, .042)),
             ])
    bake_car("brandon_erwin_2001_phoenix.png", "30", NAVY, NAVY, WHITE, WHITE,
             erwin_paint, ("WorldBestBuy.com", WHITE, True), [
                 (("McCORMACK MOTORSPORTS", WHITE, True), (.4, .229, .72, .037)),
             ])
