#!/usr/bin/env python3
"""Inkling 2 Mini decode speed on Linux (omarchy-mlx), measured like the macOS speed test.

Same six prompts, greedy, thinking off (reasoning_effort "none"), 400-token cap, one discarded warm-up,
2 reps. Decode tok/s = (tokens - 1) / (end - first token), the same formula mac-inkling-speedbench.py
uses over HTTP. Appends one JSON summary line (with provenance) to --out.
"""
import argparse
import json
import platform
import statistics
import subprocess
import time
from pathlib import Path

PROMPTS = {
    "essay": "Write a 300-word essay on why lighthouses were built where they were.",
    "code": "Write a Python function that parses an ISO 8601 duration like P3DT4H5M into seconds, with a short docstring and three doctests.",
    "explain": "Explain how a refrigerator moves heat out of its interior, step by step, for a curious teenager.",
    "list": "List twelve practical tips for keeping a small vegetable garden healthy through a hot summer, one sentence each.",
    "math": "A train leaves at 9:40 and travels 212 km at 80 km/h, then 95 km at 60 km/h after a 12-minute stop. When does it arrive? Show the working.",
    "rewrite": "Rewrite this paragraph in plain, friendly English, keeping every fact:\n\n"
    "The municipal water authority hereby notifies all residential account holders that, commencing on the first "
    "business day of the forthcoming month, scheduled maintenance of the primary distribution main will necessitate "
    "intermittent interruptions of service between the hours of 09:00 and 15:00. Account holders are advised to "
    "maintain an adequate reserve of potable water for drinking and cooking. Inquiries may be directed to the "
    "customer service centre, which operates Monday through Friday, excluding public holidays.",
}


def sh(cmd):
    try:
        return subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=20).stdout.strip()
    except Exception as e:  # provenance is best effort
        return f"unavailable: {e}"


def one(model, tok, prompt, max_tokens, effort):
    from mlx_lm import stream_generate
    from mlx_lm.sample_utils import make_sampler

    text = tok.apply_chat_template([{"role": "user", "content": prompt}], add_generation_prompt=True,
                                   tokenize=False, reasoning_effort=effort)
    start = time.perf_counter()
    first, n, out, last = None, 0, [], None
    for r in stream_generate(model, tok, text, max_tokens=max_tokens, sampler=make_sampler(temp=0.0)):
        if first is None:
            first = time.perf_counter() - start
        n = r.generation_tokens
        out.append(r.text)
        last = r
    total = time.perf_counter() - start
    tps = (n - 1) / (total - first) if n > 1 and total > first else None
    return {"tps": tps, "tokens": n, "ttft": first, "total": total,
            "engine_gen_tps": getattr(last, "generation_tps", None), "text": "".join(out)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", required=True, help="local path or HF repo id")
    ap.add_argument("--label", required=True)
    ap.add_argument("--reps", type=int, default=2)
    ap.add_argument("--max-tokens", type=int, default=400)
    ap.add_argument("--effort", default="none")
    ap.add_argument("--out", default="results.jsonl")
    a = ap.parse_args()

    import mlx.core as mx
    from mlx_lm import load

    t0 = time.perf_counter()
    model, tok = load(a.model)
    load_s = time.perf_counter() - t0
    print(f"loaded in {load_s:.1f}s on {mx.default_device()}", flush=True)
    one(model, tok, "Say hi.", 16, a.effort)  # warm-up, discarded

    rows = []
    for rep in range(a.reps):
        for name, prompt in PROMPTS.items():
            r = one(model, tok, prompt, a.max_tokens, a.effort)
            rows.append({"prompt": name, "rep": rep, **r})
            print(f"{name:8} rep{rep} {r['tps']:6.1f} tok/s {r['tokens']:4} tok ttft {r['ttft']:.2f}s", flush=True)

    per = {n: statistics.median(x["tps"] for x in rows if x["prompt"] == n) for n in PROMPTS}
    try:
        import mlx_lm
        mlx_lm_version = mlx_lm.__version__
    except Exception:
        mlx_lm_version = "?"
    summary = {
        "label": a.label, "when": time.strftime("%Y-%m-%dT%H:%M:%S"), "median_tps": statistics.median(per.values()),
        "per_prompt": per, "tokens": sum(x["tokens"] for x in rows), "seconds": sum(x["total"] for x in rows),
        "load_s": load_s, "model": a.model, "effort": a.effort, "max_tokens": a.max_tokens,
        "provenance": {
            "mlx_core": getattr(mx, "__version__", "?"), "mlx_lm": mlx_lm_version, "device": str(mx.default_device()),
            "kernel": platform.release(), "os": sh("grep PRETTY_NAME /etc/os-release"),
            "cpu": sh("grep -m1 -iE 'model name|^Model' /proc/cpuinfo; tr -d '\\0' < /proc/device-tree/model 2>/dev/null"),
            "vulkan": sh("vulkaninfo --summary 2>/dev/null | grep -E 'deviceName|driverName|driverInfo|apiVersion' | head -4"),
            "mem": sh("free -g | sed -n 2p"), "power": sh("cat /sys/class/power_supply/*/online 2>/dev/null | tr '\\n' ' '"),
            "omarchy_patches": sh("ls \"$(python3 -c 'import mlx_lm,os;print(os.path.dirname(mlx_lm.__file__))' 2>/dev/null)\" "
                                  "| grep -ci omarchy"),
        },
        "rows": [{k: v for k, v in x.items() if k != "text"} | {"text_head": x["text"][:160]} for x in rows],
    }
    print(json.dumps({k: v for k, v in summary.items() if k != "rows"}, indent=1))
    with open(a.out, "a") as f:
        f.write(json.dumps(summary) + "\n")


if __name__ == "__main__":
    main()
