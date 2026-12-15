"""Sam Schmidt #99: Jaques reference paint, or Davey adaptation with --hamilton."""
import sys
from livery_baker import *
from PIL import ImageDraw
YELLOW=(255,211,19)
RED=(210,29,42)
BLACK=(22,20,23)
WHITE=(246,243,231)
def overlay(c,art,u,v):
    hit=(u>=0)&(u<1)&(v>=0)&(v<1)
    rgba=art[(v[hit]*art.shape[0]).astype(int),(u[hit]*art.shape[1]).astype(int)]
    a=rgba[:,3:4]/255
    c[hit]=(rgba[:,:3]*a+c[hit]*(1-a)).astype(np.uint8)
def plate():
    raw=Image.fromarray(lettering('99',BLACK,True,'Impact'))
    im=Image.new('RGBA',(raw.width+22,raw.height+16),(*WHITE,255))
    ImageDraw.Draw(im).rectangle((0,0,im.width-1,im.height-1),outline=BLACK,width=6)
    im.alpha_composite(raw,(11,8));return np.asarray(im)
number=plate()
side=[(number,.49,.802,.20,.135),
      (lettering('SPRINT PCS',BLACK,True),.86,.631,.53,.094),
      (lettering('Sam Schmidt',BLACK,True),.79,.752,.36,.04),
      (lettering('MOTORSPORTS',BLACK),.79,.711,.30,.028),
      (lettering('Firestone',WHITE,True,'Georgia'),.08,.34,.45,.06),
      (lettering('Racing for a Reason',BLACK),-.17,.51,.37,.027)]
team=lettering('Sam Schmidt',YELLOW,True)
team_sub=lettering('Motorsports',BLACK,True)
engine=lettering('Oldsmobile',BLACK)
firehawk=lettering('FIREHAWK',BLACK,True)
rexx=lettering('REXHALL',BLACK,True)
def paint(p,normal,name,decals):
    x,y,z=p.T
    c=np.tile(YELLOW,(len(p),1)).astype(np.uint8)
    if 'Endplate' in name:
        c[:]=RED
    elif 'Wing' not in name:
        edge=.435+.10*np.exp(-((z+.55)/.50)**2)
        c[y<edge]=RED
        c[abs(y-edge)<.013]=BLACK
        # Yellow nose tip and sides, broad red upper panel with black outline.
        if name=='Nose':
            nose=z<-.70
            c[nose]=YELLOW
            boundary=-1.78+.48*np.clip(abs(x)/.42,0,1)
            c[nose&(z>boundary)]=RED
            c[nose&(abs(z-boundary)<.035)]=BLACK
            c[(z>.24)&(z<.75)&(y>.88)]=RED
        if name=='RollHoopFairing':c[:]=RED
        if abs(normal[0])>.65:
            for art,cz,cy,w,h in decals:
                overlay(c,art,(z-cz)/w*(-1 if normal[0]>0 else 1)+.5,.5-(y-cy)/h)
    if name=='Nose' and normal[1]>.45:
        overlay(c,number,.5 - x / .164, .5 - (z + 1.86) / .22)
        overlay(c,team,.5 - x / .34, .5 - (z + 1.08) / .12)
        overlay(c,team_sub,.5 - x / .30, .5 - (z + 1.23) / .075)
        overlay(c,engine,.5 - x / .2, .5 - (z + 1.63) / .10)
    if name=='RearWing' and normal[1]>.45:
        overlay(c,firehawk,x/.96+.5,(z-2.30)/.17+.5)
    if 'FrontEndplate' in name and abs(normal[0])>.65:
        overlay(c,rexx,(z+2.035)/.24*(-1 if normal[0]>0 else 1)+.5,.5-(y-.15)/.045)
    return c


def build(driver_name, filename):
    driver = (lettering(driver_name, BLACK), -.02, .565, .24, .026)
    decals = side[:-1] + [driver, side[-1]]
    bake(lambda points, normal, panel: paint(points, normal, panel, decals), filename)


if __name__ == '__main__':
    hamilton = '--hamilton' in sys.argv
    driver_name = 'DAVEY HAMILTON' if hamilton else 'JAQUES LAZIER'
    filename = 'davey_hamilton_2001.png' if hamilton else 'jaques_lazier_2001.png'
    build(driver_name, filename)
