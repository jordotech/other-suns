# Throwaway spike: worlds drawn by rule from size and temperature alone.
import sys,zlib,csv,collections
src=open(sys.argv[1]).read(); exec(src[:src.index("j=bands(")].replace("out=sys.argv[1]","out=sys.argv[2]"))
def kind(R,T):
    if R is None: return 'unknown'
    if R<1.6: return 'rock-?' if T is None else 'rock-ice' if T<170 else 'rock-mild' if T<330 else 'rock-dry' if T<900 else 'rock-scorched' if T<1500 else 'rock-lava'
    if R<6: return 'haze-?' if T is None else 'haze-cold' if T<330 else 'haze-warm' if T<900 else 'haze-hot'
    return 'giant-?' if T is None else 'giant-cold' if T<150 else 'giant-cloud' if T<350 else 'giant-blue' if T<900 else 'giant-dark' if T<1500 else 'giant-glow'
rock={'ice':[0xA9C7E8,0xCBE0F5,0xE9F4FF,0xFFFFFF],'mild':[0x6E7F78,0x8FA08F,0xB3B99B,0xD0CDAE],'dry':[0x9A6B4A,0xBD8759,0xD9A66E,0xEBC48E],'scorched':[0x3C3238,0x55444A,0x6F5757,0x8A6A62],'?':[0x7C7890,0x9490A6,0xACA9BC]}
haze={'cold':[0x7FC4DE,0x98D4E8,0x8BCCE3],'warm':[0x8FA9D8,0xA5BBE2,0x9AB2DD],'hot':[0xC79BC0,0xD9B0CB,0xD0A5C5],'?':[0x9C96B8,0xABA5C4,0xA39DBE]}
giant={'cold':[0xE8C79A,0xC98B5B,0xF6E6C8,0xB56A45],'cloud':[0xF4F6FA,0xD5DEEA,0xFFFFFF,0xBFCDDD],'blue':[0x3F78D8,0x5B93EA,0x356AC4],'dark':[0x3B3350,0x4E4163,0x2E2842,0x5E4A66],'glow':[0xC4412E,0xE8633A,0x9C2F33,0xFF8A4A],'?':[0x8E88AA,0xA49EBD,0x7F799C]}
def draw(name,k):
    seed=zlib.crc32(name.encode())%9973; a,_,b=k.partition('-')
    if k=='unknown': return steps(.25*noise(seed,2),[0x6F62A8,0x7B6EB4])
    if a=='haze': return bands(haze[b],.02,seed,7+seed%4)
    if a=='giant':
        t=bands(giant[b],.012,seed,11+seed%7)
        return spots(t,seed,1+seed%2,giant[b][-1],.08,.16)
    if b=='lava':
        v=.7*noise(seed,6)+.3*noise(seed+1,14); t=steps(v,[0x2B2026,0x3A2A2E,0x4A3234]); t[np.abs(v)<.13]=c(0xFF6A1F); t[np.abs(v)<.05]=c(0xFFD24A); return t
    t=steps(.6*noise(seed,3.5)+.35*noise(seed+1,10),rock[b])
    if b in('dry','scorched','?'): t=spots(t,seed+2,14,rock[b][0],.03,.1)
    if b=='ice':
        v=noise(seed+3,7); t[np.abs(v)<.035]=c(0x7FA6D6)
    return t
def venus(seed):
    v=noise(seed,4)+L/28; return np.array([c(x) for x in [0xE9D48A,0xF5E6AE,0xDCC06E,0xF0DB98]])[(np.floor(v*1.6)%4).astype(int)]
rows=[r for r in csv.DictReader(open(sys.argv[3])) if r['pl_name']]; F=lambda x:float(x) if x else None
n=collections.Counter(kind(F(r['pl_rade']),F(r['pl_eqt'])) for r in rows)
order=['rock-ice','rock-mild','rock-dry','rock-scorched','rock-lava','haze-cold','haze-warm','haze-hot','giant-cold','giant-cloud','giant-blue','giant-dark','giant-glow','unknown']
assert sum(n.values())==len(rows)
for k in order:
    ex=next(r['pl_name'] for r in rows if kind(F(r['pl_rade']),F(r['pl_eqt']))==k); save(k,draw(ex,k)); print(k,n[k],ex,sep='|')
for k in n:
    if k not in order: print(k,n[k],'-',sep='|')
save('acid',venus(5))
