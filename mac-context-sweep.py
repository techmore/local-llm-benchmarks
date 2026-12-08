"""Run the two smallest pratikgx context sizes on an isolated llama-server."""
import argparse
import json
import statistics
import time
from urllib.request import Request, urlopen

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--base", default="http://127.0.0.1:8197")
parser.add_argument("--runs", type=int, default=6)
args = parser.parse_args()

def post(path, body):
    request = Request(args.base + path, data=json.dumps(body).encode(),
                      headers={"Content-Type": "application/json"})
    return urlopen(request, timeout=600)

def measure(tokens):
    body = dict(prompt=tokens, n_predict=256, ignore_eos=True, temperature=0,
                seed=42, cache_prompt=False, stream=True)
    start = time.monotonic()
    first = None
    with post("/completion", body) as stream:
        for line in stream:
            if not line.startswith(b"data: ") or line.strip().endswith(b"[DONE]"):
                continue
            event = json.loads(line[6:])
            if first is None and event.get("content"):
                first = time.monotonic() - start
            if event.get("stop") and "timings" in event:
                timings = event["timings"]
                if timings["prompt_n"] != len(tokens) or timings["predicted_n"] != 256:
                    raise ValueError(f"Unexpected effective workload: {timings}")
                if first is None:
                    raise ValueError("No visible text")
                return dict(prompt_tokens=timings["prompt_n"], output_tokens=256,
                            prefill_tps=timings["prompt_per_second"],
                            decode_tps=timings["predicted_per_second"], first_text_s=first)
    raise ValueError("Incomplete stream")

for size in (512, 4096):
    content = "The morning train arrived on time. " * size
    with post("/tokenize", dict(content=content, add_special=True)) as response:
        tokens = json.load(response)["tokens"][:size]
    for index in range(args.runs + 1):
        sample = measure(tokens)
        print(json.dumps(dict(warmup=index == 0, sample=index, **sample)), flush=True)
