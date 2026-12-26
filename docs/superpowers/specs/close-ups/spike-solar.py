# Throwaway spike: draws cartoon equirectangular planet maps from scratch (no downloaded art).
import numpy as np, sys
from PIL import Image, ImageDraw, ImageFilter
W,H=2048,1024; out=sys.argv[1]
lon=np.linspace(-np.pi,np.pi,W,endpoint=False)[None,:].repeat(H,0); lat=np.linspace(np.pi/2,-np.pi/2,H)[:,None].repeat(W,1)
P=np.stack([np.cos(lat)*np.cos(lon),np.cos(lat)*np.sin(lon),np.sin(lat)],-1)
def noise(seed,f,n=24):  # sum of plane waves on the sphere: seamless at the date line and poles
    r=np.random.default_rng(seed); o=0
    for _ in range(n):
        k=r.normal(size=3); k*=f/np.linalg.norm(k); o=o+np.sin(P@k+r.uniform(0,6.28))
    return o/np.sqrt(n/2)
c=lambda h:np.array([h>>16&255,h>>8&255,h&255],float)
def steps(v,cols): # posterise -1..1 into flat colours
    i=np.clip(((v+1)/2*len(cols)).astype(int),0,len(cols)-1); return np.array([c(x) for x in cols])[i]
def save(n,a): Image.fromarray(a.clip(0,255).astype('uint8')).save(f'{out}/{n}.png')
def spots(a,seed,n,col,lo,hi):
    r=np.random.default_rng(seed)
    for _ in range(n):
        q=r.normal(size=3); q/=np.linalg.norm(q); a[P@q>np.cos(r.uniform(lo,hi))]=c(col)
    return a
L=np.degrees(lat)
def bands(cols,wob,seed,n):
    y=L/90+wob*noise(seed,7)
    i=np.clip(((y+1)/2*n).astype(int),0,n-1); return np.array([c(x) for x in cols])[i%len(cols)]
j=bands([0xE8C79A,0xC98B5B,0xF6E6C8,0xB56A45,0xF3D9AE],.012,1,15)
dl=(np.degrees(lon)-40)/15; dy=(L+22)/8; e=dl**2+dy**2; j[e<1.5]=c(0xF6E6C8); j[e<1]=c(0xD2553B); j[e<.35]=c(0xE8775A)
save('jupiter',j)
save('saturn',bands([0xF2DDA6,0xE3C27E,0xF8EBC4,0xD9B26C],.006,2,13))
save('neptune',spots(bands([0x3E6BEB,0x4F86F7,0x3458CF],.03,3,8),5,2,0x24409E,.12,.2))
m=steps(.6*noise(4,4)+.35*noise(6,11),[0x9C3F24,0xC65A33,0xE07B49,0xEFA06B]); m[np.abs(L)+4*noise(7,9)>76]=c(0xFFF4EA); save('mars',m)
g=steps(.7*noise(8,3),[0x9A9AA8,0xB9B9C4,0xD5D5DC]); save('moon',spots(spots(g,9,26,0x8A8A99,.05,.16),10,30,0xE6E6EC,.02,.07))
save('sun',steps(.7*noise(11,14)+.3*noise(12,28),[0xFF8A1F,0xFFAA2B,0xFFC93D,0xFFE36B]))
# Earth: coastlines sketched by hand as rough lon/lat polygons
land=[[(-168,66),(-140,70),(-95,72),(-80,68),(-94,60),(-82,52),(-78,60),(-64,58),(-55,51),(-66,44),(-75,37),(-81,30),(-81,25),(-85,30),(-97,27),(-97,20),(-90,21),(-87,16),(-83,9),(-78,8),(-86,12),(-105,20),(-115,31),(-124,40),(-125,49),(-140,60),(-160,56)],
[(-78,8),(-70,12),(-60,9),(-50,1),(-35,-6),(-39,-16),(-48,-27),(-58,-38),(-66,-46),(-69,-55),(-75,-50),(-71,-30),(-71,-18),(-81,-5)],
[(-55,60),(-42,60),(-22,70),(-18,80),(-40,84),(-65,80),(-55,70)],
[(-17,15),(-16,24),(-6,35),(10,37),(20,31),(33,31),(43,12),(51,12),(40,-4),(40,-16),(32,-28),(20,-35),(12,-18),(9,3),(-7,5)],
[(-9,37),(-9,43),(0,45),(-4,48),(8,54),(10,58),(6,62),(20,70),(40,67),(70,72),(105,77),(140,72),(178,68),(178,63),(162,58),(156,51),(155,60),(138,54),(140,47),(128,40),(129,35),(122,39),(121,30),(108,20),(109,11),(103,3),(98,9),(94,17),(80,14),(77,8),(72,20),(58,25),(56,17),(44,13),(35,29),(36,36),(27,37),(23,37),(14,44),(16,38),(9,44),(0,39)],
[(114,-22),(114,-34),(131,-31),(140,-38),(150,-37),(153,-27),(142,-11),(136,-12),(130,-13)],[(44,-16),(50,-15),(47,-25),(44,-23)],[(-6,50),(1,51),(-3,58),(-6,57)],[(131,33),(140,36),(142,43),(138,37)],
[(109,1),(117,6),(118,-3),(111,-3)],[(131,-1),(150,-10),(140,-8)],[(96,5),(106,-6),(102,-4)],[(173,-35),(178,-38),(168,-46)]]
im=Image.new('L',(W,H),0); d=ImageDraw.Draw(im); xy=lambda p:[((a+180)/360*W,(90-b)/180*H) for a,b in p]
for p in land: d.polygon(xy(p),fill=255)
k=np.array(im.filter(ImageFilter.GaussianBlur(9)),float)/255+.05*noise(13,30)
t=steps(.6*noise(14,2.5),[0x2F69D9,0x3D7DF0]); t[k>.12]=c(0x58B4F5); t[k>.42]=c(0x58B957)
t[(k>.42)&(.5*noise(15,9)>.35)]=c(0x3E9A4B)
D=np.degrees(lon); n=noise(18,8); dry=(((D-18)/38)**2+((L-23)/9)**2+.3*n<1)|(((D-132)/13)**2+((L+25)/6)**2+.3*n<1); t[(k>.5)&dry]=c(0xEBCB7A)
t[(L+3*noise(16,9)>76)|(L+3*noise(17,9)<-70)|((k>.42)&(L>60)&(np.degrees(lon)>-60)&(np.degrees(lon)<-15))]=c(0xF7FBFF)
save('earth',t)
