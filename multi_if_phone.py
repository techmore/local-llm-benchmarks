"""Prepare a pinned English Multi-IF slice and score recorded iPhone replies."""
import argparse
import csv
import hashlib
import json
import sys
from pathlib import Path

HASHES = {
    "multiIF.csv": "6c588af031fe67b17c535b9ba0ccc14a1b9d77b4faf88c294f83aaa5a3000018",
    "metrics.py": "3aa15edc8e5f6d2f92abe0ec7ae12e9568ed6aadd1f82efc7805808fef76dc2b",
    "ifeval.py": "61a56d4510a0b8cbacc511d50d4707d20ff72e521d02e29a2898dec69a5507b2",
}

def select(directory):
    with (directory / "multiIF.csv").open(encoding="utf-8", newline="") as stream:
        english = [r for r in csv.DictReader(stream) if r["language"] == "English"]
    return sorted(english, key=lambda r: hashlib.sha256(("a16-qwen4-v1/"+r["key"]).encode()).digest())[:3]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="pinned CSV, metrics.py and ifeval.py")
    parser.add_argument("--replies", type=Path, help="JSONL rows with key, turn (1–3), reply, completed (boolean)")
    args = parser.parse_args()
    for name, expected in HASHES.items():
        if hashlib.sha256((args.directory/name).read_bytes()).hexdigest() != expected:
            parser.error("Source hash mismatch for "+name)
    rows = select(args.directory)
    if args.replies is None:
        for row in rows:
            prompts = [json.loads(row[f"turn_{i}_prompt"])["content"] for i in (1,2,3)]
            print(json.dumps(dict(key=row["key"], prompts=prompts), ensure_ascii=False))
        return
    sys.path.insert(0, str(args.directory.resolve()))
    from langdetect import DetectorFactory
    from metrics import gen_acc_strict
    DetectorFactory.seed = 0
    replies = {}
    valid = {(r["key"], turn) for r in rows for turn in (1,2,3)}
    for raw in args.replies.read_text().splitlines():
        r = json.loads(raw)
        key = (r["key"], r["turn"])
        if key not in valid or key in replies or type(r["completed"]) is not bool or not isinstance(r["reply"],str):
            parser.error("Unknown, duplicate or invalid reply")
        replies[key] = r
    completed = passed = 0
    for row in rows:
        uninterrupted = True
        for turn in (1,2,3):
            r = replies.get((row["key"],turn))
            arrived = r is not None and r["completed"]
            if arrived and not uninterrupted:
                parser.error("A later completed turn follows an interrupted conversation")
            uninterrupted = uninterrupted and arrived
            checks = None
            if arrived:
                instr = json.loads(row[f"turn_{turn}_instruction_id_list"])
                params = [json.loads(x) for x in json.loads(row[f"turn_{turn}_kwargs"])]
                checks = gen_acc_strict(dict(response=r["reply"],instruction_id_list=instr,kwargs=params))["follow_instruction_list"]
                passed += int(all(checks))
                completed += 1
            print(json.dumps(dict(key=row["key"],turn=turn,completed=arrived,strict_checks=checks)))
    print(json.dumps(dict(planned=9,completed=completed,strict_passed=passed)))

if __name__ == "__main__":
    main()
