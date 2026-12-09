#!/usr/bin/env python3
"""Fixed decode-speed probe for Inkling 2 Mini servers: six prompts, greedy, effort none, 400-token cap.

One warm-up request is discarded; every prompt then runs --reps times. Prints and appends a JSON summary line.
"""
import argparse
import json
import statistics
import time
from pathlib import Path

from inkling_bench import run  # inkling_bench.py is published here as mac-inkling-runtimes.py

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


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", required=True)
    ap.add_argument("--model", required=True)
    ap.add_argument("--label", required=True)
    ap.add_argument("--reps", type=int, default=2)
    ap.add_argument("--max-tokens", type=int, default=400)
    ap.add_argument("--effort", default="none")
    ap.add_argument("--extra", default="{}")
    ap.add_argument("--out", default=str(Path(__file__).with_name("speed.jsonl")))
    a = ap.parse_args()
    extra = {"temperature": 0, **json.loads(a.extra)}
    run(a.url, a.model, "Say hi.", a.effort, 16, 300, extra)
    rows = []
    for rep in range(a.reps):
        for name, prompt in PROMPTS.items():
            r = run(a.url, a.model, prompt, a.effort, a.max_tokens, 600, extra)
            rows.append({"prompt": name, "rep": rep, "tps": r["decode_tps"], "tokens": r["completion_tokens"],
                         "ttft": r["first_token_s"], "total": r["total_s"]})
            print(f"{name:8} rep{rep} {r['decode_tps']:6.1f} tok/s {r['completion_tokens']:4} tok ttft {r['first_token_s']:.2f}s", flush=True)
    per = {n: statistics.median(x["tps"] for x in rows if x["prompt"] == n) for n in PROMPTS}
    summary = {"label": a.label, "when": time.strftime("%Y-%m-%dT%H:%M:%S"), "median_tps": statistics.median(per.values()),
               "per_prompt": per, "tokens": sum(x["tokens"] for x in rows), "seconds": sum(x["total"] for x in rows),
               "extra": json.loads(a.extra), "rows": rows}
    print(json.dumps({k: v for k, v in summary.items() if k != "rows"}, indent=1))
    with open(a.out, "a") as f:
        f.write(json.dumps(summary) + "\n")


if __name__ == "__main__":
    main()
