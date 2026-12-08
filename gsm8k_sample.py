"""Score a fixed random subset of the English GSM8K test split with one Qwen 4 response per question."""
import argparse
import hashlib
import json
import random
import re
import time
from pathlib import Path
from urllib.request import Request, urlopen


REVISION = "3101c7d5072418e28b9008a6636bde82a006892c"
URL = f"https://raw.githubusercontent.com/openai/grade-school-math/{REVISION}/grade_school_math/data/test.jsonl"
DIGEST = "3730d312f6e3440559ace48831e51066acaca737f6eabec99bccb9e4b3c39d14"


def questions(path, n=8):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != DIGEST:
        raise ValueError("Unexpected GSM8K test split. Retrieve " + URL)
    rows = [json.loads(line) for line in data.splitlines()]
    for index in random.Random(20261208).sample(range(len(rows)), n):
        row = rows[index]
        prompt = row["question"] + "\nWork it out briefly. On the final line write #### followed by just the numeric answer."
        yield index, prompt, int(row["answer"].rsplit("####", 1)[1].strip().replace(",", ""))


def final_answer(text):
    marker = re.search(r"(?m)^\s*####\s*([-+]?\d[\d,]*)(?:\.0+)?\s*\Z", text)
    return int(marker[1].replace(",", "")) if marker else None


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("dataset", type=Path)
    p.add_argument("--url", default="http://127.0.0.1:8194")
    p.add_argument("--count", type=int, default=8)
    args = p.parse_args()
    for index, prompt, expected in questions(args.dataset, args.count):
        body = {"model": "qwen4-35b-a3b", "messages": [{"role": "user", "content": prompt}],
                "max_tokens": 512, "temperature": 0, "seed": 42, "cache_prompt": False,
                "chat_template_kwargs": {"enable_thinking": False}}
        req = Request(args.url + "/v1/chat/completions", data=json.dumps(body).encode(),
                      headers={"Content-Type": "application/json"})
        start = time.monotonic()
        with urlopen(req, timeout=300) as resp:
            result = json.load(resp)
        choice = result["choices"][0]
        text = choice["message"]["content"]
        answer = final_answer(text)
        print(json.dumps({"index": index, "expected": expected, "answer": answer, "passed": expected == answer,
                          "finish": choice["finish_reason"], "response": text, "usage": result["usage"],
                          "elapsed_seconds": round(time.monotonic()-start, 3)}), flush=True)


if __name__ == "__main__":
    main()
