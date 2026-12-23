#!/usr/bin/env python3
"""Writes Orrery/andromeda.bin: dots placed where telescopes saw the Andromeda Galaxy's light. See docs/andromeda.md."""
import array, math, pathlib, random, struct, sys, tempfile, urllib.parse, urllib.request
random.seed(31)
N=900; KPD=765*math.pi/180; PA=math.radians(38); CI=math.cos(math.radians(77)); SI=math.sin(math.radians(77)); sp,cp=math.sin(PA),math.cos(PA)
def load(survey):
    cache=pathlib.Path(tempfile.gettempdir())/('andromeda-'+survey.replace(' ','-')+'.fits')
    for _ in range(3): # SkyView sometimes answers with an empty image
        if cache.exists() and cache.stat().st_size>N*N*4: break
        query=urllib.parse.urlencode({'Survey':survey,'Position':'10.68471,41.26875','Coordinates':'J2000','Size':'3.6','Pixels':N,'Return':'FITS'})
        with urllib.request.urlopen('https://skyview.gsfc.nasa.gov/current/cgi/runquery.pl?'+query,timeout=600) as r: cache.write_bytes(r.read())
    if cache.stat().st_size<=N*N*4: sys.exit('no image from SkyView for '+survey)
    b=cache.read_bytes(); off=0
    while True:
        blk=b[off:off+2880]; off+=2880
        if any(blk[i:i+8]==b'END     ' for i in range(0,2880,80)): break
    a=array.array('f'); a.frombytes(b[off:off+N*N*4]); a.byteswap(); return a
def median7(a): # removes foreground Milky Way stars
    out=array.array('f',a)
    for y in range(3,N-3):
        for x in range(3,N-3):
            w=[]
            for d in range(-3,4): s=(y+d)*N+x; w+=a[s-3:s+4]
            w.sort(); out[y*N+x]=w[24]
    return out
def kpc(ra,dec): return ((ra-10.68471)*math.cos(math.radians(41.26875))*KPD,(dec-41.26875)*KPD)
# The dots written for these two are the satellites' own clouds in the app (Andromeda.satellites, #60).
sats=[(*kpc(10.6743,40.8652),1.5),(*kpc(10.0920,41.6853),3.6)] # M32, NGC 205
def sky(col,row): return (-(col+1-450.5)*.004*KPD,(row+1-450.5)*.004*KPD)
step=lambda a,b,r: (lambda t:t*t*(3-2*t))(max(0,min(1,(r-a)/(b-a))))
def sample(name,n,floor,gamma,thick):
    a=median7(load(name))
    geo=[]; ref=[[] for _ in range(50)]
    for row in range(N):
        for col in range(N):
            x,y=sky(col,row); u,v=x*sp+y*cp, x*cp-y*sp; R=math.hypot(u,v/CI); geo.append((x,y,R))
            if R<25 and abs(v/CI)<.35*abs(u) and not any((x-sx)**2+(y-sy)**2<r*r for sx,sy,r in sats):
                ref[int(R*2)].append(a[row*N+col])
    # what the disc holds at each radius, read along the long axis, where the tilt does not squeeze it
    cap=[sorted(l)[int(len(l)*.9)] if l else 1e9 for l in ref]
    W=[0.0]*(N*N)
    for i,(x,y,R) in enumerate(geo):
        if R>=24: continue
        j=i
        if any((x-sx)**2+(y-sy)**2<r*r for sx,sy,r in sats): j=N*N-1-i # borrow the opposite side of the galaxy
        I=a[j]
        if R<9: I=min(I,cap[max(4,int(R*2))]) # keeps the round central bulge from being stretched across the disc
        if I>floor: W[i]=(I-floor)**gamma*(1-step(20,24,R))
    pts=[]
    for i in random.choices(range(N*N),weights=W,k=n):
        row,col=divmod(i,N); x,y=sky(col+random.random()-.5,row+random.random()-.5)
        pts.append((x*sp+y*cp,(x*cp-y*sp)/CI,random.gauss(0,thick)))
    return pts
old=sample('WISE 3.4',29000,3.6,.6,.35)
young=sample('GALEX Near UV',26000,.0085,.8,.08)
def onsky(x,y,s,n):
    u,v=x*sp+y*cp,x*cp-y*sp
    return [(u+random.gauss(0,s),v*CI+random.gauss(0,s),v*SI+random.gauss(0,s)) for _ in range(n)]
old+=onsky(sats[0][0],sats[0][1],.18,300)+onsky(sats[1][0],sats[1][1],.55,500)
bulge=[(random.gauss(0,.8),random.gauss(0,.8),random.gauss(0,.5)) for _ in range(4500)]
records=[(*p,kind) for kind,points in enumerate((old,young,bulge)) for p in points]
random.shuffle(records) # any prefix is a fair sample: the app draws fewer dots from far away
q=lambda x:max(-32767,min(32767,round(x*1000)))
out=pathlib.Path(__file__).resolve().parent.parent/'Orrery'/'andromeda.bin'
out.write_bytes(b''.join(struct.pack('<hhhB',q(u),q(v),q(z),k) for u,v,z,k in records))
print(len(records),'dots,',out.stat().st_size,'bytes')
