"""Compute demand-only cache traffic bounds from a Qwen 4 TensorFold routing trace."""
import argparse
import json
from pathlib import Path


def read_demands(path):
    demands = []
    for line in path.read_text().splitlines():
        kind, layer, rows, *items = line.split()
        if kind == "F":
            continue
        if kind != "D" or len(items) != 8 * int(rows):
            raise ValueError("Expected one Qwen4 top-eight demand per layer and token batch")
        ids = [int(item.rstrip("!")) for item in items]
        if not 0 <= int(layer) < 40 or not all(0 <= expert < 256 for expert in ids):
            raise ValueError("Unexpected Qwen4 routing ID")
        demands.append(tuple(dict.fromkeys((int(layer), expert) for expert in ids)))
    if not demands:
        raise ValueError("Empty routing trace")
    return demands


def replay(demands, slots):
    """Pin every distinct member of the current batch until the entire batch is present."""
    if slots < max(map(len, demands)):
        raise ValueError("Cache cannot hold the largest layer batch")
    next_at = {}
    next_uses = [None] * len(demands)
    for i in reversed(range(len(demands))):
        next_uses[i] = {key: next_at.get(key, len(demands)) for key in demands[i]}
        next_at.update(dict.fromkeys(demands[i], i))
    result = {}
    for policy in ("lru", "optimal"):
        cache = {}
        misses = 0
        for i, keys in enumerate(demands):
            missing = sum(key not in cache for key in keys)
            misses += missing
            count = max(0, len(cache) + missing - slots)
            if count:
                evictable = cache.keys() - set(keys)
                victims = sorted(evictable, key=lambda k: (cache[k], k), reverse=policy == "optimal")
                for key in victims[:count]:
                    del cache[key]
            cache.update(next_uses[i] if policy == "optimal" else dict.fromkeys(keys, i))
        result[policy + "_loads"] = misses
    return result


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("trace",type=Path)
    p.add_argument("--slots",type=int,nargs="+",default=[151,227,303])
    args = p.parse_args()
    demands = read_demands(args.trace)
    print(json.dumps({"batches":len(demands), "distinct_keys":len(set().union(*demands)),
                      "unique_demands":sum(map(len,demands)),
                      "slots":{size:replay(demands,size) for size in args.slots}},indent=2))
