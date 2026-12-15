"""Bake five race-specific liveries for the August 2001 Kentucky round.

The ABC broadcast shows the Kelley rear wings, Ward's new paint, and the
McGehee and Treadway entries. Fine artwork and unshown decal positions are
approximated using the published sponsor lists.
https://www.youtube.com/watch?v=jLgiaHQBVzk&t=501s
https://www.crash.net/indycar/news/13449/1/heritage-sings-again
https://www.crash.net/indycar/news/13421/1/mcgehee-enters-kentucky-on-victory-roll
https://au.motorsport.com/indycar/news/irl-rick-treadway-kentucky-preview/1911464/
"""

from build_luyendyk_livery import build as build_meijer
from build_mcgehee_livery import build as build_cahill
from build_phoenix_liveries import INK, NAVY, RED, WHITE, bake_car
from build_sharpe_livery import build as build_kelley
from livery_baker import BLACK, YELLOW, lettering


def paint_mellencamp(colours, points, panel):
    x, y, z = points.T
    if "FrontWing" in panel or "FrontEndplate" in panel:
        colours[:] = NAVY
    elif "RearWing" in panel or "RearEndplate" in panel:
        colours[:] = RED
        colours[z > 2.37] = NAVY
    elif panel == "Nose" or panel.startswith("SidepodExit"):
        red_start = .20 - .65 * (y - .43) + .18 * abs(x)
        colours[z > red_start] = RED
        # Leave the sidepod lettering clear of the white diagonal.
        stripe = (z > red_start) & (z < red_start + .075)
        colours[stripe & ((abs(x) < .45) | (y > .40) | (y < .19))] = WHITE
        colours[(z > red_start + .27) & (z < red_start + .31) & (y > .46)] = WHITE


if __name__ == "__main__":
    build_meijer("RICK TREADWAY", "rick_treadway_2001_kentucky.png")
    bake_car("jeff_ward_2001_kentucky.png", "35", NAVY, INK, WHITE, WHITE,
             paint_mellencamp, ("MELLENCAMP", WHITE, True), [
                 (("TAKE A RIDE WITH US", WHITE, True), (.42, .231, .83, .048)),
                 (("PEACEFUL WORLD", WHITE, True), (.90, .681, .44, .050)),
                 (("MENARDS", WHITE, True), (-.36, .445, .30, .047)),
             ])
    build_cahill("robby_mcgehee_2001_kentucky.png", [
        (lettering("Pringles", WHITE, True, "Georgia"), .37, .334, .96, .149),
        (lettering("Parallaxmusic.com", WHITE, True), .41, .230, .73, .045),
        (lettering("CINCINNATI AIRPORT MARRIOTT", WHITE, True), .86, .629, .49, .036),
        (lettering("DOLLAR RENT A CAR", WHITE, True), -.42, .407, .36, .038),
    ])
    build_kelley("scott_sharpe_2001_kentucky.png", "8", "SHARP", YELLOW)
    build_kelley("mark_dismore_2001_kentucky.png", "28", "DISMORE", BLACK)
