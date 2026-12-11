#!/usr/bin/env python3
"""Find which knobs of nano's `inkling` preset break Inkling on this Mac (NonFiniteLogits / Metal errors).

Each trial writes a knobs file containing the preset minus a removed set and runs one short greedy prompt.
Assumes the failure needs at least one knob of the removed set; bisects until single culprits remain.
"""
import json
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).parent
MODEL = str(Path.home() / ".mlx-serve/models/inkling-2-mini-4bit")
PRESET = json.loads((HERE / "nano/inkling-preset.json").read_text())
LOG = HERE / "nano-bisect.jsonl"


def trial(removed, tag):
    knobs = {k: v for k, v in PRESET.items() if k not in removed}
    f = HERE / "nano/knobs-trial.json"
    f.write_text(json.dumps(knobs))
    t0 = time.time()
    p = subprocess.run([str(HERE / "nano/nano"), "run", MODEL, "What is 2 plus 2? Answer with one digit.", "--json",
                        "--no-think", "--max-tokens", "12", "--context", "1024", "--knobs", str(f)],
                       capture_output=True, text=True, timeout=1200)
    out = [l for l in p.stdout.splitlines() if l.startswith("{")]
    d = json.loads(out[-1]) if out else {}
    err = p.stderr.strip().splitlines()[-1] if p.stderr.strip() else ""
    ok = p.returncode == 0 and (d.get("reply_tokens") or 0) > 0
    row = {"tag": tag, "removed": sorted(removed), "ok": ok, "text": d.get("text"), "err": err,
           "decode": d.get("reply_tokens_per_second"), "prefill": d.get("prompt_tokens_per_second"), "wall": time.time() - t0}
    with open(LOG, "a") as fh:
        fh.write(json.dumps(row) + "\n")
    print(f"{tag:28} removed={len(removed):2} ok={ok} decode={row['decode']} err={err[-90:]!r} text={(d.get('text') or '')[:40]!r}", flush=True)
    return ok


def culprits(cands, base=frozenset()):
    """Known: removing base | cands makes it work. Return a small subset of cands that must also be removed."""
    if len(cands) == 1:
        return list(cands)
    a, b = cands[:len(cands) // 2], cands[len(cands) // 2:]
    if trial(set(base) | set(a), f"rm {len(a)} ({a[0]}..)"):
        return culprits(a, base)
    if trial(set(base) | set(b), f"rm {len(b)} ({b[0]}..)"):
        return culprits(b, base)
    ra = culprits(a, frozenset(base) | set(b))
    return ra + culprits(b, frozenset(base) | set(ra))


if __name__ == "__main__":
    keys = [k for k in PRESET]
    if trial(set(), "full preset"):
        print("full preset works at this context; nothing to bisect"); sys.exit()
    if not trial(set(keys), "all removed"):
        print("fails even with every knob removed"); sys.exit()
    print("CULPRITS:", culprits(keys))
