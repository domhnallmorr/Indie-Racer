"""Cory Witherill #16 from supplied photos; unreadable small badges omitted."""
from livery_baker import *
from PIL import ImageFilter

NAVY = (14, 32, 75)
YELLOW = (222, 255, 0)
WHITE = (245, 242, 235)
RED = (218, 32, 45)

def outlined_number():
    raw = Image.fromarray(lettering('16', NAVY, True, 'Impact'))
    im = Image.new('RGBA', (raw.width + 18, raw.height + 18))
    im.alpha_composite(raw, (9, 9))
    out = Image.new('RGBA', im.size, (*WHITE, 255))
    out.putalpha(im.getchannel('A').filter(ImageFilter.MaxFilter(17)))
    out.alpha_composite(im)
    return np.asarray(out)

number = outlined_number()
driver = lettering('CORY WITHERILL', YELLOW, True)
firestone = lettering('Firestone', WHITE, True, 'Georgia')
firehawk = lettering('FIREHAWK', WHITE, True)

def overlay(c, art, u, v):
    hit = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
    rgba = art[(v[hit]*art.shape[0]).astype(int), (u[hit]*art.shape[1]).astype(int)]
    a = rgba[:, 3:4]/255
    c[hit] = (rgba[:, :3]*a+c[hit]*(1-a)).astype(np.uint8)

def paint(p, normal, name):
    x, y, z = p.T
    c = np.tile(NAVY, (len(p), 1)).astype(np.uint8)
    body = 'Wing' not in name and 'Endplate' not in name
    if body:
        # Yellow engine cover and decks, with a navy cockpit/airbox cap.
        c[(y > .46) & (z > .64)] = YELLOW
        if normal[1] > .45:
            c[(z > -.85) & (y < .65)] = YELLOW
            # White-edged fluorescent panel along the upper nose.
            width = .055 + .13*np.clip((z+2.25)/1.6, 0, 1)
            nose = (z < -.65) & (z > -2.20)
            c[nose & (abs(x) < width+.016)] = WHITE
            c[nose & (abs(x) < width)] = YELLOW
        if name == 'Nose':
            c[z < -2.20] = RED
        if name == 'RollHoopFairing':
            c[:] = NAVY
        if name.startswith('Mirror'):
            c[:] = RED
        # Broad rounded fluorescent sidepod patch with an off-white border.
        if abs(normal[0]) > .30 and not name.startswith(('Mirror', 'SidepodExit')):
            oval = ((z-.36)/.49)**2 + ((y-.28)/.135)**2
            side = (abs(x) > .38) & (y < .55)
            c[side & (oval < 1.20)] = WHITE
            c[side & (oval < 1)] = YELLOW
    if name == 'RearWing':
        c[:] = YELLOW
    if 'RearEndplate' in name:
        c[y < .57] = RED
    if abs(normal[0]) > .30 and not name.startswith(('Mirror', 'SidepodExit')):
        decals = []
        if 'RearEndplate' in name:
            decals = [(firestone, 2.30, .88, .27, .05)]
        elif body:
            decals = [(number, .49, .818, .21, .135),
                      (driver, -.19, .54, .34, .025),
                      (firehawk, 1.30, .25, .22, .035)]
        for art, cz, cy, w, h in decals:
            overlay(c, art, (z-cz)/w*(-1 if normal[0] > 0 else 1)+.5, .5-(y-cy)/h)
    if name == 'Nose' and normal[1] > .45:
        overlay(c, number, .5-x/.205, .5-(z+1.58)/.28)
    return c

if __name__ == '__main__':
    bake(paint, 'cory_witherill_2001.png')
