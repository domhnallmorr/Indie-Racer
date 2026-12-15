"""Shared Penske paint from the supplied #68 photo, with #66/#68 variants.

Rebuild both using the existing position-projected vector artwork pipeline.
Small sponsor lettering and unseen surfaces are approximations.
"""
from livery_baker import *
from PIL import ImageDraw

IVORY = (232, 235, 232)
SCARLET = (224, 25, 34)
INK = (16, 20, 22)
BLUE = (24, 44, 92)


def mobil_one():
    im = Image.new('RGBA', (900, 210))
    for text, colour, box in [('M', BLUE, (0, 10, 180, 180)),
                               ('o', SCARLET, (170, 10, 140, 180)),
                               ('bil', INK, (305, 10, 345, 180)),
                               ('1', IVORY, (730, 22, 115, 158))]:
        if text == '1':
            ImageDraw.Draw(im).rectangle((695, 2, 890, 205), fill=INK)
        im.alpha_composite(Image.fromarray(lettering(text, colour, True)).resize(box[2:], Image.Resampling.LANCZOS), box[:2])
    return np.asarray(im)


def penske_badge():
    im = Image.new('RGBA', (740, 240), (*IVORY, 255))
    for text, colour, box in [('PENSKE', SCARLET, (25, 16, 690, 120)),
                               ('RACING', BLUE, (155, 150, 430, 65))]:
        im.alpha_composite(Image.fromarray(lettering(text, colour, True)).resize(box[2:], Image.Resampling.LANCZOS), box[:2])
    return np.asarray(im)


def chevron():
    im = Image.new('RGBA', (160, 140))
    ImageDraw.Draw(im).polygon([(0, 0), (160, 0), (160, 140), (80, 65), (0, 140)], fill=SCARLET)
    return np.asarray(im)


mobil = mobil_one()
penske = penske_badge()
united = lettering('UnitedAuto', INK, True)
firestone = lettering('Firestone', IVORY, True)
bosch = lettering('BOSCH', IVORY, True)
shell = lettering('SHELL', IVORY, True)
roof = chevron()


def overlay(c, art, u, v):
    hit = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
    rgba = art[(v[hit] * art.shape[0]).astype(int), (u[hit] * art.shape[1]).astype(int)]
    alpha = rgba[:, 3:4] / 255
    c[hit] = (rgba[:, :3] * alpha + c[hit] * (1 - alpha)).astype(np.uint8)


def build(number_text, driver_name, filename):
    number = lettering(number_text, INK, True, 'Impact')
    driver = lettering(driver_name, INK, True)

    def paint(p, normal, name):
        x, y, z = p.T
        c = np.tile(IVORY, (len(p), 1)).astype(np.uint8)
        if name == 'RearWing':
            c[z < 2.22] = SCARLET
        elif 'RearEndplate' in name or 'FrontEndplate' in name:
            c[:] = SCARLET
        elif name == 'FrontWing':
            c[abs(x) > .67] = SCARLET
        else:
            # Rear red wedge rises diagonally behind the Mobil 1 white panel.
            c[z > .91 + .67 * (y - .20)] = SCARLET
            # Broad red band across the nose ahead of the cockpit, white tip.
            c[(z > -1.55 + .35 * y) & (z < -.70 + .35 * y)] = SCARLET
            if name == 'RollHoopFairing':
                c[y > .97] = SCARLET
        if abs(normal[0]) > .30 and 'Wing' not in name and not name.startswith(('SidepodExit', 'Mirror')):
            if 'RearEndplate' in name:
                decals = [(penske, 2.30, .80, .32, .135)]
            elif 'FrontEndplate' in name:
                decals = [(bosch, -2.035, .16, .24, .055)]
            else:
                decals = [(mobil, .7, .66, .53, .095),
                          (united, .78, .745, .34, .042),
                          (number, .49, .818, .2, .135),
                          (roof, .17, .60, .13, .10),
                          (driver, -.40, .51, .40, .028),
                          (shell, 1.39, .33, .20, .045),
                          (firestone, 1.39, .23, .25, .035)]
            for art, cz, cy, w, h in decals:
                overlay(c, art, (z - cz) / w * (-1 if normal[0] > 0 else 1) + .5, .5 - (y - cy) / h)
        if normal[1] > .45:
            if name == 'Nose':
                overlay(c, number, .5 - x / .172, .5 - (z + 1.74) / .215)
            if name == 'RearWing':
                overlay(c, penske, x / .89 + .5, (z - 2.33) / .22 + .5)
        return c

    bake(paint, filename)


if __name__ == '__main__':
    build('66', 'GIL DE FERRAN', 'gil_de_ferran_2001.png')
    build('68', 'HELIO CASTRONEVES', 'helio_castroneves_2001.png')
