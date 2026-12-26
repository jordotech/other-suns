# Throwaway spike: star looks chosen by rule from the catalog, drawn from scratch.
import csv,re,sys,collections
import numpy as np
from PIL import Image,ImageDraw,ImageFont
rd=lambda p:list(csv.DictReader(l for l in open(p) if not l.startswith('#')))
F=lambda x:float(x) if x else None
def by_temp(t,big):
    if t<2400: return 'brown dwarf'
    if big: return 'red giant' if t<3900 else 'orange giant' if t<5300 else None or by_temp(t,False)
    return 'red dwarf' if t<3900 else 'orange star' if t<5300 else 'sun-like' if t<6000 else 'white star' if t<10000 else 'blue star'
def host(r):
    n,t,R=r['hostname'],F(r['st_teff']),F(r['st_rad'])
    if n.startswith('PSR'): return 'pulsar'
    if n.startswith('WD ') or R is not None and R<.03: return 'white dwarf'
    if t is None: return 'unknown'
    return by_temp(t,R is not None and R>=6)
def bright(s,M=9):
    if s.startswith('LBV'): return 'blue supergiant'
    if re.match(r'D[ABCOQZ]?\d*(\.\d)?$',s): return 'white dwarf'
    if s[:1]=='W': return 'wolf-rayet'
    if s[:1]=='C': return 'carbon star'
    if s[:1]=='S': return 'red giant'
    if s[:1] in('L','T','Y'): return 'brown dwarf'
    m=re.search('[OBAFGKM]',s)
    if not m: return 'unknown'
    c=m[0]; l=re.search(r'I[ab]|III|II|IV|V|I',s[m.end():]); l=l[0] if l else 'III' if c in'GKM' and M<3 else 'V' # no size class: go by true brightness
    if l in('Ia','Ib','I'): return 'red supergiant' if c in'KM' else 'blue supergiant' if c in'OBA' else 'yellow supergiant'
    if l in('III','II') and c in'GKM': return 'red giant' if c=='M' else 'orange giant'
    return {'O':'blue star','B':'blue star','A':'white star','F':'white star','G':'sun-like','K':'orange star','M':'red dwarf'}[c]
S=[r for r in rd(sys.argv[1]+'/stars.csv') if r['kind']=='star']; H={}
for r in rd(sys.argv[1]+'/planets.csv'): H.setdefault(r['hostname'],r)
ch=collections.Counter(map(host,H.values())); AM=lambda r:float(r['vmag'])-5*np.log10(float(r['distance'])/10) if r['distance'] else 9
cb=collections.Counter(bright(r['spectral'],AM(r)) for r in S)
for k in sorted(set(ch)|set(cb),key=lambda k:-ch[k]-cb[k]): print(f'{k}|hosts {ch[k]}|bright {cb[k]}')
print('odd L/D:',[(r['name'],r['spectral']) for r in S if r['spectral'][:1] in 'LTYD']); print('M dwarfs, bright:',[(r['name'],r['spectral']) for r in S if bright(r['spectral'],AM(r))=='red dwarf'][:8])
assert bright('LBV')=='blue supergiant' and bright('M5-6Se',0)=='red giant' and bright('M2',10)=='red dwarf' and bright('K0III')=='orange giant' and bright('A0Vn_lB')=='white star' and bright('DA3+F6V')=='white star' and bright('M2Iab')=='red supergiant' and bright('~')=='unknown'
N=640; hexc=lambda h:np.array([h>>16&255,h>>8&255,h&255],float)
def noise(P,seed,f,n=24):
    r=np.random.default_rng(seed); o=0
    for _ in range(n):
        k=r.normal(size=3); k*=f/np.linalg.norm(k); o=o+np.sin(P@k+r.uniform(0,6.28))
    return o/np.sqrt(n/2)
