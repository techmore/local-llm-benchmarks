#!/usr/bin/env python3
"""Run one model configuration on the pinned 9-turn Multi-IF slice and a 30-question GSM8K sample.

Multi-IF replies are written in the shape multi_if_phone.py scores (key, turn, prompt, reply, completed).
Thinking is removed from replies before they are stored as the visible answer.
"""
import argparse
import importlib.util
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
WORK = HERE.parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(WORK / "github-publication"))
import inkling_bench as ib  # noqa: E402

spec = importlib.util.spec_from_file_location("fixtures", WORK / "github-publication" / "mac-phone-fixtures.py")
fixtures = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fixtures)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--url", required=True)
    ap.add_argument("--model", default="")
    ap.add_argument("--label", required=True)
    ap.add_argument("--effort", default="")
    ap.add_argument("--extra", default="{}", help="JSON merged into each request body")
    ap.add_argument("--max-tokens", type=int, default=4096)
    ap.add_argument("--gsm8k", type=int, default=30)
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()
    extra = json.loads(args.extra)
    args.out.mkdir(parents=True, exist_ok=True)

    def call(messages):
        return ib.run(args.url, args.model, messages, args.effort, args.max_tokens, 1200, extra)

    call("What is 2 + 3? Reply with just the number.")  # warm-up
    selected = [json.loads(l) for l in (WORK / "multi-if" / "selected.jsonl").read_text().splitlines()]
    with open(args.out / "multi-if-replies.jsonl", "w") as fh:
        for case in selected:
            messages = [{"role": "system", "content": fixtures.SYSTEM}]
            for turn, prompt in enumerate(case["prompts"], 1):
                messages.append({"role": "user", "content": prompt})
                row = call(messages)
                done = row["finish"] == "stop" and row["thinking_closed"] and bool(row["answer"])
                row.update(label=args.label, key=case["key"], turn=turn, prompt=prompt, reply=row["answer"], completed=done)
                fh.write(json.dumps(row, ensure_ascii=False) + "\n"); fh.flush()
                print(f"multi-if {case['key']} t{turn}: done={done} visible@{row['first_visible_s'] and round(row['first_visible_s'],1)}s "
                      f"tok={row['completion_tokens']} think={row['thinking_chars']}ch", flush=True)
                if not done:
                    break
                messages.append({"role": "assistant", "content": row["answer"]})
    with open(args.out / "gsm8k.jsonl", "w") as fh:
        for index, prompt, expected in ib.questions(WORK / "gsm8k-test.jsonl", args.gsm8k):
            row = call(prompt)
            row.update(label=args.label, index=index, expected=expected, got=ib.final_answer(row["answer"]))
            row["passed"] = row["got"] == expected
            fh.write(json.dumps(row, ensure_ascii=False) + "\n"); fh.flush()
            print(f"gsm8k q{index}: pass={row['passed']} total={row['total_s']:.1f}s tok={row['completion_tokens']}", flush=True)


if __name__ == "__main__":
    main()
