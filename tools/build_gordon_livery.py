"""Robby Gordon Coors Light #42, projected from the supplied photo reference.

Uses the project's existing vector lettering and UV baker. Unseen surfaces and
small sponsor marks are inferred; event-specific #41 metadata is kept separate.
"""
from livery_baker import *
from PIL import ImageFilter

SILVER = (191, 199, 207)
BLUE = (30, 40, 113)
RED = (186, 24, 46)
WHITE = (244, 244, 239)
INK = (24, 27, 35)


def outlined(text, colour, family='Arial', border=WHITE):
    raw = Image.fromarray(lettering(text, colour, True, family))
    im = Image.new('RGBA', (raw.width + 12, raw.height + 12))
    im.alpha_composite(raw, (6, 6))
    out = Image.new('RGBA', im.size, (*border, 255))
    out.putalpha(im.getchannel('A').filter(ImageFilter.MaxFilter(9)))
    out.alpha_composite(im)
    return np.asarray(out)


def coors_light():
    im = Image.new('RGBA', (1100, 240))
    for art, box in [
        (outlined('Coors', RED, 'Segoe Script'), (0, 0, 640, 238)),
        (outlined('LIGHT', RED, 'Arial'), (625, 65, 465, 145)),
    ]:
        im.alpha_composite(Image.fromarray(art).resize(box[2:], Image.Resampling.LANCZOS), box[:2])
    return np.asarray(im)


logo = coors_light()
number = outlined('42', WHITE, 'Impact', BLUE)
be_cool = lettering('BE COOL', WHITE, True)
gordon = lettering('ROBBY GORDON', WHITE, True)
goodyear = lettering('GOODYEAR', (246, 207, 53), True)
bosch = lettering('BOSCH', RED, True)
red_mark = lettering('RED', RED, True)


def overlay(c, art, u, v):
    hit = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
    rgba = art[(v[hit] * art.shape[0]).astype(int), (u[hit] * art.shape[1]).astype(int)]
    alpha = rgba[:, 3:4] / 255
    c[hit] = (rgba[:, :3] * alpha + c[hit] * (1 - alpha)).astype(np.uint8)


def paint(p, normal, name):
    x, y, z = p.T
    c = np.tile(SILVER, (len(p), 1)).astype(np.uint8)
    if 'RearWing' in name or 'RearEndplate' in name:
        c[:] = BLUE
    elif 'FrontWing' not in name and 'FrontEndplate' not in name:
        # Blue upper body and red ribbon along the silver sidepod shoulder.
        edge = .49 - .025 * np.clip(z, 0, 1.7)
        c[y > edge + .045] = BLUE
        c[(y > edge) & (y <= edge + .045)] = RED
        c[(y > edge - .012) & (y <= edge)] = WHITE
        nose = z < -.78
        c[nose] = SILVER
        width = .13 * np.clip((z + 2.10) / 1.32, 0, 1)
        c[nose & (abs(x) < width)] = BLUE
        c[nose & (abs(x) >= width) & (abs(x) < width + .025)] = RED
        if name == 'RollHoopFairing':
            c[:] = BLUE
    if abs(normal[0]) > .65 and 'Wing' not in name and not name.startswith(('SidepodExit', 'Mirror')):
        if 'RearEndplate' in name:
            decals = [(number, 2.30, .84, .23, .18), (goodyear, 2.30, .69, .31, .045)]
        elif 'FrontEndplate' in name:
            decals = [(logo, -2.035, .16, .27, .07)]
        else:
            decals = [(logo, .36, .295, 1.05, .19),
                      (number, .49, .818, .21, .135),
                      (be_cool, .65, .65, .57, .115),
                      (gordon, -.43, .52, .38, .035),
                      (red_mark, -1.15, .28, .25, .07),
                      (bosch, 1.30, .40, .19, .035)]
        for art, cz, cy, w, h in decals:
            overlay(c, art, (z - cz) / w * (-1 if normal[0] > 0 else 1) + .5, .5 - (y - cy) / h)
    if normal[1] > .45:
        if name == 'Nose':
            overlay(c, number, .5 - x / .2, .5 - (z + 1.6) / .30)
            overlay(c, logo, .5 - x / .32, .5 - (z + 1.04) / .24)
        if name == 'FrontWing':
            overlay(c, logo, (abs(x) - .53) / .48 + .5, (z + 2.035) / .23 + .5)
        if name == 'RearWing':
            overlay(c, lettering_wing, x / .96 + .5, (z - 2.30) / .24 + .5)
    return c


lettering_wing = lettering('Coors Light', WHITE, True, 'Segoe Script')
bake(paint, 'robby_gordon_2001.png')
