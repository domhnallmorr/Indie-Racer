"""Michael Andretti #39 Motorola, reconstructed from the supplied side photo.

Sponsor lettering and hidden/unseen surfaces are approximated on the existing
chassis. The reference photo is not used as texture artwork.
"""
from livery_baker import *
from PIL import ImageDraw

BLUE = (31, 48, 139)
WHITE = (237, 239, 230)
RED = (198, 33, 39)
INK = (20, 23, 30)


def number_panel():
    raw = Image.fromarray(lettering('39', INK, True, 'Impact'))
    im = Image.new('RGBA', (raw.width + 20, raw.height + 14), (*WHITE, 255))
    im.alpha_composite(raw, (10, 7))
    return np.asarray(im)


def arch_symbol():
    im = Image.new('RGBA', (240, 210))
    d = ImageDraw.Draw(im)
    d.ellipse((10, 10, 228, 200), fill=BLUE)
    d.ellipse((53, 48, 224, 184), fill=WHITE)
    d.polygon([(134, 65), (211, 29), (211, 166), (136, 149), (111, 111)], fill=BLUE)
    return np.asarray(im)


def klein_badge():
    im = Image.new('RGBA', (650, 240), (*WHITE, 255))
    im.alpha_composite(Image.fromarray(lettering('KLEIN TOOLS', BLUE, True, 'Georgia')).resize((610, 90), Image.Resampling.LANCZOS), (20, 35))
    d = ImageDraw.Draw(im)
    d.line([(35, 185), (610, 185)], fill=RED, width=14)
    for xx in (35, 610):
        d.ellipse((xx - 17, 168, xx + 17, 202), fill=RED)
    return np.asarray(im)


number = number_panel()
motorola = lettering('MOTOROLA', WHITE, True)
arch_white = lettering('archipelago', WHITE, True, 'Georgia')
arch_blue = lettering('archipelago', BLUE, False, 'Georgia')
symbol = arch_symbol()
klein = klein_badge()
klein_white = lettering('KLEIN TOOLS', WHITE, True)
driver = lettering('MICHAEL ANDRETTI', BLUE, True)
firehawk = lettering('FIREHAWK', WHITE, True)
oldsmobile = lettering('Oldsmobile', BLUE)


def overlay(c, art, u, v):
    hit = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
    rgba = art[(v[hit] * art.shape[0]).astype(int), (u[hit] * art.shape[1]).astype(int)]
    a = rgba[:, 3:4] / 255
    c[hit] = (rgba[:, :3] * a + c[hit] * (1 - a)).astype(np.uint8)


def paint(p, normal, name):
    x, y, z = p.T
    c = np.tile(WHITE, (len(p), 1)).astype(np.uint8)
    if name == 'FrontWing' or 'FrontEndplate' in name:
        c[:] = BLUE
    elif 'RearWing' not in name and 'RearEndplate' not in name:
        # Blue lower body, white decks, narrow red/white stepped belt line.
        edge = .46 - .025 * np.clip(z, 0, 1.6)
        edge += np.where((z > -.18) & (z < .30), .025, 0)
        c[y < edge] = BLUE
        if abs(normal[0]) > .45:
            c[(y >= edge) & (y < edge + .010)] = WHITE
            c[(y >= edge + .010) & (y < edge + .022)] = RED
        # Blue engine-cover band supporting the large Archipelago wordmark.
        c[(z > .15) & (y > .48) & (y < .74 - .045 * np.clip(z - .4, 0, 1))] = BLUE
        nose = z < -.78
        edge_nose = .13 + .15 * np.clip((z + 2.27) / 1.49, 0, 1)
        c[nose] = WHITE
        c[nose & (y < edge_nose)] = BLUE
        if abs(normal[0]) > .45:
            c[nose & (y >= edge_nose) & (y < edge_nose + .012)] = RED
        c[z < -2.08] = RED
        if name == 'RollHoopFairing':
            c[:] = WHITE
    if abs(normal[0]) > .30 and 'Wing' not in name and not name.startswith(('Mirror', 'SidepodExit')):
        if 'RearEndplate' in name:
            decals = [(klein, 2.30, .80, .33, .15)]
        elif 'FrontEndplate' in name:
            decals = [(klein_white, -2.035, .16, .28, .05)]
        else:
            decals = [(motorola, .36, .295, 1.05, .19),
                      (arch_white, .77, .64, .76, .095),
                      (arch_blue, -.30, .54, .46, .06),
                      (symbol, .74, .762, .14, .11),
                      (number, .49, .818, .21, .135),
                      (driver, -.40, .465, .37, .024),
                      (firehawk, 1.18, .49, .28, .028),
                      (oldsmobile, .92, .724, .19, .023)]
        for art, cz, cy, w, h in decals:
            overlay(c, art, (z - cz) / w * (-1 if normal[0] > 0 else 1) + .5, .5 - (y - cy) / h)
    if normal[1] > .45:
        if name == 'Nose':
            overlay(c, number, .5 - x / .22, .5 - (z + 1.69) / .25)
            overlay(c, arch_blue, .5 - x / .30, .5 - (z + 1.12) / .11)
        if name == 'RearWing':
            overlay(c, klein, x / .88 + .5, (z - 2.30) / .23 + .5)
        if name == 'FrontWing':
            overlay(c, klein_white, .5 - (abs(x) - .53) / .46, .5 - (z + 2.035) / .12)
    return c


if __name__ == '__main__':
    bake(paint, 'michael_andretti_2001.png')