def star(i,r,cols,cell,glow,spots=0,wob=0,kind=''):
    y,x=np.mgrid[0:N,0:N]; x=(x-N/2)/(N/2); y=(N/2-y)/(N/2); a=np.arctan2(y,x)
    edge=r*(1+wob*(np.sin(3*a+i)+.6*np.sin(5*a+2*i))); d=np.hypot(x,y)/edge
    bg=np.ones((N,N,3))*hexc(0x100C22); g=np.clip(1-(np.hypot(x,y)-r*.9)/(1-r*.9),0,1)**2.6*glow
    img=bg+(hexc(cols[-1])-bg)*g[...,None]
    if kind=='pulsar':
        for s in(1,-1):
            u=(x*.5+y*.866)*s; v=np.abs(-x*.866+y*.5); b=(u>0)*np.clip(1-v/(.02+.16*np.abs(u)),0,1)*np.clip(1-u,0,1); img=img+(hexc(0x9FE8FF)-img)*(b*.85)[...,None]
    if kind=='wind':
        for q,o in((.96,.13),(.8,.2),(.66,.3)):
            e=np.hypot(x,y)/(q*(1+.05*np.sin(7*a+q*9)+.03*np.sin(11*a))); img=img+(hexc(cols[0])-img)*((e<1)*o)[...,None]
    m=d<1; z=np.sqrt(np.clip(1-d*d,0,1)); P=np.stack([x/edge,y/edge,z],-1)
    if kind=='bands':
        lat=(P@np.array([.25,.95,.2]))+.03*noise(P,i,6); k=np.floor((lat+1)*5.5).astype(int)%len(cols)
    else:
        v=.7*noise(P,i,cell)+.3*noise(P,i+50,cell*2.1); k=np.clip(((v+1)/2*len(cols)).astype(int),0,len(cols)-1)
    t=np.array([hexc(c) for c in cols])[k]
    rng=np.random.default_rng(i)
    for _ in range(spots):
        q=rng.normal(size=3); q[2]=abs(q[2])+.6; q/=np.linalg.norm(q); w=rng.uniform(.08,.2); c=P@q; t[c>np.cos(w*1.6)]=hexc(cols[0])*.8; t[c>np.cos(w)]=hexc(cols[0])*.45
    t=t*np.where(z>.55,1,np.where(z>.3,.9,.78))[...,None] # darker toward the edge, in flat steps
    img[m]=t[m]; return Image.fromarray(img.clip(0,255).astype('uint8')).resize((N//2,N//2),Image.LANCZOS)
L=[('Red dwarf','cool, small',dict(r=.5,cols=[0xB3261E,0xD63A22,0xEE5A2C],cell=7,glow=.5,spots=6)),
('Orange star','3900-5300 K',dict(r=.56,cols=[0xE8701E,0xF58A2B,0xFFA848],cell=12,glow=.55,spots=3)),
('Sun-like','5300-6000 K',dict(r=.6,cols=[0xFFAA2B,0xFFC93D,0xFFE36B],cell=15,glow=.6,spots=2)),
('White star','6000-10,000 K',dict(r=.63,cols=[0xF3EBD6,0xFFF8E6,0xFFFFFF],cell=19,glow=.65)),
('Blue star','above 10,000 K',dict(r=.66,cols=[0x8DB8FF,0xA9CBFF,0xC6DDFF],cell=9,glow=.85)),
('Orange giant','swollen, G or K',dict(r=.76,cols=[0xE3701F,0xF08A34,0xFBA654,0xFFC078],cell=5,glow=.55)),
('Red giant','swollen, M or S',dict(r=.8,cols=[0xA8281C,0xC93F25,0xE25C33,0xF27C48],cell=4,glow=.5,wob=.008)),
('Red supergiant','class I, K or M',dict(r=.84,cols=[0x8C1D1A,0xB53022,0xDB4F2D,0xF98C4C],cell=2.6,glow=.55,wob=.025)),
('Blue supergiant','class I, O to A',dict(r=.82,cols=[0x6EA2FF,0x8FBAFF,0xB4D2FF,0xD8E8FF],cell=4,glow=.9,wob=.01)),
('Yellow supergiant','class I, F or G',dict(r=.82,cols=[0xF0B040,0xF9C860,0xFFDF8C,0xFFF0B8],cell=3.5,glow=.65,wob=.012)),
('Carbon star','type C',dict(r=.78,cols=[0x4E0F14,0x7D1719,0xA82420,0xC93A28],cell=3.4,glow=.35,wob=.015)),
('Wolf-Rayet','type W',dict(r=.36,cols=[0x7FB0FF,0xB3D4FF,0xE6F2FF],cell=6,glow=.8,kind='wind')),
('White dwarf','under 0.03 Suns',dict(r=.24,cols=[0xE4EEFF,0xF1F6FF,0xFFFFFF],cell=3,glow=.6)),
('Brown dwarf','below 2400 K',dict(r=.46,cols=[0x5B2340,0x7A2F48,0x9A4350,0x6B2A48],cell=4,glow=.25,kind='bands')),
('Pulsar','from its name',dict(r=.1,cols=[0xBFEFFF,0xFFFFFF],cell=3,glow=.6,kind='pulsar'))]
W=336; o=Image.new('RGB',(W*5,410*3),(16,12,34)); d=ImageDraw.Draw(o); f=lambda s:ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',s)
for i,(a,b,k) in enumerate(L):
    x,y=(i%5)*W,(i//5)*410; o.paste(star(i+3,**k),(x+8,y+8)); d.text((x+W/2,y+336),a,font=f(25),fill=(244,240,255),anchor='ma'); d.text((x+W/2,y+366),b,font=f(18),fill=(170,160,205),anchor='ma')
o.save('star-looks.png')
