"""Bake Cheever's #51 sidepod decals from the Richmond onboard footage.

https://www.youtube.com/watch?v=OOajlJK5qLc&t=1190s
"""

import numpy as np

from build_phoenix_liveries import INK, WHITE, overlay
from build_texas_2001_liveries import build_cheever
from livery_baker import infiniti_logo


def build():
    logo = infiniti_logo(WHITE)

    def paint_sidepods(colours, points):
        x, y, z = points.T
        for side in (-1, 1):
            lateral = side * x - .52
            deck = (abs(lateral) < .17) & (z > -.38) & (z < .94) & (y > .45) & (y < .66)
            colours[deck] = INK
            u = .5 + (z - .17) * -side / .59
            v = .5 + lateral / .26
            overlay(colours, logo, np.where(deck, u, -1), v)

    build_cheever("eddie_cheever_2001_richmond.png", paint_sidepods)


if __name__ == "__main__":
    build()
