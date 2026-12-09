#!/usr/bin/env python3
"""Six-prompt Inkling speed test through mlxfast's bench-worker (Engine Protocol v1.1, free-run decode).

Same prompts, chat template (reasoning_effort "none"), greedy decoding and 400-token budget as speedbench.py.
Differences, recorded in every summary: free-run decoding ignores stop tokens, so every sample decodes exactly
--max-tokens; and timing is the worker's request round trip instead of HTTP streaming.
  first  = free_decode_begin round trip (prefill + first token)
  decode = (count) / free_decode_run round trip
"""
import argparse
import json
import statistics
import subprocess
import sys
import time

from speedbench import PROMPTS


class Worker:
    def __init__(self, binary, weights, extra_env, kv_bytes):
        import os
        env = {**os.environ, **extra_env}
        self.p = subprocess.Popen([binary, "runtime-worker", "--weights", weights, "--speculative-protocol", "v1.1", "--kv-bytes", str(kv_bytes)],
                                  stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=sys.stderr, text=True, env=env)
        self.hello = json.loads(self.p.stdout.readline())
        self.n = 0

    def call(self, kind, **fields):
        self.n += 1
        self.p.stdin.write(json.dumps({"id": self.n, "kind": kind, **fields}) + "\n")
        self.p.stdin.flush()
        t = time.perf_counter()
        line = self.p.stdout.readline()
        dt = time.perf_counter() - t
        r = json.loads(line)
        if not r.get("ok"):
            raise RuntimeError(f"{kind} failed: {line[:500]}")
        return r, dt

    def close(self):
        self.p.stdin.close()
        self.p.wait(timeout=120)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--worker", required=True)
    ap.add_argument("--weights", required=True)
    ap.add_argument("--tokenizer", required=True, help="directory with tokenizer.json and chat_template")
    ap.add_argument("--label", required=True)
    ap.add_argument("--mtp-depth", type=int, default=0)
    ap.add_argument("--reps", type=int, default=2)
    ap.add_argument("--max-tokens", type=int, default=400)
    ap.add_argument("--env", default="{}", help="JSON of extra environment variables (engine knobs)")
    ap.add_argument("--kv-bytes", type=int, default=1 << 30)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    from transformers import AutoTokenizer
    tok = AutoTokenizer.from_pretrained(a.tokenizer)

    def ids(prompt):
        text = tok.apply_chat_template([{"role": "user", "content": prompt}], add_generation_prompt=True,
                                       tokenize=False, reasoning_effort="none")
        return list(tok.encode(text, add_special_tokens=False))

    spec = {"mode": "mtp", "mtp": {"depth": a.mtp_depth}} if a.mtp_depth else {"mode": "serial"}
    t0 = time.perf_counter()
    w = Worker(a.worker, a.weights, json.loads(a.env), a.kv_bytes)
    load_s = time.perf_counter() - t0
    print(f"hello after {load_s:.1f}s: {json.dumps(w.hello)[:300]}", flush=True)

    def one(prompt, count):
        r0, first = w.call("free_decode_begin", seed_tokens=ids(prompt), spec=spec)
        r1, run = w.call("free_decode_run", count=count - 1)
        toks = [r0.get("seed_token")] + (r1.get("tokens") or [])
        return {"first": first, "run_s": run, "tokens": len(toks), "tps": (len(toks) - 1) / run if run > 0 else None,
                "text_head": tok.decode([t for t in toks if t is not None][:60]),
                "acceptance": r1.get("acceptance_lengths"), "drafted_total": r1.get("drafted_total")}

    one("Say hi.", 16)  # warm-up, discarded
    rows = []
    for rep in range(a.reps):
        for name, prompt in PROMPTS.items():
            r = one(prompt, a.max_tokens)
            rows.append({"prompt": name, "rep": rep, **r})
            print(f"{name:8} rep{rep} {r['tps']:6.1f} tok/s {r['tokens']:4} tok first {r['first']:.2f}s", flush=True)
    w.close()
    per = {n: statistics.median(x["tps"] for x in rows if x["prompt"] == n) for n in PROMPTS}
    summary = {"label": a.label, "when": time.strftime("%Y-%m-%dT%H:%M:%S"), "median_tps": statistics.median(per.values()),
               "per_prompt": per, "first_median": statistics.median(x["first"] for x in rows), "load_s": load_s,
               "spec": spec, "env": json.loads(a.env), "kv_bytes": a.kv_bytes, "hello": w.hello,
               "notes": "free-run decode: stop tokens ignored, every sample decodes exactly max_tokens",
               "rows": rows}
    print(json.dumps({k: v for k, v in summary.items() if k not in ("rows", "hello")}, indent=1))
    with open(a.out, "a") as f:
        f.write(json.dumps(summary) + "\n")


if __name__ == "__main__":
    main()
