#!/usr/bin/env python3
"""Inkling 2 Mini as the developer: one small task at a time, applied, built, and fed back its own errors.

Usage: inkling_worker.py TASKS.jsonl [--only ID] [--tries 4]
A task line: {"id": "A1a", "brief": "...", "show": ["App/Models.swift:1-60", ...], "edit": ["App/Models.swift"], "check": "mac"}
  show  files (optionally with a line range) given to Inkling as context
  edit  files Inkling may change; a file that does not exist yet may be created
  check "mac" (xcodebuild macOS), "ios", "both" or "none"
Inkling answers with SEARCH/REPLACE blocks. The harness applies them; on a failed match or a build error it sends
the error and the current code back, up to --tries times. A task that still fails is reverted. Every attempt is
logged to helper-log/worker.jsonl: pass/fail, attempts, tokens, seconds, and lines Inkling added.
"""
import argparse, difflib, json, pathlib, re, subprocess, time, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
LOG = ROOT / "helper-log" / "worker.jsonl"
DD = "/private/tmp/claude-501/s/327284030587/scratchpad"
SYSTEM = (
    "You are a careful Swift and Objective-C++ developer working on Inkling Studio, a SwiftUI app for iOS 18 and macOS 15. "
    "Make the smallest change that does the task. Keep existing code and style. Swift 5 language mode.\n"
    "Answer ONLY with edit blocks, no explanations. Each block:\n"
    "FILE: <path>\n<<<<<<< SEARCH\n<exact lines copied from the file>\n=======\n<new lines>\n>>>>>>> REPLACE\n"
    "SEARCH must match the file exactly, including indentation, and be short but unique (3-10 lines). "
    "To create a new file, use an empty SEARCH section. Several blocks are allowed.")
BLOCK = re.compile(r"(?:FILE:\s*(\S+)\s*\n)?<<<<<<< SEARCH\n(.*?)\n?=======\n(.*?)\n?>>>>>>> REPLACE", re.S)


# Inkling's chat tags (<|end_message|> etc.) inside code would be read as real control tokens by the server,
# so they travel as ⟨|...|⟩ and are turned back on the way in.
ESC = lambda t: t.replace("<|", "⟨|").replace("|>", "|⟩")
UNESC = lambda t: t.replace("⟨|", "<|").replace("|⟩", "|>")


def ask(url, messages, max_tokens, effort="low"):
    messages = [{**m, "content": ESC(m["content"])} for m in messages]
    body = {"messages": messages, "max_tokens": max_tokens, "temperature": 0, "reasoning_effort": effort, "stream": False}
    req = urllib.request.Request(url + "/v1/chat/completions", json.dumps(body).encode(), {"Content-Type": "application/json"})
    t0 = time.time()
    with urllib.request.urlopen(req, timeout=3600) as r:
        out = json.load(r)
    return UNESC(out["choices"][0]["message"].get("content") or ""), out.get("usage", {}), time.time() - t0


def show(spec):
    path, _, rng = spec.partition(":")
    p = ROOT / path
    if not p.exists():
        return f"=== {path} (does not exist yet) ===\n"
    lines = p.read_text().splitlines()
    a, b = (map(int, rng.split("-")) if rng else (1, len(lines)))
    body = "\n".join(lines[a - 1:b])
    return f"=== {path} (lines {a}-{min(b, len(lines))}) ===\n{body}\n"


def apply(text, allowed):
    blocks = BLOCK.findall(text)
    if not blocks:
        return "No edit blocks found. Use the FILE / SEARCH / REPLACE format exactly."
    last = allowed[0]
    for path, search, replace in blocks:
        path = last = path or last   # a block without a FILE line edits the previous block's file
        if path not in allowed:
            return f"You may only edit: {', '.join(allowed)} (you wrote {path})."
        p = ROOT / path
        if not search.strip():
            if p.exists() and p.read_text().strip():
                return f"{path} already exists; use a SEARCH block to change it."
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(replace.rstrip() + "\n")
            continue
        src = p.read_text() if p.exists() else ""
        n = src.count(search)
        if n != 1:
            return f"SEARCH block for {path} matched {n} times (must be exactly once):\n{search[:400]}"
        p.write_text(src.replace(search, replace, 1))
    return None


