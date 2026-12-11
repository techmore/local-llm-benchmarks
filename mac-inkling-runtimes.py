#!/usr/bin/env python3
"""Time Inkling 2 Mini (or any reasoning model) on the fixed 8-question GSM8K sample over an OpenAI-compatible server.

Thinking can arrive as delta.reasoning_content (llama.cpp), delta.reasoning (Ollama), or inline in content as
<|content_thinking|>...<|end_message|> when the server passes raw output through. All three are separated from
the visible answer, which is what gets scored.
"""
import argparse
import hashlib
import json
import os
import random
import re
import time
import urllib.request
from pathlib import Path

DIGEST = "3730d312f6e3440559ace48831e51066acaca737f6eabec99bccb9e4b3c39d14"
THINK_OPEN, THINK_CLOSE = "<|content_thinking|>", "<|end_message|>"


def questions(path, n=8):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != DIGEST:
        raise ValueError("Unexpected GSM8K test split")
    rows = [json.loads(line) for line in data.splitlines()]
    for index in random.Random(20261208).sample(range(len(rows)), n):
        row = rows[index]
        prompt = row["question"] + "\nWork it out briefly. On the final line write #### followed by just the numeric answer."
        yield index, prompt, int(row["answer"].rsplit("####", 1)[1].strip().replace(",", ""))


def final_answer(text):
    marker = re.search(r"(?m)^\s*####\s*\**\s*([-+]?\d[\d,]*)(?:\.0+)?\**\s*\Z", text.strip())
    return int(marker[1].replace(",", "")) if marker else None


def split_inline(text):
    if THINK_OPEN in text:
        before, _, rest = text.partition(THINK_OPEN)
        thought, closed, after = rest.partition(THINK_CLOSE)
        return thought, (before + after) if closed else before, bool(closed)
    return "", text, True


def run(url, model, prompt, effort, max_tokens, timeout, extra=None):
    messages = prompt if isinstance(prompt, list) else [{"role": "user", "content": prompt}]
    body = {"messages": messages, "max_tokens": max_tokens, "temperature": 0,
            "stream": True, "stream_options": {"include_usage": True}}
    if model:
        body["model"] = model
    if effort:
        body["reasoning_effort"] = effort
        body["chat_template_kwargs"] = {"reasoning_effort": effort}
    body.update(extra or {})
    headers = {"Content-Type": "application/json"}
    if os.environ.get("BENCH_API_KEY"):
        headers["Authorization"] = "Bearer " + os.environ["BENCH_API_KEY"]
    req = urllib.request.Request(url.rstrip("/") + "/v1/chat/completions", json.dumps(body).encode(), headers)
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    start = time.perf_counter()
    first_any = first_visible = None
    content, reasoning, usage, finish = [], [], None, None
    with opener.open(req, timeout=timeout) as resp:
        for raw in resp:
            line = raw.decode().strip()
            if not line.startswith("data:") or line[5:].strip() == "[DONE]":
                continue
            event = json.loads(line[5:])
            usage = event.get("usage") or usage
            for choice in event.get("choices", []):
                delta = choice.get("delta") or {}
                finish = choice.get("finish_reason") or finish
                think = delta.get("reasoning_content") or delta.get("reasoning") or ""
                text = delta.get("content") or ""
                now = time.perf_counter() - start
                if (think or text) and first_any is None:
                    first_any = now
                reasoning.append(think)
                content.append(text)
                if text and first_visible is None:
                    _, visible, closed = split_inline("".join(content))
                    if closed and visible.strip():
                        first_visible = now
    total = time.perf_counter() - start
    inline_thought, visible, closed = split_inline("".join(content))
    thought = "".join(reasoning) + inline_thought
    tokens = (usage or {}).get("completion_tokens")
    decode = (tokens - 1) / (total - first_any) if tokens and first_any is not None and total > first_any else None
    return {"first_token_s": first_any, "first_visible_s": first_visible, "total_s": total,
            "completion_tokens": tokens, "prompt_tokens": (usage or {}).get("prompt_tokens"), "decode_tps": decode,
            "finish": finish, "thinking_chars": len(thought), "thinking_closed": closed,
            "answer": visible.strip(), "thinking": thought}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("dataset", type=Path)
    ap.add_argument("--url", required=True)
    ap.add_argument("--model", default="")
    ap.add_argument("--label", required=True)
    ap.add_argument("--effort", default="low")
    ap.add_argument("--max-tokens", type=int, default=4096)
    ap.add_argument("--timeout", type=int, default=900)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    items = list(questions(args.dataset))
    run(args.url, args.model, "What is 2 + 3? Reply with just the number.", args.effort, 256, args.timeout)  # warm-up
    with open(args.out, "a") as fh:
        for index, prompt, expected in items:
            row = run(args.url, args.model, prompt, args.effort, args.max_tokens, args.timeout)
            row.update(label=args.label, effort=args.effort, index=index, expected=expected,
                       got=final_answer(row["answer"]))
            row["passed"] = row["got"] == expected
            fh.write(json.dumps(row) + "\n")
            fh.flush()
            print(f"{args.label} q{index}: pass={row['passed']} visible@{row['first_visible_s'] and round(row['first_visible_s'], 1)}s "
                  f"total={row['total_s']:.1f}s tok={row['completion_tokens']} tps={row['decode_tps'] and round(row['decode_tps'], 1)} "
                  f"think={row['thinking_chars']}ch finish={row['finish']}", flush=True)


if __name__ == "__main__":
    main()
