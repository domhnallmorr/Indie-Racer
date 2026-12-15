"""Bake October Chevy 500 liveries on the shared open-wheel atlas.

The IRL notebook documents the tributes. The broadcast shows Ray's backup
at 16:40 and Ward's red sidepods and blue nose at 29:00. Fine decal artwork
and unseen placement are estimated. The McGehee variant starts from the
documented Chicagoland sponsor layout.

https://au.motorsport.com/indycar/news/irl-notebook-2001-10-04/1931168/
https://doctorindy.com/wp-content/uploads/2026/04/2001_IRL_OfficialBoxScores.pdf#page=13
https://www.youtube.com/watch?v=aK35HqRBSQA
https://www.champcarstats.com/races/2001i13.htm
"""

from math import cos, pi, sin

import numpy as np
from PIL import Image, ImageDraw

from build_gateway_2001_liveries import paint_menninga
from build_jaques_livery import paint as paint_schmidt, side as schmidt_decals
from build_luyendyk_livery import CREAM, SCARLET, paint as paint_treadway
from build_phoenix_liveries import INK, NAVY, PURPLE, RED, WHITE, bake_car, overlay
from livery_baker import bake, lettering


def american_flag():
    image = Image.new("RGBA", (494, 260), (248, 246, 239, 255))
    draw = ImageDraw.Draw(image)
    for row in range(0, 13, 2):
        draw.rectangle((0, row * 20, 493, row * 20 + 19), fill=RED)
    draw.rectangle((0, 0, 197, 139), fill=NAVY)
    for row in range(9):
        for column in range(6 - row % 2):
            x = (column + .5 + .5 * (row % 2)) * 198 / 6
            y = (row + 1) * 14
            points = []
            for corner in range(10):
                angle = corner * pi / 5 - pi / 2
                radius = 5 if corner % 2 == 0 else 2
                points.append((x + radius * cos(angle), y + radius * sin(angle)))
            draw.polygon(points, fill=WHITE)
    return np.asarray(image)