def build(check):
    targets = {"mac": ["macOS"], "ios": ["iOS"], "both": ["macOS", "iOS"]}.get(check, [])
    subprocess.run(["xcodegen", "generate", "--quiet"], cwd=ROOT, capture_output=True)
    for t in targets:
        cmd = ["xcodebuild", "-project", "InklingStudio.xcodeproj", "-scheme", f"InklingStudio-{t}", "-configuration", "Release",
               "-derivedDataPath", f"{DD}/dd-{'mac' if t == 'macOS' else 'ios'}", "build"]
        if t == "iOS":
            cmd += ["-sdk", "iphoneos", "-allowProvisioningUpdates"]
        run = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True)
        out = run.stdout + run.stderr   # xcodebuild prints some compiler errors on stderr
        if "BUILD SUCCEEDED" not in out:
            errs = sorted({l.replace(str(ROOT) + "/", "") for l in out.splitlines() if ": error:" in l})
            return f"{t} build failed:\n" + "\n".join(errs[:12])
    return None


def git(*a):
    return subprocess.run(["git", *a], cwd=ROOT, capture_output=True, text=True).stdout


def run(task, url, tries):
    snapshot = {f: (ROOT / f).read_text() if (ROOT / f).exists() else None for f in task["edit"]}
    context = "".join(show(s) for s in task["show"])
    messages = [{"role": "system", "content": SYSTEM},
                {"role": "user", "content": f"Task {task['id']}: {task['brief']}\n\nFiles you may edit: {', '.join(task['edit'])}\n\n{context}"}]
    tokens, secs, attempts, error = 0, 0.0, 0, None
    for attempts in range(1, tries + 1):
        answer, usage, s = ask(url, messages, task.get("max_tokens", 3000), task.get("effort", "low"))
        tokens += usage.get("total_tokens", 0); secs += s
        raw = ROOT / "helper-log" / "raw" / f"{task['id']}-{attempts}.txt"
        raw.parent.mkdir(exist_ok=True); raw.write_text(answer)
        error = apply(answer, task["edit"]) or build(task.get("check", "mac"))
        print(f"  {task['id']} attempt {attempts}: {'ok' if not error else error.splitlines()[0]}", flush=True)
        if not error:
            break
        for f, txt in snapshot.items():   # restart each attempt from the original files, with the error as feedback
            if txt is None: (ROOT / f).unlink(missing_ok=True)
            else: (ROOT / f).write_text(txt)
        messages += [{"role": "assistant", "content": answer},
                     {"role": "user", "content": f"That did not work:\n{error}\n\nThe files are back to their original state "
                      "(shown in my first message). Send corrected edit blocks for the whole task."}]
    added = 0
    if not error:
        for f, txt in snapshot.items():   # lines Inkling added in this task, measured against the file before it
            after = (ROOT / f).read_text().splitlines() if (ROOT / f).exists() else []
            diff = difflib.ndiff((txt or "").splitlines(), after)
            added += sum(1 for d in diff if d.startswith("+ ") and d[2:].strip())
    else:
        for f, txt in snapshot.items():
            if txt is None: (ROOT / f).unlink(missing_ok=True)
            else: (ROOT / f).write_text(txt)
    row = {"id": task["id"], "pass": not error, "attempts": attempts, "tokens": tokens, "seconds": round(secs),
           "inkling_lines_added": added, "last_error": error, "brief": task["brief"], "at": time.strftime("%Y-%m-%d %H:%M")}
    with open(LOG, "a") as fh:
        fh.write(json.dumps(row, ensure_ascii=False) + "\n")
    return row


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("tasks"); ap.add_argument("--only"); ap.add_argument("--tries", type=int, default=4)
    ap.add_argument("--url", default="http://127.0.0.1:8098")
    a = ap.parse_args()
    for line in pathlib.Path(a.tasks).read_text().splitlines():
        if not line.strip(): continue
        t = json.loads(line)
        if a.only and t["id"] != a.only: continue
        r = run(t, a.url, a.tries)
        print(json.dumps({k: r[k] for k in ("id", "pass", "attempts", "tokens", "seconds", "inkling_lines_added")}), flush=True)


if __name__ == "__main__":
    main()
