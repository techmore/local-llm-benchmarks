#!/usr/bin/env python3
"""Run the agent-eval tasks through Hermes Agent (one-shot, --safe-mode, --yolo) against a local
OpenAI-compatible server, then score each folder with the same checks as agenteval.py.
Hermes runs under sandbox-exec: network only to localhost, writes only to the task folder and its own temp home.
usage: hermes_eval.py URL MODEL OUT.jsonl [--tier all] [--only a,b]"""
import argparse, importlib.util, json, os, shutil, statistics, subprocess, tempfile, time
HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("ae", os.path.join(HERE, "agenteval.py")); ae = importlib.util.module_from_spec(spec); spec.loader.exec_module(ae)
HERMES = os.path.expanduser("~/Documents/Codex/2026-12-08/are-x20/work/engines/hermes-agent/.venv/bin/hermes")
PROFILE = """(version 1)(allow default)(deny network*)(allow network* (remote ip "localhost:*"))(allow network* (local ip "localhost:*"))(allow network* (local unix-socket))(allow network-outbound (remote ip "*:8102"))(allow network* (remote unix-socket))
(deny file-write*)(allow file-write* (subpath "{d}") (subpath "{tmp}") (literal "/dev/null") (literal "/dev/tty") (regex #"^/private/var/folders/"))"""
def main():
    ap = argparse.ArgumentParser(); ap.add_argument("url"); ap.add_argument("model"); ap.add_argument("out")
    ap.add_argument("--tier", default="all"); ap.add_argument("--only", default=""); ap.add_argument("--timeout", type=int, default=900)
    a = ap.parse_args(); only = set(filter(None, a.only.split(","))); root = tempfile.mkdtemp(prefix="he-", dir="/private/tmp"); res = []
    for t in ae.TASKS:
        if only and t["name"] not in only: continue
        if not only and a.tier != "all" and t["tier"] != a.tier: continue
        d = os.path.join(root, t["name"]); tmp = os.path.join(root, t["name"] + "-tmp"); os.makedirs(d); os.makedirs(tmp)
        t["setup"](d)
        prompt = t["prompt"] + "\n\nWork only inside the current folder. When the task is complete, stop."
        env = {"PATH": "/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin", "HOME": tmp, "HERMES_HOME": os.path.join(tmp, "hermes"),
               "TMPDIR": tmp, "LC_ALL": "C", "GIT_AUTHOR_NAME": "agent", "GIT_AUTHOR_EMAIL": "a@a", "GIT_COMMITTER_NAME": "agent", "GIT_COMMITTER_EMAIL": "a@a"}
        cmd = ["sandbox-exec", "-p", PROFILE.format(d=os.path.realpath(d), tmp=os.path.realpath(tmp)), HERMES, "chat", "-q", prompt,
               "--provider", "custom", "--base-url", a.url.rstrip("/") + "/v1", "--api-key", "local", "-m", a.model,
               "--safe-mode", "--yolo", "--format", "stream-json"]
        t0 = time.time(); status = "done"
        try: r = subprocess.run(cmd, cwd=d, env=env, capture_output=True, text=True, timeout=a.timeout); out = r.stdout; err = r.stderr[-2000:]
        except subprocess.TimeoutExpired as e: status = "timeout"; out = (e.stdout or b"").decode(errors="replace") if isinstance(e.stdout, bytes) else (e.stdout or ""); err = ""
        events = [json.loads(l) for l in out.splitlines() if l.startswith("{")]
        try: ok = bool(t["check"](d))
        except Exception: ok = False
        row = dict(task=t["name"], passed=ok, status=status, events=len(events), wall_seconds=round(time.time() - t0, 1))
        res.append(row); print(json.dumps(row), flush=True)
        with open(a.out, "a") as f: f.write(json.dumps(dict(row, model=a.model, stdout_tail=out[-4000:], stderr_tail=err)) + "\n")
    n = sum(r["passed"] for r in res)
    print(json.dumps({"summary": True, "harness": "hermes", "model": a.model, "passed": n, "of": len(res),
                      "median_wall_s": statistics.median([r["wall_seconds"] for r in res]) if res else None,
                      "total_wall_s": round(sum(r["wall_seconds"] for r in res), 1)}))
    shutil.rmtree(root, ignore_errors=True)
if __name__ == "__main__": main()
