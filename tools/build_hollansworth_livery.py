"""Bake the Homestead #27 onto the shared car atlas.

The 2001 IRL box score identifies the Blueprint Racing Special. The red upper
body, white middle and blue sidepods follow Blueprint's April 2000 team release.
Decal placement and wing treatment are estimates for the 2001 race.
"""

import numpy as np

from build_phoenix_liveries import bake_car


WHITE = (244, 244, 237)
BLUE = (23, 59, 121)
RED = (190, 30, 47)


def blueprint_paint(colours, points, panel):
    x, y, z = points.T
    if "Wing" in panel or "Endplate" in panel:
        colours[:] = BLUE
        return
    if panel.startswith("Mirror"):
        colours[:] = RED
        return

    deck = .48 - .06 * np.clip(z, 0, 1.8)
    sidepod = (z > -.95) & (abs(x) > .31) & (y < .445)
    nose_cap = (z < -.85) & (abs(x) < .07 + .027 * (z + 2.25)) & (y > .185)
    colours[(y > deck) | nose_cap] = RED
    colours[sidepod | (y < .15)] = BLUE


if __name__ == "__main__":
    bake_car(
        "john_hollansworth_2001_homestead.png", "27", WHITE, BLUE, WHITE, WHITE,
        blueprint_paint, ("BLUEPRINT RACING", WHITE, True), [
            (("Oldsmobile", WHITE, True), (.83, .688, .44, .054)),
        ],
    )
