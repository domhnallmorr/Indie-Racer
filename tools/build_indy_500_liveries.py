"""Bake the 2001 Indianapolis 500 variants onto the shared open-wheel atlas.

The official starting lineup documents the sponsors and numbers:
https://doctorindy.com/wp-content/uploads/2019/06/2001.pdf#page=190
Race-day footage and photos guide McGehee, Gordon and Goodyear:
https://doctorindy.com/2025/04/21/green-cars-at-indy/#2001
https://www.indianapolismotorspeedway.com/news-multimedia/photos/2001/05/27/2001-indianapolis-500
Grégoire's red/yellow layout follows the opening-day photo:
https://indymotorspeedway.com/j2001-05-06.html
Witherill's qualifying photo guides the base colors, with race-day sponsorship:
https://www.indycar.com/news/2021/11/11-26-witherill
Boat's colors follow the contemporary description of his throwback paint:
https://www.latimes.com/archives/la-xpm-2001-may-18-sp-65018-story.html
The #77 paint layout and small details across the new cars are approximated.
"""

import numpy as np

from build_phoenix_liveries import number_panel, overlay
from build_target_liveries import build as bake_target
from build_witherill_livery import paint as witherill_base
from livery_baker import bake, lettering


WHITE = (235, 238, 230)
INK = (20, 24, 29)
RED = (185, 23, 36)
SILVER = (184, 197, 203)
GREEN = (17, 81, 60)
LIME = (105, 204, 39)
BLUE = (31, 57, 110)
YELLOW = (237, 199, 37)
BURGUNDY = (104, 29, 43)
CREAM = (234, 210, 156)


def two_tone(points, panel, base, trim, wing):
    x, y, z = points.T
    colours = np.tile(base, (len(points), 1)).astype(np.uint8)
    if "Wing" in panel or "Endplate" in panel:
        colours[:] = wing
    if panel == "Nose" or panel.startswith("SidepodExit"):
        shoulder = .39 + .08 * np.clip((z - .35) / 1.15, 0, 1)
        lower_side = (z > -.83) & (abs(x) > .40) & (y < shoulder)
        colours[lower_side] = trim
    return colours


def gordon(points, panel):
    x, y, z = points.T
    colours = two_tone(points, panel, WHITE, GREEN, GREEN)
    if panel == "RearWing":
        colours[:] = WHITE
    if panel == "Nose":
        sweep = .423 + .08 * np.clip((z - .35) / 1.15, 0, 1)
        colours[(z > -.7) & (abs(x) > .43) & (abs(y - sweep) < .009)] = GREEN
    return colours


def mcgehee(points, panel):
    x, y, z = points.T
    colours = two_tone(points, panel, WHITE, INK, WHITE)
    if panel.startswith("Rear"):
        colours[:] = GREEN if panel == "RearGearboxCover" else LIME
    if panel == "Nose":
        colours[(z < -1.86 + .24 * abs(x)) | ((z > -.8) & (y < .155))] = LIME
    return colours


def gregoire(points, panel):
    x, y, z = points.T
    colours = two_tone(points, panel, YELLOW, RED, RED)
    if panel == "Nose":
        boundary = .60 - .10 * (z - .30)
        sidepod = (z > -.85) & (abs(x) > .38)
        colours[sidepod & (y < boundary)] = RED
        colours[sidepod & (abs(y - boundary) < .016)] = WHITE
        colours[(z < -1.5) & (y < .17)] = RED
    return colours


def goodyear(points, panel):
    x, y, z = points.T
    colours = two_tone(points, panel, SILVER, RED, RED)
    if panel == "Nose":
        colours[(z > -.80) & (abs(x) > .47) & (y < .54)] = RED
    if panel.startswith("Mirror"):
        colours[:] = RED
    return colours


