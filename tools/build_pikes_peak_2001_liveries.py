"""Bake Hearn's #99 and Roe's #81 from the June 2001 Pikes Peak grid.

The ABC broadcast shows the yellow/red #99 and white/orange-red #81.
Fine sponsor artwork and unseen surfaces are approximate.
https://www.youtube.com/watch?v=f75ZtXIDcik&t=463s
https://www.youtube.com/watch?v=f75ZtXIDcik&t=478s
"""

from build_jaques_livery import build as build_schmidt
from build_phoenix_liveries import INK, WHITE, bake_car


ORANGE_RED = (194, 59, 32)


def roe_paint(colours, points, panel):
    x, y, z = points.T
    if "Wing" in panel or "Endplate" in panel or panel.startswith("Mirror"):
        colours[:] = ORANGE_RED
        return
    if panel == "Nose":
        nose_band = (z > -1.60 + .22 * abs(x)) & (z < -1.19 + .38 * abs(x))
        colours[nose_band] = ORANGE_RED
        colours[(z > -.28) & (z < .29) & (abs(x) > .26) & (y > .50)] = ORANGE_RED


if __name__ == "__main__":
    build_schmidt("RICHIE HEARN", "richie_hearn_2001_pikes_peak.png")
    bake_car("billy_roe_2001_pikes_peak.png", "81", WHITE, INK, WHITE, WHITE,
             roe_paint, ("ZALI RACING", INK, True), [
                 (("Oldsmobile", INK), (.78, .638, .41, .045)),
                 (("BILLY ROE", INK, True), (-.34, .504, .28, .033)),
             ])
