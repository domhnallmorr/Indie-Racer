"""Jeret Schroeder #9, approximate reconstruction from two supplied photos.

The first photo guides the dark wings, silver body and twin nose stripes.
The second informs red accents. Obscured side branding is kept minimal;
the differing wing schemes are documented rather than claimed event-exact.
"""
from livery_baker import *
from PIL import ImageDraw, ImageFilter

SILVER = (213, 221, 225)
WHITE = (240, 242, 233)
NAVY = (18, 23, 43)
RED = (206, 36, 43)


def number_panel():
    im = Image.new('RGBA', (250, 210), (*WHITE, 255))
    d = ImageDraw.Draw(im)
    d.rectangle((2, 2, 247, 207), outline=NAVY, width=6)
    raw = Image.fromarray(lettering('9', NAVY, True, 'Arial'))
    im.alpha_composite(raw.resize((180, 180), Image.Resampling.LANCZOS), (35, 15))
    return np.asarray(im)


def firehawk_logo():
    raw = Image.fromarray(lettering('FIREHAWK', RED, True))
    im = Image.new('RGBA', (raw.width + 16, raw.height + 16))
    im.alpha_composite(raw, (8, 8))
    out = Image.new('RGBA', im.size, (*WHITE, 255))
    out.putalpha(im.getchannel('A').filter(ImageFilter.MaxFilter(13)))
    out.alpha_composite(im)
    return np.asarray(out)


number = number_panel()
firehawk = firehawk_logo()
firestone = lettering('Firestone', RED, True, 'Georgia')
pdm = lettering('PDM', NAVY, True)
racing = lettering('RACING', NAVY)
driver = lettering('JERET SCHROEDER', NAVY, True)
oldsmobile = lettering('Oldsmobile', NAVY)
bosch = lettering('BOSCH', NAVY, True)


def overlay(c, art, u, v):
    hit = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
    rgba = art[(v[hit] * art.shape[0]).astype(int), (u[hit] * art.shape[1]).astype(int)]
    a = rgba[:, 3:4] / 255
    c[hit] = (rgba[:, :3] * a + c[hit] * (1 - a)).astype(np.uint8)


def paint(p, normal, name):
    x, y, z = p.T
    c = np.tile(SILVER, (len(p), 1)).astype(np.uint8)
    if 'Wing' in name:
        c[:] = NAVY
    elif 'Endplate' in name:
        c[:] = SILVER
        c[(z < -2.13) | (z > 2.43)] = RED
        c[y < .12] = RED
    else:
        # White/silver body, narrow dark lower sill and two longitudinal rails.
        c[(y < .13) & (z > -.8)] = NAVY
        if normal[1] > .45:
            nose = (z < -.77) & (z > -2.14)
            c[nose & (abs(x) > .015) & (abs(x) < .036)] = NAVY
        if name.startswith('Mirror'):
            c[y > .48] = RED
        if name == 'RollHoopFairing':
            c[:] = WHITE
    if abs(normal[0]) > .30 and 'Wing' not in name and not name.startswith(('Mirror', 'SidepodExit')):
        if 'RearEndplate' in name:
            decals = [(number, 2.30, .82, .17, .15)]
        elif 'FrontEndplate' in name:
            decals = [(firestone, -2.035, .16, .25, .045)]
        else:
            # Team lettering is an inferred substitute for unreadable sponsors.
            decals = [(pdm, .42, .32, .54, .13),
                      (racing, .42, .22, .40, .035),
                      (number, .49, .818, .18, .135),
                      (driver, -.37, .53, .37, .024),
                      (oldsmobile, .83, .725, .38, .04),
                      (firestone, -.27, .45, .32, .045),
                      (bosch, 1.33, .29, .19, .035)]
        for art, cz, cy, w, h in decals:
            overlay(c, art, (z - cz) / w * (-1 if normal[0] > 0 else 1) + .5, .5 - (y - cy) / h)
    if normal[1] > .45:
        if name == 'Nose':
            overlay(c, number, .5 - x / .24, .5 - (z + 1.62) / .23)
            overlay(c, pdm, .5 - x / .24, .5 - (z + 1.06) / .13)
        if name == 'RearWing':
            overlay(c, firehawk, x / 1.0 + .5, (z - 2.30) / .25 + .5)
    return c


if __name__ == '__main__':
    bake(paint, 'jeret_schroeder_2001.png')
