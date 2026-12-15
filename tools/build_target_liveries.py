"""Target #33/#50/#44: shared artwork from the user's side and overhead #33 photos.

Bruno's version follows the requested shared scheme with distinct number/name.
Small sponsor marks and unseen surfaces are approximated on the existing mesh.
"""
from livery_baker import *
from PIL import ImageDraw

SCARLET = (204, 18, 30)
IVORY = (244, 244, 235)
GOLD = (255, 220, 12)
INK = (20, 21, 24)


def target_logo():
    im = Image.new('RGBA', (1150, 250))
    d = ImageDraw.Draw(im)
    d.ellipse((10, 10, 240, 240), fill=IVORY)
    d.ellipse((53, 53, 197, 197), fill=SCARLET)
    d.ellipse((94, 94, 156, 156), fill=IVORY)
    raw = Image.fromarray(lettering('TARGET', IVORY, True))
    im.alpha_composite(raw.resize((880, 220), Image.Resampling.LANCZOS), (260, 15))
    return np.asarray(im)


def lightning():
    im = Image.new('RGBA', (480, 1200))
    d = ImageDraw.Draw(im)
    pts = [(210, 0), (105, 410), (268, 350), (105, 820), (360, 1190),
           (238, 840), (392, 870), (340, 610), (248, 696), (405, 235), (238, 300)]
    d.polygon(pts, fill=GOLD)
    d.line(pts + [pts[0]], fill=INK, width=10, joint='curve')
    return np.asarray(im)


def depot():
    im = Image.new('RGBA', (260, 260), (232, 100, 20, 255))
    d = ImageDraw.Draw(im)
    d.rectangle((8, 8, 251, 251), outline=IVORY, width=8)
    for text, yy in [('THE', 25), ('HOME', 90), ('DEPOT', 157)]:
        raw = Image.fromarray(lettering(text, IVORY, True))
        im.alpha_composite(raw.resize((220, 58), Image.Resampling.LANCZOS), (20, yy))
    return np.asarray(im)


target = target_logo()
bolt = lightning()
home_depot = depot()
fuji = lettering('FUJIFILM', IVORY, True)
coke = lettering('Coca-Cola', IVORY, True, 'Segoe Script')
energizer = lettering('Energizer', IVORY, True)
cheerios = lettering('Cheerios', IVORY, True, 'Georgia')
brita = lettering('BRITA', IVORY, True, 'Georgia')
firehawk = lettering('FIREHAWK', IVORY, True)
oldsmobile = lettering('Oldsmobile', IVORY)
sandisk = lettering('SanDisk', IVORY)
bosch = lettering('BOSCH', IVORY, True)


def overlay(c, art, u, v):
    hit = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
    rgba = art[(v[hit] * art.shape[0]).astype(int), (u[hit] * art.shape[1]).astype(int)]
    a = rgba[:, 3:4] / 255
    c[hit] = (rgba[:, :3] * a + c[hit] * (1 - a)).astype(np.uint8)


def build(number_text, driver_name, filename):
    raw = Image.fromarray(lettering(number_text, INK, True, 'Impact'))
    panel = Image.new('RGBA', (raw.width + 22, raw.height + 14), (*IVORY, 255))
    panel.alpha_composite(raw, (11, 7))
    number = np.asarray(panel)
    driver = lettering(driver_name, IVORY, True)

    def paint(p, normal, name):
        x, y, z = p.T
        c = np.tile(SCARLET, (len(p), 1)).astype(np.uint8)
        if 'Wing' not in name and 'Endplate' not in name:
            c[(y < .135) & (z > -.7)] = INK
            # Thin gold trim following the shoulder, not across horizontal decks.
            edge = .49 - .025 * np.clip(z, 0, 1.6)
            if abs(normal[0]) > .45:
                c[(y > edge) & (y < edge + .008)] = GOLD
            if name == 'RollHoopFairing':
                c[(y < .85) & (z < .43)] = GOLD
        if normal[1] > .45 and name == 'Nose':
            # Mirrored yellow lightning on the broad sidepod decks.
            overlay(c, bolt, (abs(x) - .30) / .42, (z + .65) / 1.95)
            # Tapered yellow rails along both sides of the red nose.
            width = .035 + .16 * np.clip((z + 2.27) / 1.49, 0, 1)
            rail = (z < -.78) & (abs(x) > width) & (abs(x) < width + .025)
            c[rail] = GOLD
            overlay(c, number, .5 - x / .23, .5 - (z + 1.61) / .25)
            overlay(c, home_depot, .5 - x / .19, .5 - (z + 1.91) / .19)
            overlay(c, target, .5 - x / .27, .5 - (z + 1.19) / .18)
        if abs(normal[0]) > .30 and 'Wing' not in name and not name.startswith(('Mirror', 'SidepodExit')):
            if 'RearEndplate' in name:
                decals = [(brita, 2.30, .85, .32, .09), (home_depot, 2.30, .72, .11, .10)]
            elif 'FrontEndplate' in name:
                # The swept speedway endplates are plain scarlet.
                decals = []
            else:
                decals = [(target, .36, .295, 1.05, .19),
                          (number, .49, .818, .21, .135),
                          (oldsmobile, .78, .756, .33, .036),
                          (fuji, .8, .695, .48, .052),
                          (coke, .76, .63, .4, .054),
                          (sandisk, 1.105, .61, .22, .03),
                          (cheerios, .79, .555, .40, .045),
                          (energizer, -.34, .513, .26, .035),
                          (driver, -.34, .469, .27, .021),
                          (firehawk, .53, .16, .43, .035),
                          (bosch, .20, .72, .16, .028)]
            for art, cz, cy, w, h in decals:
                overlay(c, art, (z - cz) / w * (-1 if normal[0] > 0 else 1) + .5, .5 - (y - cy) / h)
        if normal[1] > .45:
            if name == 'FrontWing':
                # Centre a readable wordmark on each half, facing the front.
                overlay(c, fuji, .5 - (x - np.sign(x) * .53) / .46, .5 - (z + 2.035) / .12)
            if name == 'RearWing':
                overlay(c, target, x / .98 + .5, (z - 2.30) / .23 + .5)
        if name == 'Nose' and number_text == '33':
            # Stewart's yellow intake lip ends ahead of the white number panel.
            c[(np.abs(x) < .11) & (y > .765) & (z > .26) & (z < .326)] = GOLD
        return c

    bake(paint, filename)


if __name__ == '__main__':
    build('50', 'BRUNO JUNQUEIRA', 'bruno_junqueira_2001.png')
    build('33', 'TONY STEWART', 'tony_stewart_2001.png')
    build('44', 'JIMMY VASSER', 'jimmy_vasser_2001.png')
