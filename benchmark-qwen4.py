#!/usr/bin/env python3
"""Measure Qwen 4 text generation on a local llama.cpp server."""

import argparse
import hashlib
import json
import statistics
import time
from urllib.request import Request, urlopen


SHORT_PROMPT = (
    "Explain how a city library could lend board games. Write a detailed plan "
    "with logistical steps and examples in at least 400 words."
)
RECORD = (
    "On Tuesday the library counted all returned board games. Staff checked "
    "the labels, sorted the pieces by colour, and updated each loan record. "
    "Games missing pieces were set aside at the repair desk.\n"
)
LONG_PROMPT = (
    "Use these daily notes as context.\n\n" + RECORD * 96 + "\n" + SHORT_PROMPT
)


def post(base_url, path, body):
    request = Request(
        base_url + path,
        data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json"},
    )
    return urlopen(request, timeout=180)


def sample(base_url, prompt, count):
    with post(base_url, "/apply-template", {
        "messages": [{"role": "user", "content": prompt}],
        "reasoning_effort": "off",
        "chat_template_kwargs": {"enable_thinking": False},
    }) as response:
        formatted_prompt = json.load(response)["prompt"]

    started = time.perf_counter()
    first_token = None
    result = None
    pieces = []
    with post(base_url, "/completion", {
        "prompt": formatted_prompt,
        "n_predict": count,
        "temperature": 0,
        "seed": 42,
        "cache_prompt": False,
        "stream": True,
    }) as stream:
        for line in stream:
            if not line.startswith(b"data:"):
                continue
            payload = line[5:].strip()
            if payload == b"[DONE]":
                break
            event = json.loads(payload)
            if "error" in event:
                raise RuntimeError(event["error"])
            if first_token is None and event.get("content"):
                first_token = time.perf_counter()
            if event.get("content") and not event.get("stop"):
                pieces.append(event["content"])
            if event.get("stop"):
                result = event
                break

    if first_token is None or result is None:
        raise RuntimeError("The server did not produce a complete text response")
    timing = result["timings"]
    return {
        "prompt_tokens": timing["prompt_n"],
        "generated_tokens": timing["predicted_n"],
        "first_token_seconds": round(first_token - started, 3),
        "prompt_tokens_per_second": round(timing["prompt_per_second"], 2),
        "generation_tokens_per_second": round(timing["predicted_per_second"], 2),
        "total_seconds": round(time.perf_counter() - started, 3),
        "text_sha256": hashlib.sha256("".join(pieces).encode()).hexdigest(),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", default="http://127.0.0.1:8194")
    parser.add_argument("--runs", type=int, default=3)
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be positive")
    url = args.url.rstrip("/")
    sample(url, SHORT_PROMPT, 32)
    for name, prompt in (("short", SHORT_PROMPT), ("long", LONG_PROMPT)):
        runs = []
        for run in range(1, args.runs + 1):
            result = sample(url, prompt, 128)
            print(json.dumps({"prompt": name, "run": run, **result}), flush=True)
            runs.append(result)
        medians = {
            key: statistics.median(row[key] for row in runs)
            for key, value in runs[0].items()
            if isinstance(value, (int, float))
        }
        print(json.dumps({"prompt": name, "median": medians}), flush=True)


if __name__ == "__main__":
    main()
