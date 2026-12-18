from PIL import Image,ImageDraw,ImageFilter
import numpy as np, random, math
random.seed(81)
W,H=1440,960
rng=np.random.default_rng(81)
def noise(scale):
 return np.asarray(Image.fromarray(rng.integers(0,255,(max(2,H//scale),max(2,W//scale)),dtype=np.uint8)).resize((W,H),Image.Resampling.BICUBIC),dtype=float)/255
n=noise(110)*.54+noise(34)*.26+noise(9)*.13+noise(2)*.07
Y,X=np.mgrid[:H,:W]; 
# Irregular coastline with eastern ocean, peninsula and inlets
land=Image.new('L',(W,H)); d=ImageDraw.Draw(land)
d.polygon([(120,250),(190,100),(330,65),(460,100),(570,48),(720,96),(850,72),(970,160),(1080,139),(1140,238),(1090,314),(1160,390),(1060,440),(1030,530),(1120,610),(1010,720),(910,755),(865,867),(720,880),(615,825),(500,884),(370,836),(260,780),(210,660),(95,580),(145,460),(78,390)],fill=255)
d.ellipse((1010,770,1110,850),fill=255)
a=np.asarray(land.filter(ImageFilter.GaussianBlur(23)),dtype=float)/255
mask=(a+(n-.5)*.72)>.48
dist=np.asarray(Image.fromarray((mask*255).astype('uint8')).filter(ImageFilter.GaussianBlur(12)),float)/255
sea=np.stack([17+32*n+22*dist,53+57*n+42*dist,79+65*n+38*dist],axis=-1)
zones=[(300,200,(169,183,178)),(575,170,(91,85,124)),(850,190,(146,104,158)),(970,370,(198,158,85)),(1030,590,(171,185,169)),(320,425,(69,112,68)),(290,680,(142,72,52)),(570,730,(146,97,116)),(780,690,(147,63,65)),(675,440,(178,156,112))]
weights=np.stack([np.exp(-((X-x)**2+(Y-y)**2)/(2*170**2)) for x,y,c in zones],axis=-1)
col=weights@np.array([c for x,y,c in zones]); col/=weights.sum(axis=-1)[...,None]
relief=noise(42)*.55+noise(15)*.3+noise(4)*.15
grad=np.roll(relief,3,axis=0)-np.roll(relief,-3,axis=0)+np.roll(relief,3,axis=1)-np.roll(relief,-3,axis=1)
landcol=col*(.66+n[...,None]*.58)+grad[...,None]*85
img=np.where(mask[...,None],landcol,sea); coast=(dist>.02)&(dist<.45)&~mask; img[coast]+=np.array([8,20,17])
im=Image.fromarray(np.uint8(np.clip(img,0,255))).convert('RGB'); dr=ImageDraw.Draw(im,'RGBA')
# Animated-looking waves engraved into water, terrain silhouettes in land.
for i in range(1800):
 x=random.randrange(12,W-12); y=random.randrange(14,H-14)
 if not mask[y,x]:
  length=random.randrange(5,27); dr.arc((x,y,x+length,y+5),190,345,fill=(171,220,219,random.randrange(12,55)),width=1)
for i in range(550):
 x=random.randrange(40,1100); y=random.randrange(40,H-40)
 if not mask[y,x]:continue
 z=min(range(len(zones)),key=lambda k:(x-zones[k][0])**2+(y-zones[k][1])**2)
 if z in (0,1,2,3,4,6,8) and random.random()<.65:
  s=random.randint(9,27); h=random.randint(14,43)
  if not mask[max(0,y-h),x]:continue
  c=zones[z][2]; dr.polygon([(x-s,y),(x,y-h),(x+s,y+1),(x+3,y+7)], fill=tuple(int(v*.52) for v in c)+(180,))
  dr.polygon([(x-s,y),(x,y-h),(x-2,y+5)],fill=tuple(min(255,int(v*1.22)) for v in c)+(200,))
  if z in (0,2):dr.polygon([(x-5,y-h+12),(x,y-h),(x+5,y-h+12),(x,y-h+9)],fill=(240,236,229,200))
 elif z in (5,7,9):
  s=random.randint(5,13); c=zones[z][2]; dr.line((x,y,x,y+s),fill=(59,45,35,180),width=2); dr.ellipse((x-s,y-s,x+s,y+s//2),fill=tuple(int(v*.7) for v in c)+(190,));dr.ellipse((x-s,y-s,x,y),fill=tuple(min(255,int(v*1.12)) for v in c)+(160,))
# radial paths to Amaravati and central city silhouette
for x,y,c in zones[:-1]:
 dr.line([(675,440),((x+675)//2+20,(y+440)//2-15),(x,y)],fill=(247,217,151,55),width=4)
for r in (67,48,27):dr.ellipse((675-r,440-r*.62,675+r,440+r*.62),outline=(245,209,133,160),width=3)
for x,y,h in [(643,440,39),(675,425,60),(707,440,39),(659,459,26),(692,459,26)]:
 dr.rectangle((x-10,y-h,x+10,y),fill=(176,133,72,245));dr.polygon([(x-14,y-h),(x,y-h-17),(x+14,y-h)],fill=(243,211,141,255));dr.line((x-7,y-h+4,x-7,y),fill=(255,231,176,220),width=3)
# decorative border
dr.rectangle((9,9,W-10,H-10),outline=(207,173,110,120),width=2);dr.rectangle((16,16,W-17,H-17),outline=(207,173,110,65),width=1)
im.save('assets/riquezas/mapa-global.webp',quality=83,method=6)
