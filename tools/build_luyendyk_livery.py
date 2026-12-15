"""Arie Luyendyk #5 Meijer, reconstructed from three user-supplied photos.

Front views guide the 2001 colours/nose/wings; the possibly later side photo
guides obscured sidepod lettering. Fine badges and unseen surfaces are inferred.
"""
from livery_baker import *
from PIL import ImageDraw

CREAM = (235, 235, 221)
SCARLET = (200, 21, 39)
GOLD = (244, 207, 26)
INK = (20, 23, 25)


def meijer_logo():
    im = Image.new('RGBA', (1000, 260))
    raw = Image.fromarray(lettering('MEIJER', SCARLET, True, 'Georgia'))
    im.alpha_composite(raw.resize((980, 210), Image.Resampling.LANCZOS), (10, 50))
    d = ImageDraw.Draw(im)
    d.rectangle((431, 8, 464, 39), fill=GOLD)
    d.rectangle((481, 8, 514, 39), fill=GOLD)
    return np.asarray(im)


def number_panel():
    im = Image.new('RGBA', (200, 230), (*CREAM, 255))
    raw = Image.fromarray(lettering('5', INK, True, 'Impact'))
    im.alpha_composite(raw.resize((148, 205), Image.Resampling.LANCZOS), (26, 12))
    return np.asarray(im)


meijer = meijer_logo()
number = number_panel()
coke = lettering('Coca-Cola', CREAM, True, 'Segoe Script')
coke_red = lettering('Coca-Cola', SCARLET, True, 'Segoe Script')
sprint = lettering('Sprint PCS', CREAM, True)
bosch = lettering('BOSCH', CREAM, True)
firestone = lettering('Firestone', CREAM, True)
oldsmobile = lettering('OLDSMOBILE', INK, True)


def overlay(c, art, u, v):
    hit = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
    rgba = art[(v[hit] * art.shape[0]).astype(int), (u[hit] * art.shape[1]).astype(int)]
    a = rgba[:, 3:4] / 255
    c[hit] = (rgba[:, :3] * a + c[hit] * (1 - a)).astype(np.uint8)


def paint(p, normal, name, driver, *, primary_sponsor=meijer):
    x, y, z = p.T
    c = np.tile(CREAM, (len(p), 1)).astype(np.uint8)
    if 'RearWing' in name or 'Endplate' in name:
        c[:] = SCARLET
    elif name != 'FrontWing':
        # Red shoulder decks above cream sides; thin yellow separation stripe.
        edge = .48 - .025 * np.clip(z, 0, 1.6)
        c[y > edge] = SCARLET
        if abs(normal[0]) > .45:
            c[(y >= edge - .008) & (y <= edge)] = GOLD
        # Red floor sill and rising rear sweep framing the Meijer side panel.
        c[y < .15] = SCARLET
        c[z > 1.17 + .45 * (y - .2)] = SCARLET
        # Cream airbox and engine-cover cap from the early front references.
        c[(z > .15) & (y > .76 - .09 * np.clip(z - .4, 0, 1))] = CREAM
        nose = z < -.78
        c[nose] = CREAM
        width = .035 + .20 * np.clip((z + 2.27) / 1.49, 0, 1)
        c[nose & (abs(x) < width)] = SCARLET
        if normal[1] > .45:
            c[nose & (abs(x) >= width) & (abs(x) < width + .009)] = GOLD
        if name == 'RollHoopFairing':
            c[:] = CREAM
    if abs(normal[0]) > .30 and 'Wing' not in name and not name.startswith(('Mirror', 'SidepodExit')):
        if 'RearEndplate' in name:
            decals = [(firestone, 2.30, .84, .31, .055), (bosch, 2.30, .73, .24, .045)]
        elif 'FrontEndplate' in name:
            decals = [(bosch, -2.035, .16, .23, .045)]
        else:
            decals = [(primary_sponsor, .36, .295, 1.05, .19),
                      (number, .49, .818, .19, .135),
                      (sprint, .76, .665, .56, .075),
                      (coke_red, .754, .768, .27, .046),
                      (driver, -.40, .51, .39, .025),
                      (oldsmobile, -1.13, .25, .29, .035),
                      (bosch, 1.39, .24, .22, .045)]
        for art, cz, cy, w, h in decals:
            overlay(c, art, (z - cz) / w * (-1 if normal[0] > 0 else 1) + .5, .5 - (y - cy) / h)
    if normal[1] > .45:
        if name == 'Nose':
            overlay(c, number, .5 - x / .20, .5 - (z + 1.69) / .25)
            overlay(c, coke, .5 - x / .27, .5 - (z + 1.30) / .13)
            overlay(c, sprint, .5 - x / .28, .5 - (z + 1.04) / .12)
        if name == 'FrontWing':
            overlay(c, primary_sponsor, .5 - (abs(x) - .53) / .48, .5 - (z + 2.035) / .22)
        if name == 'RearWing':
            overlay(c, firestone, x / .85 + .5, (z - 2.30) / .20 + .5)
    return c


def build(driver_name, filename):
    driver = lettering(driver_name, CREAM, True)
    bake(lambda points, normal, panel: paint(points, normal, panel, driver), filename)


if __name__ == '__main__':
    build('ARIE LUYENDYK', 'arie_luyendyk_2001.png')
