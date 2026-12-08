#!/usr/bin/env python3
"""Benchmark follow-up prompt suggestions against an OpenAI-compatible local server.

Usage: suggest_bench.py --url http://127.0.0.1:8194 --label NAME --pid SERVER_PID --out results.jsonl [--model ID]
"""
import argparse
import json
import re
import subprocess
import threading
import time
import urllib.request

SYSTEM = ("You suggest what the user might ask next in a chat. Read the conversation and reply with ONLY a JSON array "
          "of exactly 3 short follow-up messages the user could send, written in the user's voice. Each under 12 words. "
          "Mix: one that goes deeper, one that asks for an example or next step, one that branches to a related topic. "
          "No numbering, no explanation, no Markdown.")

FIXTURES = [
    ("storage", [
        ("user", "My Mac says the disk is almost full. What usually takes up the most space?"),
        ("assistant", "The usual culprits are large media libraries, old iPhone backups, app caches, Xcode data, "
                      "virtual machines and downloaded AI model weights, which can be tens of gigabytes each. "
                      "Start with a size scan of your home folder to see which of these applies to you.")]),
    ("sourdough", [
        ("user", "Why is my sourdough bread so dense?"),
        ("assistant", "Dense sourdough usually means the dough was underproofed or the starter was weak. Make sure "
                      "your starter doubles within 4 to 8 hours after feeding, and let the dough rise until it has "
                      "grown about 50 percent and feels airy before shaping.")]),
    ("python", [
        ("user", "My Python script says KeyError: 'name' when reading a JSON file."),
        ("assistant", "That means at least one object in your JSON has no \"name\" field. Use item.get(\"name\") to "
                      "return None instead of raising, or check with if \"name\" in item before reading it. Printing "
                      "the offending item will show you which record is missing the key.")]),
    ("rome", [
        ("user", "How did the Romans build roads that lasted so long?"),
        ("assistant", "Roman roads were built in layers: a dug-out trench filled with large stones, then gravel and "
                      "lime mortar, then tightly fitted paving stones on top. A curved surface and side ditches "
                      "drained water away, which prevented the freeze and erosion damage that ruins most roads.")]),
    ("japan", [
        ("user", "I have 10 days in Japan on a budget. Is the rail pass worth it?"),
        ("assistant", "Since the 2023 price increase the nationwide pass only pays off if you make several long trips, "
                      "such as Tokyo to Hiroshima and back. For a Tokyo, Kyoto and Osaka loop, individual shinkansen "
                      "tickets or a regional pass are usually cheaper.")]),
    ("battery", [
        ("user", "My iPhone battery health is at 82%. Should I replace it?"),
        ("assistant", "Apple considers 80 percent the point where a battery is consumed. At 82 percent you may notice "
                      "shorter days and occasional slowdowns under load. If the phone still gets you through the day, "
                      "you can wait, but plan a replacement within the next several months.")]),
]


def sample_rss(pid, stop, peak):
    while not stop.is_set():
        try:
            out = subprocess.run(["ps", "-o", "rss=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
            if out:
                peak[0] = max(peak[0], int(out) * 1024)
        except Exception:
            pass
        stop.wait(0.25)


def parse(text):
    cleaned = re.sub(r"<think>.*?</think>", "", text, flags=re.S).strip()
    strict = None
    try:
        value = json.loads(cleaned)
        if isinstance(value, list) and len(value) == 3 and all(isinstance(s, str) and s.strip() for s in value):
            strict = value
    except ValueError:
        pass
    lenient = strict
    if lenient is None:
        match = re.search(r"\[.*?\]", cleaned, flags=re.S)
        if match:
            try:
                value = json.loads(match.group(0))
                if isinstance(value, list) and all(isinstance(s, str) for s in value) and len(value) >= 3:
                    lenient = value[:3]
            except ValueError:
                pass
    return strict, lenient


def run_one(url, model, convo, max_tokens):
    messages = [{"role": "system", "content": SYSTEM}]
    transcript = "\n\n".join(f"{'User' if r == 'user' else 'Assistant'}: {t}" for r, t in convo)
    messages.append({"role": "user", "content": "Conversation:\n\n" + transcript + "\n\nReturn the JSON array now."})
    body = {"messages": messages, "max_tokens": max_tokens, "temperature": 0, "stream": True,
            "stream_options": {"include_usage": True}}
    if model:
        body["model"] = model
    req = urllib.request.Request(url + "/v1/chat/completions", json.dumps(body).encode(),
                                 {"Content-Type": "application/json"})
    start = time.perf_counter()
    first = None
    text, usage = [], None
    with urllib.request.urlopen(req, timeout=300) as resp:
        for raw in resp:
            line = raw.decode().strip()
            if not line.startswith("data:"):
                continue
            data = line[5:].strip()
            if data == "[DONE]":
                break
            event = json.loads(data)
            if event.get("usage"):
                usage = event["usage"]
            for choice in event.get("choices", []):
                piece = (choice.get("delta") or {}).get("content") or ""
                if piece:
                    if first is None:
                        first = time.perf_counter() - start
                    text.append(piece)
    total = time.perf_counter() - start
    out = "".join(text)
    tokens = (usage or {}).get("completion_tokens")
    prompt_tokens = (usage or {}).get("prompt_tokens")
    decode = None
    if tokens and first is not None and total > first and tokens > 1:
        decode = (tokens - 1) / (total - first)
    strict, lenient = parse(out)
    return {"first_s": first, "total_s": total, "completion_tokens": tokens, "prompt_tokens": prompt_tokens,
            "decode_tps": decode, "text": out, "strict": strict, "lenient": lenient}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", required=True)
    ap.add_argument("--label", required=True)
    ap.add_argument("--model", default="")
    ap.add_argument("--pid", type=int, required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--reps", type=int, default=3)
    ap.add_argument("--max-tokens", type=int, default=120)
    args = ap.parse_args()
    peak, stop = [0], threading.Event()
    threading.Thread(target=sample_rss, args=(args.pid, stop, peak), daemon=True).start()
    run_one(args.url, args.model, FIXTURES[0][1], args.max_tokens)  # warm-up, not recorded
    with open(args.out, "a") as fh:
        for rep in range(args.reps):
            for name, convo in FIXTURES:
                row = run_one(args.url, args.model, convo, args.max_tokens)
                row.update(engine=args.label, fixture=name, rep=rep, peak_rss_bytes=peak[0])
                fh.write(json.dumps(row) + "\n")
                fh.flush()
                print(f"{args.label} {name} rep{rep}: first={row['first_s']} total={row['total_s']:.2f}s "
                      f"tok={row['completion_tokens']} tps={row['decode_tps']} strict={row['strict'] is not None}",
                      flush=True)
    stop.set()
    print(f"peak RSS {peak[0] / 2**30:.2f} GiB")


if __name__ == "__main__":
    main()
