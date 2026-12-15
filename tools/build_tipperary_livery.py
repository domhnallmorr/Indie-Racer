"""Bake the player G-Force livery inspired by Tipperary's 2001 jersey."""

import numpy as np

from livery_baker import bake, lettering


BLUE = (20, 46, 122)
GOLD = (242, 165, 20)
WHITE = (247, 245, 234)
INK = (14, 26, 59)


def place_decal(colours, artwork, u, v, panel):
    inside = panel & (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
    height, width = artwork.shape[:2]
    rgba = artwork[(v[inside] * height).astype(int), (u[inside] * width).astype(int)]
    alpha = rgba[:, 3:4] / 255
    colours[inside] = rgba[:, :3] * alpha + colours[inside] * (1 - alpha)


def build():
    finches = lettering("FINCHES", INK, True, "Georgia")
    tipp = lettering("TIOBRAID ÁRANN", GOLD, True)
    nose_number = lettering("01", INK, True, "Impact")
    side_number = lettering("01", WHITE, True, "Impact")

    def paint(points, normal, panel):
        x, y, z = points.T
        colours = np.empty((len(points), 3), dtype=np.uint8)
        colours[:] = BLUE
        top = normal[1] > .30
        side = abs(normal[0]) > .45
        side_u_sign = -1 if normal[0] > 0 else 1

        if panel in ("Nose", "SidepodExit_045", "SidepodExit_047"):
            # Run the jersey's chest band along the sidepods and taper its ends.
            band_height = y - .035 * (z - .35)
            band = (band_height > .24) & (band_height < .455)
            front = -.80 + .70 * (band_height - .24)
            rear = 1.51 + 1.12 * (band_height - .24)
            colours[band & (z > front) & (z < rear) & (abs(x) > .27)] = GOLD
            sponsor_u = .5 + side_u_sign * (z - .27) / .89
            sponsor_height = .357 - .16 * (sponsor_u - .5) ** 2
            place_decal(colours, finches, sponsor_u,
                        .5 - (band_height - sponsor_height) / .116, side & (abs(x) > .47))

        if panel == "Nose":
            # The white jersey collar becomes a V immediately ahead of the cockpit.
            collar = z - .84 * abs(x)
            front_deck = (abs(x) < .33) & (y > .38)
            colours[(collar > -.98) & (collar < -.86) & front_deck] = WHITE
            colours[(collar > -1.025) & (collar < -1.004) & front_deck] = GOLD
            nose_tip = z - .37 * abs(x)
            colours[nose_tip < -1.54] = GOLD
            colours[(nose_tip >= -1.54) & (nose_tip < -1.515)] = WHITE
            place_decal(colours, nose_number, .5 - x / .19, .5 - (z + 1.78) / .25, top)
            place_decal(colours, side_number, .5 + side_u_sign * (z - .58) / .19,
                        .5 - (y - .724) / .16, side)
        elif panel == "FrontWing":
            colours[abs(x) > .49] = GOLD
            colours[(abs(x) > .465) & (abs(x) <= .49)] = WHITE
        elif panel.startswith("FrontEndplate"):
            colours[:] = GOLD
        elif panel == "RearWing":
            colours[z < 2.163] = WHITE
            place_decal(colours, tipp, .5 + x / .90, .5 + (z - 2.32) / .105, top)
        elif panel.startswith("RearEndplate"):
            colours[(y > .70) & (y < .735)] = GOLD
            place_decal(colours, side_number, .5 + side_u_sign * (z - 2.29) / .163,
                        .5 - (y - .815) / .124, side)

        return colours

    bake(paint, "tipperary_player_2001.png")


if __name__ == "__main__":
    build()
