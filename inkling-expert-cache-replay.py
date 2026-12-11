"""Replay logged Inkling expert choices against an LRU expert cache of a given size.
Visits 0-47 map to physical layers: 0-5, then 6-17 three times, then 18-23."""
import json,sys
from collections import OrderedDict,defaultdict
sizes=json.load(open('sizes.json'))['expert_bytes']
def phys(v): return v if v<6 else (6+(v-6)%12 if v<42 else v-24)
steps=defaultdict(list)   # (prompt,phase,step) -> list of (layer, set(experts))
order=[]
for l in open(sys.argv[1]):
    try:r=json.loads(l)
    except ValueError:continue
    key=(r['p'],r['ph'],r['step'])
    if key not in steps:order.append(key)
    steps[key].append((phys(r['layer']),set(r['ids'])))
prompts=list(dict.fromkeys(k[0] for k in order))
GiB=2**30
def run(cap):
    out={}
    for p in prompts:
        cache=OrderedDict();used=0;dec_hit=dec_miss=0;dec_bytes=0;ntok=0;pre_bytes=0
        for key in [k for k in order if k[0]==p]:
            for layer,ex in steps[key]:
                for e in ex:
                    k=(layer,e);b=sizes[str(layer)]
                    if k in cache: cache.move_to_end(k); hit=True
                    else:
                        hit=False
                        if key[1]==1: dec_bytes+=b
                        else: pre_bytes+=b
                        cache[k]=b;used+=b
                        while used>cap: _,ob=cache.popitem(last=False);used-=ob
                    if key[1]==1: dec_hit+=hit;dec_miss+=not hit
            if key[1]==1: ntok+=1
        out[p]=dict(tokens=ntok,hit=dec_hit/(dec_hit+dec_miss),mib_per_tok=dec_bytes/ntok/2**20,prefill_gib=pre_bytes/GiB)
    return out
# reference points
for p in prompts:
    dec=[k for k in order if k[0]==p and k[1]==1]
    naive=sum(sizes[str(l)]*len(ex) for k in dec for l,ex in steps[k])/len(dec)/2**20
    within=sum(sum(sizes[str(l)]*len(set().union(*[ex for l2,ex in steps[k] if l2==l])) for l in {l for l,_ in steps[k]}) for k in dec)/len(dec)/2**20
    print(f"{p:8} decode tokens {len(dec):4}  expert MiB/token: every visit {naive:6.1f}, distinct within token {within:6.1f}")
print()
for cap in [0.25,0.5,1,1.5,2,2.5,3]:
    r=run(cap*GiB)
    hits=[v['hit'] for v in r.values()];mib=[v['mib_per_tok'] for v in r.values()]
    print(f"cache {cap:4} GiB: decode hit rate {100*sum(hits)/len(hits):5.1f}% (range {100*min(hits):.0f}-{100*max(hits):.0f}), storage reads {sum(mib)/len(mib):6.1f} MiB/token")
