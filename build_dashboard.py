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
           "wait_inclusive_first_s":"First text including wait (s)", "ready_to_submit_s":"Wait before submission (s)",
           "content":"Content accuracy (%)", "hit":"Cache hits (%)", "reads":"Expert reads (GiB)",
           "prefill_tps":"Prefill (tok/s)", "decode_tps":"Decode (tok/s)", "visible_tokens":"Visible tokens",
           "hit_1GiB":"1 GiB cache hits (%)", "hit_2GiB":"2 GiB cache hits (%)", "hit_3GiB":"3 GiB cache hits (%)"}

def prefix_arm(arm):
    stages = {}
    for row in arm["stages"]:
        turn = row["turn"]
        if type(turn) != int or not 1 <= turn <= 4 or turn in stages:
            raise ValueError("Invalid prefix-trial stage")
        measured = row.get("prefillSeconds") if row.get("answered") is True else None
        if measured is not None and (type(measured) not in (int, float) or not math.isfinite(measured) or measured < 0):
            raise ValueError("Invalid prefix-trial prefill time")
        stages[turn] = {"seconds": measured, "answered": row.get("answered") is True, "verdict": row.get("verdict")}
    return {"clean": arm.get("clean"), "stages": stages}


def prefix_trial(root):
    """Embed only iPhone prefill measurements and the matching thermal decisions."""
    path = root / "iphone14-system-prefix.json"
    if not path.is_file():
        return None
    trial = json.loads(path.read_text())
    if trial["device"] != "iPhone 14 Pro":
        raise ValueError("Unexpected prefix-trial device")
    arms = {}
    for name, arm in trial["arms"].items():
        if name not in ("control", "snapshot"):
            raise ValueError("Unexpected prefix-trial arm")
        arms[name] = prefix_arm(arm)
    return {"status": trial["status"], "reason": trial.get("stop_reason"), "arms": arms}


def prefix_plus_trial(root):
    path = root / "iphone14-prefix-plus.json"
    if not path.is_file():
        return None
    candidate = json.loads(path.read_text())
    if candidate["device"] != "iPhone 14 Pro" or candidate["reference"] != "iphone14-system-prefix-followup.json":
        raise ValueError("Unexpected prefix-plus device or comparison reference")
    reference = json.loads((root / candidate["reference"]).read_text())
    arm = prefix_arm(candidate["arm"])
    for match in candidate["comparison"]:
        stage = arm["stages"].get(match["turn"])
        if stage is None or stage["seconds"] is None or type(match["sampled_ids_equal"]) is not bool:
            raise ValueError("Invalid prefix-plus parity comparison")
        stage["ids_equal"] = match["sampled_ids_equal"]
    return {"status": candidate["status"], "reason": candidate.get("stop_reason"),
            "arms": {"snapshot": prefix_arm(reference["arm"]), "plus": arm}}



def paced_trial(root):
    path = root / "iphone14-paced-prefix.json"
    if not path.is_file():
        return None
    result = json.loads(path.read_text())
    if result["device"] != "iPhone 14 Pro" or result["reference"] != "iphone14-system-prefix-followup.json":
        raise ValueError("Unexpected paced-trial device or reference")
    return {"arm": prefix_arm(result["arm"]), "comparison": result["comparison"],
            "reference_wall": result["reference_wall"], "candidate_wall": result["candidate_wall"],
            "decision": result["decision"]}


def build():
    events = [json.loads(s) for s in (ROOT/"progress.jsonl").read_text().splitlines() if s.strip()]
    events = [event for event in events if set(event) != {"time", "event", "summary"}]
    for event in events:
        if datetime.fromisoformat(event["published_at"]).utcoffset() is None:
            raise ValueError("Timestamp needs a timezone")
        for key in ("report","raw"):
            path = (ROOT/event[key]).resolve()
            if not path.is_relative_to(ROOT) or not path.is_file():
                raise ValueError(f"Missing local evidence: {event[key]}")
        if "quality_pilot" in event:
            pilot = event["quality_pilot"]
            counts = [pilot[k] for k in ("strict_passed", "completed", "planned")]
            if not all(type(n) is int for n in counts) or not 0 <= counts[0] <= counts[1] <= counts[2] == 9:
                raise ValueError("Invalid nine-turn quality pilot counts")
            if pilot.get("stop_reason") is not None and not isinstance(pilot["stop_reason"], str):
                raise ValueError("Pilot stop reason must be text")
        for row in event["series"]:
            if not isinstance(row["n"],int) or row["n"] < 1:
                raise ValueError("A measured observation requires a sample count")
            for metric,value in row["metrics"].items():
                if metric not in METRICS or not math.isfinite(value) or value < 0:
                    raise ValueError(f"Invalid {metric} observation")
    events.sort(key=lambda e:datetime.fromisoformat(e["published_at"]))
    embedded = json.dumps({"events":events,"metrics":METRICS,"prefixTrial":prefix_trial(ROOT),"prefixPlus":prefix_plus_trial(ROOT),"pacedTrial":paced_trial(ROOT)},ensure_ascii=False).replace("<","\\u003c")
    (ROOT/"docs/index.html").write_text((ROOT/"dashboard.template.html").read_text().replace("DATA_PLACEHOLDER",embedded))
if __name__ == "__main__":
    build()
