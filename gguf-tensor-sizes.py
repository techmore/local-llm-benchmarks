"""Read GGUF tensor names and byte sizes from offsets, without needing to know quant types."""
import struct,sys,json
from collections import defaultdict
f=open(sys.argv[1],'rb'); u=lambda fmt:struct.unpack('<'+fmt,f.read(struct.calcsize('<'+fmt)))[0]
def s(): n=u('Q'); return f.read(n).decode()
TS={0:1,1:1,2:2,3:2,4:4,5:4,6:4,7:1,10:8,11:8,12:8}
def val(t):
    if t in TS: f.read(TS[t]); return
    if t==8: s(); return
    if t==9:
        et=u('I'); n=u('Q')
        for _ in range(n): val(et)
        return
    raise ValueError(t)
assert f.read(4)==b'GGUF'; ver=u('I'); nt=u('Q'); nkv=u('Q'); align=32
for _ in range(nkv):
    k=s(); t=u('I')
    if k=='general.alignment': align=u('I'); continue
    val(t)
T=[]
for _ in range(nt):
    n=s(); nd=u('I'); dims=[u('Q') for _ in range(nd)]; ty=u('I'); off=u('Q'); T.append([n,dims,ty,off])
data=(f.tell()+align-1)//align*align
import os; end=os.path.getsize(sys.argv[1])-data
T.sort(key=lambda x:x[3])
for i,t in enumerate(T): t.append((T[i+1][3] if i+1<len(T) else end)-t[3])
cat=defaultdict(int); per=defaultdict(int); types={}
for n,d,ty,off,b in T:
    if '_exps' in n: cat['routed experts']+=b; per[int(n.split('.')[1])]+=b; types[n.split('.',2)[2]]=(ty,d)
    elif n.startswith('token_embd'): cat['token embedding']+=b
    elif n.startswith('output'): cat['output head']+=b
    else: cat['dense: attention, norms, router, other']+=b
tot=sum(cat.values())
for k,v in sorted(cat.items(),key=lambda x:-x[1]): print(f"{k:40} {v/2**30:6.3f} GiB {100*v/tot:5.1f}%")
print('expert tensor types',types)
print('layers with experts',len(per),'routed per layer MiB',sorted({round(v/2**20,1) for v in per.values()}))
e=per[min(per)]/128; print('one expert, one layer: %.3f MiB'%(e/2**20))
json.dump({'expert_bytes':{str(k):v/128 for k,v in per.items()},'cat':cat},open('sizes.json','w'))
