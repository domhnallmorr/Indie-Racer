"""Jon Herb #6, adapted with permission from Carlson's 2001 Tri-Star #60.

Reference: https://www.speedsport-magazine.com/motorsport/formula-level1/indycar/2001/photo-tristar-motorsports-dallara-ir-01-oldsmobile-carlson-74_-_74.html
Navy paint and red/white stripes follow the visible front photo. Obscured sides
use inferred team lettering; this is not a verified Herb Indy 500 replica.
"""
from livery_baker import *
from PIL import ImageDraw

NAVY = (24, 32, 82)
WHITE = (235, 237, 228)
RED = (192, 29, 48)
INK = (18, 21, 28)
SILVER = (172, 180, 188)


def number_panel():
    raw = Image.fromarray(lettering('6', INK, True, 'Arial'))
    panel = Image.new('RGBA', (raw.width + 30, raw.height + 18), (*WHITE, 255))
    panel.alpha_composite(raw, (15, 9))
    return np.asarray(panel)


number = number_panel()
firestone = lettering('Firestone', WHITE, True, 'Georgia')
team = lettering('TRI STAR', WHITE, True)
motorsports = lettering('MOTORSPORTS', WHITE)
oldsmobile = lettering('Oldsmobile', WHITE)
bosch = lettering('BOSCH', WHITE, True)


def overlay(c, art, u, v):
    hit = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
    rgba = art[(v[hit] * art.shape[0]).astype(int), (u[hit] * art.shape[1]).astype(int)]
    a = rgba[:, 3:4] / 255
    c[hit] = (rgba[:, :3] * a + c[hit] * (1 - a)).astype(np.uint8)


def paint(p, normal, name, driver):
    x, y, z = p.T
    c = np.tile(NAVY, (len(p), 1)).astype(np.uint8)
    if 'RearEndplate' in name:
        c[:] = SILVER
    if 'Wing' not in name and 'Endplate' not in name:
        # A white band above the red shoulder stripe; taper down towards rear.
        edge = .47 - .045 * np.clip(z, 0, 1.7)
        if abs(normal[0]) > .45:
            c[(z > -.78) & (y > edge - .030) & (y < edge)] = RED
            c[(z > -.78) & (y >= edge) & (y < edge + .022)] = WHITE
        # Chevron wraps across nose, dipping forward at the centre.
        band = z - (-1.83 + .52 * abs(x))
        c[(z < -.78) & (band > -.055) & (band < .035)] = RED
        c[(z < -.78) & (band >= .035) & (band < .095)] = WHITE
        # Shoulder deck stripes visible on either side of the cockpit.
        if normal[1] > .45:
            path = .42 + .12 * np.clip((z + .7) / 1.8, 0, 1)
            side = (z > -.72) & (z < 1.28)
            c[side & (abs(abs(x) - path) < .034)] = WHITE
            c[side & (abs(x) > path + .034) & (abs(x) < path + .064)] = RED
    if abs(normal[0]) > .30 and 'Wing' not in name and not name.startswith(('Mirror', 'SidepodExit')):
        if 'RearEndplate' in name:
            decals = [(number, 2.30, .82, .15, .17)]
        elif 'FrontEndplate' in name:
            decals = [(firestone, -2.035, .16, .26, .045)]
        else:
            decals = [(team, .42, .33, .93, .14),
                      (motorsports, .42, .225, .72, .045),
                      (firestone, -.30, .46, .36, .05),
                      (number, .49, .818, .17, .135),
                      (driver, -.38, .535, .32, .028),
                      (oldsmobile, .83, .721, .4, .045),
                      (bosch, 1.37, .31, .20, .038)]
        for art, cz, cy, w, h in decals:
            overlay(c, art, (z - cz) / w * (-1 if normal[0] > 0 else 1) + .5, .5 - (y - cy) / h)
    if normal[1] > .45 and name == 'Nose':
        overlay(c, number, .5 - x / .24, .5 - (z + 1.57) / .23)
        overlay(c, oldsmobile, .5 - x / .15, .5 - (z + 2.02) / .09)
    return c


def build(driver_name, filename):
    driver = lettering(driver_name, WHITE, True)
    bake(lambda points, normal, panel: paint(points, normal, panel, driver), filename)


if __name__ == '__main__':
    build('JON HERB', 'jon_herb_2001.png')
