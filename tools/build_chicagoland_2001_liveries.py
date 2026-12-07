"""Bake the four Delphi Indy 300 liveries onto the shared open-wheel atlas.

Team announcements confirm the sponsors. Redon and Herb use adjacent-season
colour references. Ward and McGehee carry over earlier 2001 base paint.
Decal artwork and placement are approximate.

Redon: https://www.theautochannel.com/news/2001/08/26/028169.html
Herb: https://au.motorsport.com/indycar/news/irl-racing-professionals-and-conquest-racing-enter-joliet-race/1919112/
Ward: https://www.theautochannel.com/news/2001/08/30/028541.html
McGehee: https://au.motorsport.com/indycar/news/irl-mcgehee-joliet-race-report/1920928/

2002 Redon palette: https://www.indycar.com/Photos/gallery?g=1386
2002 Herb palette: https://www.speedsport-magazine.com/motorsport/formula-level1/indycar/2002/photo-racing-professionals-g-force-gf05-chevrolet-herb-2567_-_2567.html
"""

from build_kentucky_2001_liveries import paint_mellencamp
from build_mcgehee_livery import build as build_cahill
from build_phoenix_liveries import INK, NAVY, RED, SILVER, WHITE, YELLOW, bake_car
from livery_baker import lettering


def paint_mi_jack(colours, points, panel):
    x, y, z = points.T
    if "Wing" in panel or "Endplate" in panel:
        colours[:] = RED
    elif panel == "Nose" or panel.startswith("SidepodExit"):
        engine_cover = .69 - .16 * (z - .35)
        rear_sweep = 1.28 + .58 * abs(x)
        colours[((z > .26) & (y > engine_cover)) | (z > rear_sweep)] = RED


def paint_star_registry(colours, points, panel):
    x, y, z = points.T
    if panel == "Nose" or panel.startswith("SidepodExit"):
        lower_sweep = .15 + .06 * abs(x)
        colours[(z > -.76) & (y < lower_sweep)] = SILVER


if __name__ == "__main__":
    bake_car("laurent_redon_2001_chicagoland.png", "34", YELLOW, INK, WHITE, WHITE,
             paint_mi_jack, ("MI-JACK", INK, True), [
                 (("HYPE ENERGY DRINK", WHITE, True), (.91, .710, .50, .066)),
                 (("CONQUEST RACING", INK, True), (.42, .223, .67, .044)),
             ])
    bake_car("jon_herb_2001_chicagoland.png", "18", INK, INK, WHITE, WHITE,
             paint_star_registry, ("STAR REGISTRY", WHITE, True), [
                 (("INTERNATIONAL", SILVER, True), (.42, .405, .49, .043)),
                 (("RACING PROFESSIONALS", WHITE, True), (.86, .675, .51, .049)),
             ])
    bake_car("jeff_ward_2001_chicagoland.png", "35", NAVY, INK, WHITE, WHITE,
             paint_mellencamp, ("MELLENCAMP", WHITE, True), [
                 (("TAKE A RIDE WITH US", WHITE, True), (.42, .231, .83, .048)),
                 (("FARM AID", WHITE, True), (.90, .681, .47, .086)),
                 (("MENARDS", WHITE, True), (-.36, .445, .30, .047)),
             ])
    build_cahill("robby_mcgehee_2001_chicagoland.png", [
        (lettering("Parallaxmusic.com", WHITE, True), .41, .335, 1.12, .127),
        (lettering("DOLLAR RENT A CAR", WHITE, True), .42, .220, .82, .061),
    ])