def red_cross_badge():
    image = Image.new("RGBA", (420, 116), (248, 246, 239, 255))
    draw = ImageDraw.Draw(image)
    draw.rectangle((43, 16, 69, 100), fill=RED)
    draw.rectangle((14, 45, 98, 71), fill=RED)
    wordmark = Image.fromarray(lettering("AMERICAN RED CROSS", INK, True))
    wordmark.thumbnail((296, 67), Image.Resampling.LANCZOS)
    image.alpha_composite(wordmark, (111, (116 - wordmark.height) // 2))
    return np.asarray(image)


def side_mark(colours, points, normal, art, z_centre, y_centre, width, height):
    x, y, z = points.T
    sign = np.sign(normal[0])
    u = .5 - (z - z_centre) * sign / width
    overlay(colours, art, np.where(x * sign > 0, u, -1), .5 - (y - y_centre) / height)


def engine_cover(colours, points, normal, art, z_centre, y_centre, width, height):
    x, y, z = points.T
    # Keep engine cover graphics off the sidepods and roll hoop.
    visible = (abs(x) < .35) & (y > .52)
    u = .5 - (z - z_centre) * np.where(x >= 0, 1, -1) / width
    v = .5 - (y - y_centre) / height
    if normal[1] > .65:
        v = .16 + abs(x) / .36
    overlay(colours, art, np.where(visible, u, -1), v)


def paint_ray(colours, points, panel):
    x, y, z = points.T
    if panel == "Nose" or panel.startswith("SidepodExit"):
        belt = .38 - .04 * np.clip(z, 0, 1.6)
        colours[(z > -.76) & (y < belt) & (abs(x) > .27)] = NAVY
    if panel.startswith(("RearWing", "RearEndplate", "FrontEndplate")):
        colours[:] = NAVY


def paint_cheever(colours, points, panel):
    x, y, z = points.T
    if panel.startswith(("RearWing", "RearEndplate", "FrontWing", "FrontEndplate")):
        colours[:] = NAVY
    elif panel == "Nose" or panel.startswith("SidepodExit"):
        stripe = .16 + .035 * np.sin(3 * z) + .022 * np.clip(z, -.5, 1.6)
        colours[(z > -.78) & (y < stripe + .07)] = NAVY
        colours[(z > -.78) & (abs(y - stripe - .07) < .018)] = RED
        nose = (z < -.78) & (abs(x) > .025 + .055 * (z + 2.28))
        colours[nose & (y > .24)] = RED


def paint_ward(colours, points, panel):
    x, y, z = points.T
    if panel.startswith(("RearWing", "RearEndplate")):
        colours[:] = RED
        colours[z > 2.43] = WHITE
    elif panel == "Nose" or panel.startswith("SidepodExit"):
        sidepod = (z > -.48 + .22 * abs(x)) & (abs(x) > .33)
        colours[sidepod] = RED
        colours[sidepod & (y > .43)] = WHITE
        colours[(z > .36) & (y > .86 - .20 * (z - .36)) & (abs(x) < .33)] = RED


def main():
    flag = american_flag()
    cross = red_cross_badge()
    blessing = lettering("GOD BLESS AMERICA", WHITE, True)

    def decorate(points, normal, panel, colours, number):
        x, y, z = points.T
        if panel == "Nose":
            if number in {"4", "51", "98"}:
                width, height = {"4": (.78, .53), "51": (.78, .40), "98": (.28, .15)}[number]
                engine_cover(colours, points, normal, flag, 1.0, .69, width, height)
            if number == "3" and abs(normal[0]) > .45:
                side_mark(colours, points, normal, blessing, .805, .722, .35, .038)
            if abs(normal[0]) > .55:
                if number == "15":
                    side_mark(colours, points, normal, flag, .36, .295, 1.05, .19)
                if number in {"5", "10", "11", "14"}:
                    side_mark(colours, points, normal, flag, -.30, .39, .16, .084)
                if number == "51":
                    side_mark(colours, points, normal, cross, .38, .341, 1.02, .22)
            if number == "55" and normal[1] > .45:
                overlay(colours, flag, .5 - x / .18, .5 - (z + 1.07) / .10)
        if panel.startswith(("Nose", "SidepodExit")) and normal[1] > .45:
            if number == "24":
                overlay(colours, flag, .5 - (z - .30) / .28, .5 + (abs(x) - .55) / .145)
            if number in {"5", "21"}:
                overlay(colours, cross, .5 - (z - .29) / .37, .5 + (abs(x) - .55) / .104)
        if panel.startswith("RearEndplate") and number in {"3", "55"} and abs(normal[0]) > .65:
            side_mark(colours, points, normal, flag, 2.39, .865, .15, .079)
        if panel == "RearWing" and number == "99" and normal[1] > .45:
            overlay(colours, flag, .5 - (x - .37) / .18, .5 - (z - 2.36) / .10)

    def tribute(number):
        def apply(points, normal, panel, colours):
            decorate(points, normal, panel, colours, number)
        return apply

    # These cars retain the earlier base artwork wherever the tribute does not overlap.
    for number, name, suffix in [
        ("3", "al_unser_jr", ""),
        ("4", "sam_hornish", ""),
        ("10", "robby_mcgehee", "_chicagoland"),
        ("14", "eliseo_salazar", ""),
        ("15", "sarah_fisher", ""),
        ("21", "felipe_giaffone", ""),
        ("24", "robbie_buhl", ""),
        ("55", "shigeaki_hattori", ""),
        ("98", "billy_boat", ""),
    ]:
        bake(tribute(number), f"{name}_2001_texas_october.png",
             base_filename=f"{name}_2001{suffix}.png")

    bake_car("greg_ray_2001_texas_october.png", "11", WHITE, INK, WHITE, WHITE,
             paint_ray, ("A.J. FOYT RACING", WHITE, True), [
                 (("INFINITI", NAVY, True), (.89, .681, .47, .070)),
                 (("GREG RAY", NAVY, True), (-.34, .488, .25, .036)),
             ], decorate=tribute("11"))
    bake_car("eddie_cheever_2001_texas_october.png", "51", WHITE, INK, WHITE, WHITE,
             paint_cheever, None, [
                 (("CHEEVER INDY RACING", NAVY, True), (.34, .477, .61, .043)),
                 (("INFINITI", WHITE, True), (.52, .183, .39, .043)),
             ], rear_wing_text="INFINITI", decorate=tribute("51"))
    bake_car("jeff_ward_2001_texas_october.png", "35", NAVY, INK, WHITE, WHITE,
             paint_ward, ("FARM AID", WHITE, True), [
                 (("ON CMT", WHITE, True), (.42, .228, .36, .064)),
                 (("INFINITI", WHITE, True), (.88, .676, .45, .061)),
                 (("MENARDS", WHITE, True), (-.35, .446, .30, .041)),
             ])
    bake_car("chris_menninga_2001_texas_october.png", "92", WHITE, INK, WHITE, WHITE,
             paint_menninga, ("PLANET HOLLYWOOD", PURPLE, True), [
                 (("METRO RACING", PURPLE, True), (.42, .235, .60, .050)),
                 (("HEMELGARN", WHITE, True), (.91, .635, .46, .048)),
             ])

    big_tex = lettering("BIG TEX TRAILERS", SCARLET, True)
    treadway_name = lettering("RICK TREADWAY", CREAM, True)
    lazzaro_name = (lettering("ANTHONY LAZZARO", INK, True), -.02, .565, .28, .031)
    lazzaro_decals = [*schmidt_decals, lazzaro_name]

    def treadway(points, normal, panel):
        colours = paint_treadway(points, normal, panel, treadway_name, primary_sponsor=big_tex)
        decorate(points, normal, panel, colours, "5")
        return colours

    def lazzaro(points, normal, panel):
        colours = paint_schmidt(points, normal, panel, lazzaro_decals)
        decorate(points, normal, panel, colours, "99")
        return colours

    bake(treadway, "rick_treadway_2001_texas_october.png")
    bake(lazzaro, "anthony_lazzaro_2001_texas_october.png")


if __name__ == "__main__":
    main()
