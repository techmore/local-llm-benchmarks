#!/usr/bin/env python3
"""Sample one warmed Qwen 4 llama.cpp process continuously for a timed interval."""
import argparse
import importlib.util
import json
from pathlib import Path
import re
import subprocess
import time

spec = importlib.util.spec_from_file_location("qwen4_benchmark", Path(__file__).with_name("benchmark-qwen4.py"))
benchmark = importlib.util.module_from_spec(spec)
spec.loader.exec_module(benchmark)


def observation(pid):
    swap = subprocess.run(["sysctl", "-n", "vm.swapusage"], capture_output=True, text=True)
    match = re.search(r"used\s*=\s*([\d.]+)([KMGT])", swap.stdout)
    therm = subprocess.run(["pmset", "-g", "therm"], capture_output=True, text=True)
    rss = subprocess.run(["ps", "-p", str(pid), "-o", "rss="], capture_output=True, text=True).stdout.strip()
    return {
        "swap_used_mib": round(float(match[1]) * {"K":1/1024,"M":1,"G":1024,"T":1024**2}[match[2]], 2) if match else None,
        "server_rss_mib": round(int(rss)/1024, 2) if rss.isdigit() else None,
        "thermal_status": [line.strip() for line in therm.stdout.splitlines() if "warning" in line.lower() or "limit" in line.lower()],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pid", type=int, required=True)
    parser.add_argument("--seconds", type=float, default=900)
    parser.add_argument("--tokens", type=int, default=256)
    parser.add_argument("--url", default="http://127.0.0.1:8194")
    args = parser.parse_args()
    if args.seconds <= 0 or args.tokens <= 0:
        parser.error("seconds and tokens must be positive")
    warm = benchmark.sample(args.url, benchmark.SHORT_PROMPT, 32)
    print(json.dumps({"kind":"warmup","metrics":warm}), flush=True)
    start = time.monotonic()
    observed_at = None
    i = 0
    while time.monotonic()-start < args.seconds:
        elapsed = time.monotonic()-start
        if observed_at is None or elapsed-observed_at >= 25:
            print(json.dumps({"kind":"system", "elapsed_s":round(elapsed, 3), **observation(args.pid)}), flush=True)
            observed_at = elapsed
        i += 1
        try:
            result = benchmark.sample(args.url, benchmark.SHORT_PROMPT, args.tokens)
        except Exception as err:
            print(json.dumps({"kind":"failure", "sample":i, "elapsed_s":round(elapsed, 3),
                              "error_type":type(err).__name__}), flush=True)
            time.sleep(1)
            continue
        print(json.dumps({"kind":"sample", "sample":i, "start_s":round(elapsed, 3),
                          "end_s":round(time.monotonic()-start, 3), **result}), flush=True)
    print(json.dumps({"kind":"end", "elapsed_s":round(time.monotonic()-start, 3), **observation(args.pid)}), flush=True)


if __name__ == "__main__":
    main()