def jaques(points, panel):
    x, y, z = points.T
    colours = two_tone(points, panel, BURGUNDY, INK, BURGUNDY)
    if panel == "Nose":
        side = (z > -.84) & (abs(x) > .42)
        stripe = .428 + .08 * np.clip((z - .35) / 1.15, 0, 1)
        colours[side & (abs(y - stripe) < .018)] = CREAM
        colours[(z < -1.80) & (abs(x) < .055)] = CREAM
    return colours


def boat(points, panel):
    x, y, z = points.T
    colours = two_tone(points, panel, WHITE, BLUE, WHITE)
    if panel == "Nose":
        nose = z < -.78
        colours[nose & (abs(x) > .029) & (abs(x) < .044)] = RED
        colours[nose & (abs(x) >= .044) & (abs(x) < .061)] = BLUE
        side = (z > -.84) & (abs(x) > .41)
        edge = .411 + .08 * np.clip((z - .35) / 1.15, 0, 1)
        colours[side & (abs(y - edge) < .016)] = RED
    return colours


def bake_variant(driver, number, digits, background, body, primary, secondary, wing_text, base_paint=None):
    filename = f"{driver}_2001_indy500.png"
    plate = number_panel(number, digits, background)
    sponsor = lettering(primary[0], primary[1], True)
    secondary_art = lettering(secondary[0], secondary[1], True)
    wing = lettering(wing_text[0], wing_text[1], True)
    decals = [
        (sponsor, .28, .295, .98, .105),
        (secondary_art, .78, .695, .61, .060),
    ]
    if base_paint is None:
        decals.append((plate, .34, .833, .22, .143))

    def paint(points, normal, panel):
        x, y, z = points.T
        colours = base_paint(points, normal, panel) if base_paint else body(points, panel)
        if panel == "Nose" and abs(normal[0]) > .45:
            facing = -np.sign(normal[0])
            exterior = x * normal[0] > 0
            for art, centre_z, centre_y, width, height in decals:
                u = .5 + (z - centre_z) * facing / width
                overlay(colours, art, np.where(exterior, u, -1), .5 - (y - centre_y) / height)
        if panel == "Nose" and normal[1] > .45 and base_paint is None:
            overlay(colours, plate, .5 - x / .244, .5 - (z + 1.62) / .242)
        if panel == "RearWing" and normal[1] > .45:
            overlay(colours, wing, .5 - x / .84, .5 - (z - 2.30) / .145)
        return colours

    bake(paint, filename)


if __name__ == "__main__":
    bake_variant("robby_mcgehee", "10", INK, WHITE, mcgehee,
                 ("CURE AUTISM NOW", WHITE), ("CAHILL RACING", INK), ("CURE AUTISM NOW", INK))
    bake_variant("cory_witherill", "16", BLUE, WHITE, None,
                 ("RadioShack", RED), ("Oldsmobile", WHITE), ("RadioShack", WHITE), witherill_base)
    bake_variant("stephan_gregoire", "36", INK, YELLOW, gregoire,
                 ("DELCO REMY", WHITE), ("MENARDS", INK), ("MENARDS", WHITE))
    bake_variant("robby_gordon", "41", INK, WHITE, gordon,
                 ("CONSECO", WHITE), ("AJ FOYT - RCR", GREEN), ("CONSECO", GREEN))
    bake_target("49", "NICOLAS MINASSIAN", "nicolas_minassian_2001_indy500.png")
    bake_variant("scott_goodyear", "52", INK, SILVER, goodyear,
                 ("THERMOS", WHITE), ("Grill2Go", RED), ("INFINITI", WHITE))
    bake_variant("jaques_lazier", "77", INK, CREAM, jaques,
                 ("Classmates.com", WHITE), ("JONATHAN BYRD'S", CREAM), ("Classmates.com", WHITE))
    bake_variant("billy_boat", "98", INK, WHITE, boat,
                 ("CURB RECORDS", WHITE), ("AGAJANIAN - BECK", BLUE), ("CURB RECORDS", BLUE))
