"""Build an offline benchmark dashboard from the append-only public experiment log."""
import json
import math
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent
METRICS = {"first":"First text (s)", "prefill":"Prefill (tok/s)", "decode":"Decode (tok/s)",
           "prefill_s":"Prefill time (s)", "fresh_tokens":"Prompt tokens processed", "generated_tokens":"Generated tokens",
           "load":"Model load (s)", "memory":"Peak footprint (GiB)", "strict":"Strict accuracy (%)",
           "instruction_strict":"Instruction checks passed (%)", "completion":"Completion (%)",
           "completed_per_min":"Completed replies per minute", "correct_per_min":"Strictly correct replies per minute",
           "cooling_s":"Estimated between-turn cooling wait (s)",
           "content":"Content accuracy (%)", "hit":"Cache hits (%)", "reads":"Expert reads (GiB)"}

def build():
    events = [json.loads(s) for s in (ROOT/"progress.jsonl").read_text().splitlines() if s.strip()]
    for event in events:
        if datetime.fromisoformat(event["published_at"]).utcoffset() is None:
            raise ValueError("Timestamp needs a timezone")
        for key in ("report","raw"):
            path = (ROOT/event[key]).resolve()
            if not path.is_relative_to(ROOT) or not path.is_file():
                raise ValueError(f"Missing local evidence: {event[key]}")
        for row in event["series"]:
            if not isinstance(row["n"],int) or row["n"] < 1:
                raise ValueError("A measured observation requires a sample count")
            for metric,value in row["metrics"].items():
                if metric not in METRICS or not math.isfinite(value) or value < 0:
                    raise ValueError(f"Invalid {metric} observation")
    events.sort(key=lambda e:datetime.fromisoformat(e["published_at"]))
    embedded = json.dumps({"events":events,"metrics":METRICS},ensure_ascii=False).replace("<","\\u003c")
    (ROOT/"docs/index.html").write_text((ROOT/"dashboard.template.html").read_text().replace("DATA_PLACEHOLDER",embedded))
if __name__ == "__main__":
    build()
