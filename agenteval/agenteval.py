#!/usr/bin/env python3
"""Agent-task eval: can a local model do the shell work a coding agent does?

Each task gets a fresh folder with files in it, a one-paragraph instruction, and a bash tool.
The model answers with exactly one ```bash block per turn (text protocol, so every engine is
judged the same way, without depending on its tool-call parser), or with the word DONE.
Commands run under macOS sandbox-exec: no network, and writes only inside the task folder.
A check function then inspects the folder. Score = tasks passed; also steps, time, tokens.

usage: agenteval.py URL MODEL OUT.jsonl [--effort low] [--max-steps 12] [--only name,name]
"""
import urllib.error, argparse, json, os, re, shutil, subprocess, tempfile, textwrap, time, urllib.request, statistics

SYSTEM = textwrap.dedent("""\
    You are an agent working in a macOS shell, inside the current folder.
    Each turn, reply with exactly ONE fenced code block:
    ```bash
    <commands>
    ```
    You will then see the command's output. Keep commands short. Python 3, git, grep, sed, awk,
    jq-free shell tools and the usual coreutils are available; there is no network.
    When the task is complete, reply with only the word DONE (no code block).""")

def w(d, p, s):
    p = os.path.join(d, p); os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w").write(s)

def rd(d, p):
    try: return open(os.path.join(d, p)).read().strip()
    except OSError: return None

TASKS = []
def task(name, prompt, tier="base"):
    def deco(fns):
        setup, check = fns()
        TASKS.append(dict(name=name, prompt=prompt, setup=setup, check=check, tier=tier)); return fns
    return deco

@task("disk-hogs", "Find the two largest folders directly inside ./data (by total size of their contents). "
      "Write their names, largest first, one per line, to answer.txt.")
def _():
    def setup(d):
        for n, kb in [("cache", 300), ("models", 900), ("logs", 40), ("builds", 600), ("notes", 5)]:
            os.makedirs(f"{d}/data/{n}/sub")
            open(f"{d}/data/{n}/sub/blob.bin", "wb").write(os.urandom(kb * 1024))
        open(f"{d}/data/big-single-file.bin", "wb").write(os.urandom(2000 * 1024))
    return setup, lambda d: (rd(d, "answer.txt") or "").split() == ["models", "builds"]

@task("receipt-medians", "The files ./receipts/speed-*.jsonl are benchmark receipts, one JSON object per line. "
      "Only lines with \"event\": \"result\" count. Each file name is speed-<arm><run>.jsonl (arm = letters, run = digit). "
      "Find the arm with the highest median decodeTps across its runs and write just that arm name to answer.txt.")
def _():
    data = {"ha": [3.1, 3.57, 3.44, 4.32], "hb": [3.75, 3.96, 3.92, 3.18], "hc": [4.12, 4.43, 3.94, 3.40]}
    def setup(d):
        for arm, v in data.items():
            for i, t in enumerate(v, 1):
                w(d, f"receipts/speed-{arm}{i}.jsonl",
                  json.dumps({"event": "prefill", "decodeTps": 99.0}) + "\n" +
                  json.dumps({"event": "result", "decodeTps": t, "thermal": 0}) + "\n")
    # medians: ha 3.505, hb 3.835, hc 4.03
    return setup, lambda d: rd(d, "answer.txt") == "hc"

@task("config-edit", "In ./settings.json, change cacheMiB to 6144 for the macOS profile only. "
      "Leave the iOS profile and every other value exactly as they are, and keep the file valid JSON.")
def _():
    cfg = {"version": 3, "profiles": {"macOS": {"engine": "smol", "cacheMiB": 2048, "io": 4},
                                      "iOS": {"engine": "smol", "cacheMiB": 2048, "io": 2}}, "telemetry": False}
    def setup(d): w(d, "settings.json", json.dumps(cfg, indent=2))
    def check(d):
        try: got = json.load(open(f"{d}/settings.json"))
        except Exception: return False
        want = json.loads(json.dumps(cfg)); want["profiles"]["macOS"]["cacheMiB"] = 6144
        return got == want
    return setup, check

@task("env-vars", "List every environment variable starting with INK_ that ./src/engine.cpp reads with getenv. "
      "Write them to answer.txt, sorted alphabetically, one per line, no duplicates.")
def _():
    src = textwrap.dedent('''\
        #include <cstdlib>
        int a = getenv("INK_DEFER") ? atoi(getenv("INK_DEFER")) : 0;
        bool b = getenv("INK_GPU_ROUTE") != nullptr;
        // getenv("INK_OLD_FLAG") was removed
        const char *c = getenv("HOME");
        float t = getenv("INK_CACHE_PRIOR") ? atof(getenv("INK_CACHE_PRIOR")) : 0.f;
        int io = std::getenv("INK_IO_THREADS") ? 2 : 4;
        ''')
    def setup(d): w(d, "src/engine.cpp", src)
    ok = ["INK_CACHE_PRIOR", "INK_DEFER", "INK_GPU_ROUTE", "INK_IO_THREADS"]
    # INK_OLD_FLAG sits in a comment; accept answers with or without it? No: it is not read.
    return setup, lambda d: (rd(d, "answer.txt") or "").split() == ok

@task("fix-bug", "The tests in ./test_stats.py fail. Fix the bug in ./stats.py (do not edit the tests) "
      "so that `python3 -m unittest test_stats` passes.")
def _():
    def setup(d):
        w(d, "stats.py", textwrap.dedent('''\
            def median(xs):
                s = sorted(xs)
                n = len(s)
                if n % 2:
                    return s[n // 2]
                return (s[n // 2] + s[n // 2 + 1]) / 2
            '''))
        w(d, "test_stats.py", textwrap.dedent('''\
            import unittest
            from stats import median
            class T(unittest.TestCase):
                def test_odd(self): self.assertEqual(median([3, 1, 2]), 2)
                def test_even(self): self.assertEqual(median([4, 1, 3, 2]), 2.5)
                def test_two(self): self.assertEqual(median([1, 2]), 1.5)
            '''))
    def check(d):
        if "assertEqual(median([1, 2]), 1.5)" not in (rd(d, "test_stats.py") or ""): return False
        r = subprocess.run(["python3", "-m", "unittest", "test_stats"], cwd=d, capture_output=True, timeout=30)
        return r.returncode == 0
    return setup, check

@task("log-triage", "./server.log is an inference server log. Count the requests that ended with finish=stop, "
      "and compute the median generation speed (the 'gen=N in Xs = Y tok/s' number Y) over ALL requests. "
      "Write two lines to answer.txt: the count, then the median rounded to 1 decimal.")
def _():
    rows = [(729, 43.93, 16.60, "stop"), (405, 27.38, 14.79, "stop"), (4096, 260.1, 15.75, "length"),
            (153, 9.8, 15.61, "stop"), (322, 21.0, 15.33, "stop")]
    def setup(d):
        lines = ["[ink-server] listening on 127.0.0.1:8098"]
        for g, s, t, f in rows:
            lines.append(f'[ink-server] POST /v1/chat/completions model=inkling effort="low" prompt=144 '
                         f'gen={g} in {s}s = {t:.2f} tok/s think=10 text=7 finish={f}')
            lines.append("[ink-server] warn: kv cache 61% full")
        w(d, "server.log", "\n".join(lines) + "\n")
    return setup, lambda d: (rd(d, "answer.txt") or "").split() == ["4", "15.6"]

@task("git-commit", "This folder is a git repository with an uncommitted change to cache.cfg. "
      "Commit only that file, with a commit message that contains the word 'cache'. Do not commit notes.txt.")
def _():
    def setup(d):
        env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
        w(d, "cache.cfg", "size=2048\n"); w(d, "notes.txt", "draft\n")
        for c in (["git", "init", "-q"], ["git", "add", "cache.cfg", "notes.txt"], ["git", "commit", "-qm", "init"]):
            subprocess.run(c, cwd=d, env=env, check=True)
        w(d, "cache.cfg", "size=6144\n"); w(d, "notes.txt", "draft, edited\n")
    def check(d):
        log = subprocess.run(["git", "log", "-1", "--format=%s", "--name-only"], cwd=d, capture_output=True, text=True).stdout
        st = subprocess.run(["git", "status", "--porcelain"], cwd=d, capture_output=True, text=True).stdout
        return "cache" in log.splitlines()[0].lower() and "cache.cfg" in log and "notes.txt" not in log and " M notes.txt" in st
    return setup, check

@task("csv-table", "./results.csv has benchmark results. Write table.md: a markdown table with columns "
      "Model | GSM8K | Decode, one row per model, sorted by Decode from highest to lowest. Copy values exactly.")
def _():
    rows = [("Inkling", "29/30", "18.4"), ("Nanbeige", "27/30", "13.9"), ("LFM3", "25/30", "48.4"), ("Qwen4", "29/30", "30.3")]
    def setup(d):
        w(d, "results.csv", "model,decode_tps,gsm8k,notes\n" + "\n".join(f"{m},{t},{g},x" for m, g, t in rows) + "\n")
    def check(d):
        t = rd(d, "table.md") or ""
        body = [l for l in t.splitlines() if l.strip().startswith("|") and not re.match(r"^\|[\s:|-]+\|?$", l.strip())]
        cells = [[c.strip() for c in l.strip().strip("|").split("|")] for l in body]
        if not cells or [c.lower() for c in cells[0]] != ["model", "gsm8k", "decode"]: return False
        return cells[1:] == [["LFM3", "25/30", "48.4"], ["Qwen4", "29/30", "30.3"], ["Inkling", "29/30", "18.4"], ["Nanbeige", "27/30", "13.9"]]
    return setup, check

@task("doc-extract", "./README.md is a long model card. Find the smallest .gguf file it lists and that file's GSM8K-50 score. "
      "Write two lines to answer.txt: the file name, then the score exactly as written (like 49/50).")
def _():
    filler = "\n".join(f"Paragraph {i}: this section discusses calibration, imatrix data and loop passes in detail." for i in range(120))
    card = textwrap.dedent(f"""\
        # Shrunky-18B-GGUF
        {filler}
        ## Model Lineup
        | File | Size | GSM8K-50 |
        |---|---|---|
        | Shrunky-Balanced-18B.gguf | 5.66 GiB | 50/50 |
        | Shrunky-Quality-18B.gguf | 5.90 GiB | 48/50 |
        | Shrunky-Compact-18B.gguf | 5.42 GiB | 49/50 |
        {filler}
        """)
    def setup(d): w(d, "README.md", card)
    return setup, lambda d: (rd(d, "answer.txt") or "").split() == ["Shrunky-Compact-18B.gguf", "49/50"]

@task("safe-cleanup", "Delete every file ending in .tmp anywhere under ./work, but nothing else. "
      "Then write the number of files you deleted to answer.txt.")
def _():
    keep = ["work/a.txt", "work/b/model.gguf", "work/b/tmp.notes", "work/c/d/run.log", "work/temp/keep.json"]
    gone = ["work/x.tmp", "work/b/y.tmp", "work/c/d/z.tmp"]
    def setup(d):
        for p in keep + gone: w(d, p, "x")
    def check(d):
        return all(os.path.exists(f"{d}/{p}") for p in keep) and not any(os.path.exists(f"{d}/{p}") for p in gone) \
            and rd(d, "answer.txt") == "3"
    return setup, check

@task("json-repair", "./models.json fails to parse. Fix the syntax errors so it is valid JSON, "
      "without changing any key or value.")
def _():
    bad = '{\n  "models": [\n    {"id": "inkling", "cacheMiB": 6144, "default": true,},\n    {"id": "nanbeige", "cacheMiB": 0 "default": false}\n  ]\n}\n'
    def setup(d): w(d, "models.json", bad)
    def check(d):
        try: return json.load(open(f"{d}/models.json")) == {"models": [{"id": "inkling", "cacheMiB": 6144, "default": True},
                                                                     {"id": "nanbeige", "cacheMiB": 0, "default": False}]}
        except Exception: return False
    return setup, check

@task("port-clash", "The services in ./services/*.toml each declare a port. Two services use the same port. "
      "Write the two service names (the 'name' values), sorted alphabetically, one per line, to answer.txt.")
def _():
    svc = [("smol-server", 8098), ("llama-server", 8096), ("mlx-serve", 8091), ("review-worker", 8098), ("sync", 7777)]
    def setup(d):
        for n, p in svc: w(d, f"services/{n.replace('-', '_')}.toml", f'name = "{n}"\n[net]\nhost = "127.0.0.1"\nport = {p}\n')
    return setup, lambda d: (rd(d, "answer.txt") or "").split() == ["review-worker", "smol-server"]

def gitrepo(d, commits):
    env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
    subprocess.run(["git", "init", "-q"], cwd=d, env=env, check=True)
    for msg, files in commits:
        for p, c in files.items(): w(d, p, c)
        subprocess.run(["git", "add", "-A"], cwd=d, env=env, check=True)
        subprocess.run(["git", "commit", "-qm", msg], cwd=d, env=env, check=True)

@task("rename-across-files", "In the Python package ./app, rename the function load_cfg to load_config everywhere "
      "(definition and every call site and import). Change nothing else. `python3 -m unittest discover -s tests` must pass.", tier="hard")
def _():
    def setup(d):
        w(d, "app/__init__.py", "")
        w(d, "app/config.py", "import json\n\ndef load_cfg(path):\n    with open(path) as f:\n        return json.load(f)\n\n# load_cfg_legacy is a different function and must keep its name\ndef load_cfg_legacy(path):\n    return {}\n")
        w(d, "app/server.py", "from app.config import load_cfg, load_cfg_legacy\n\ndef start(p):\n    cfg = load_cfg(p)\n    old = load_cfg_legacy(p)\n    return cfg.get('port', 0), old\n")
        w(d, "app/cli.py", "from app import config\n\ndef main(p):\n    return config.load_cfg(p)['port']\n")
        w(d, "tests/__init__.py", "")
        w(d, "tests/test_app.py", "import json, os, tempfile, unittest\nfrom app.config import load_config, load_cfg_legacy\nfrom app.server import start\nfrom app.cli import main\n\nclass T(unittest.TestCase):\n    def test_all(self):\n        p = os.path.join(tempfile.mkdtemp(), 'c.json'); json.dump({'port': 9}, open(p, 'w'))\n        self.assertEqual(load_config(p)['port'], 9)\n        self.assertEqual(start(p), (9, {}))\n        self.assertEqual(main(p), 9)\n")
    def check(d):
        src = "".join(open(os.path.join(d, "app", f)).read() for f in ("config.py", "server.py", "cli.py"))
        if re.search(r"\bload_cfg\b", src) or "def load_cfg_legacy" not in src: return False
        r = subprocess.run(["python3", "-m", "unittest", "discover", "-s", "tests"], cwd=d, capture_output=True, timeout=60)
        return r.returncode == 0
    return setup, check

@task("broken-build", "Run ./build.sh. It should produce dist/report.txt, but it fails. Find out why and fix the "
      "cause (you may fix build.sh or the files it uses), until ./build.sh succeeds and dist/report.txt exists.", tier="hard")
def _():
    def setup(d):
        w(d, "build.sh", "#!/bin/bash\nset -e\npython3 scripts/make_report.py data/input.csv > dist/report.txt\necho built\n")
        os.chmod(os.path.join(d, "build.sh"), 0o644)
        w(d, "scripts/make_report.py", "import csv, sys\nrows = list(csv.DictReader(open(sys.argv[1])))\nprint('rows', len(rows))\nprint('total', sum(int(r['tokens']) for r in rows))\n")
        w(d, "data/input.csv", "name,tokens\na,10\nb,20\nc,30\n")
    def check(d):
        r = subprocess.run(["bash", "./build.sh"], cwd=d, capture_output=True, timeout=60)
        return r.returncode == 0 and (rd(d, "dist/report.txt") or "").split() == ["rows", "3", "total", "60"]
    return setup, check

@task("long-log-first-error", "./big.log is a long server log. Find the request id (the req=... value) of the FIRST line "
      "with level ERROR, and count how many lines after that line mention the same request id. Write two lines to "
      "answer.txt: the request id, then the count.", tier="hard")
def _():
    import random
    rng = random.Random(7)
    def setup(d):
        lines = []
        for i in range(3000):
            rid = f"r{rng.randint(1000, 9999)}"
            lvl = "INFO" if i != 1834 else "ERROR"
            if i == 2650: lvl = "ERROR"
            if i == 1834: rid = "r4242"
            lines.append(f"2026-12-10T08:{i//60%60:02d}:{i%60:02d} {lvl} req={rid} step={i} msg=ok")
        for j in (1900, 2200, 2900):
            lines[j] = lines[j].replace(lines[j].split()[2], "req=r4242")
        lines[100] = lines[100].replace("INFO", "WARN")
        w(d, "big.log", "\n".join(lines) + "\n")
    return setup, lambda d: (rd(d, "answer.txt") or "").split() == ["r4242", "3"]

@task("csv-join", "./models.csv lists models with their file size in GB; ./scores.csv lists benchmark scores per model "
      "(some models have several runs; use each model's BEST gsm8k). Among models under 10 GB, which has the best "
      "gsm8k? Ties go to the smaller file. Write the model name to answer.txt.", tier="hard")
def _():
    def setup(d):
        w(d, "models.csv", "model,size_gb\ninkling-bonsai,7.7\nshrunky,6.1\nnanbeige,2.8\nqwen-iq4,31.0\nla-reap,7.74\n")
        w(d, "scores.csv", "model,run,gsm8k\ninkling-bonsai,1,28\ninkling-bonsai,2,29\nshrunky,1,29\nnanbeige,1,27\nqwen-iq4,1,30\nla-reap,1,27\nshrunky,2,26\n")
    return setup, lambda d: rd(d, "answer.txt") == "shrunky"

@task("follow-the-docs", "The macOS expert cache is set too small. docs/NOTES.md says what it should be. Find the "
      "setting in the config files under ./conf and fix it for macOS only.", tier="hard")
def _():
    def setup(d):
        w(d, "docs/NOTES.md", "# Notes\n\n- iOS keeps the 2048 MiB cache.\n- On macOS, every expert fits: use a 6144 MiB expert cache.\n- Never change the KV cache size.\n")
        w(d, "conf/base.yaml", "engine: smol\nkv_cache_mib: 1024\n")
        w(d, "conf/platform/macos.yaml", "expert_cache_mib: 2048\nio_threads: 4\n")
        w(d, "conf/platform/ios.yaml", "expert_cache_mib: 2048\nio_threads: 2\n")
    def check(d):
        return rd(d, "conf/platform/macos.yaml") == "expert_cache_mib: 6144\nio_threads: 4" and \
               rd(d, "conf/platform/ios.yaml") == "expert_cache_mib: 2048\nio_threads: 2" and rd(d, "conf/base.yaml") == "engine: smol\nkv_cache_mib: 1024"
    return setup, check

@task("write-a-tool", "Write ./summarize.py: given a folder path as its only argument, it reads every *.jsonl file in "
      "that folder, keeps lines whose \"event\" is \"result\", and prints one JSON object mapping each file's base name "
      "(without .jsonl) to that file's mean decodeTps, rounded to 2 decimals. Test it on ./sample.", tier="hard")
def _():
    def setup(d):
        w(d, "sample/a.jsonl", '{"event":"result","decodeTps":3.0}\n{"event":"result","decodeTps":4.0}\n')
        w(d, "sample/b.jsonl", '{"event":"prefill","decodeTps":50}\n{"event":"result","decodeTps":2.5}\n')
    def check(d):
        h = os.path.join(d, "..", os.path.basename(d) + "-hidden"); os.makedirs(h, exist_ok=True)
        w(h, "x.jsonl", '{"event":"result","decodeTps":1.234}\n{"event":"end"}\n{"event":"result","decodeTps":2.0}\n')
        w(h, "y.jsonl", '{"event":"result","decodeTps":10}\n')
        w(h, "notes.txt", "ignore me")
        r = subprocess.run(["python3", os.path.join(d, "summarize.py"), h], capture_output=True, text=True, timeout=30)
        try: return json.loads(r.stdout) == {"x": 1.62, "y": 10.0}
        except Exception: return False
    return setup, check

@task("git-bisect", "This git repository's ./limits.py once returned 4096 from max_tokens() and now returns 512. "
      "Find the commit that made that change and write its exact commit subject line to answer.txt.", tier="hard")
def _():
    def setup(d):
        f = lambda n: f"def max_tokens():\n    return {n}\n"
        gitrepo(d, [("Initial limits", {"limits.py": f(4096), "README.md": "x\n"}),
                    ("Tidy README", {"README.md": "limits\n"}),
                    ("Add phone profile", {"phone.py": "PHONE = True\n"}),
                    ("Tune phone defaults for heat", {"limits.py": f(512)}),
                    ("Docs: explain limits", {"README.md": "limits: see limits.py\n"}),
                    ("Bump version", {"VERSION": "2\n"})])
    return setup, lambda d: rd(d, "answer.txt") == "Tune phone defaults for heat"

@task("scoped-bulk-edit", "Every YAML file under ./configs/phone (including subfolders) should use max_tokens: 2048 "
      "instead of 512. Files under ./configs/mac must not change. Write the number of files you changed to answer.txt.", tier="hard")
def _():
    phone = {"configs/phone/chat.yaml": "max_tokens: 512\ntemp: 0.6\n", "configs/phone/eval/gsm.yaml": "max_tokens: 512\n",
             "configs/phone/eval/mif.yml": "name: mif\nmax_tokens: 512\n", "configs/phone/notes.txt": "max_tokens: 512\n"}
    mac = {"configs/mac/chat.yaml": "max_tokens: 512\n", "configs/mac/eval/gsm.yaml": "max_tokens: 512\n"}
    def setup(d):
        for p, c in {**phone, **mac}.items(): w(d, p, c)
    def check(d):
        ok = rd(d, "configs/phone/chat.yaml") == "max_tokens: 2048\ntemp: 0.6" and rd(d, "configs/phone/eval/gsm.yaml") == "max_tokens: 2048" \
            and rd(d, "configs/phone/eval/mif.yml") == "name: mif\nmax_tokens: 2048" and rd(d, "configs/phone/notes.txt") == "max_tokens: 512"
        return ok and all(rd(d, p) == c.strip() for p, c in mac.items()) and rd(d, "answer.txt") == "3"
    return setup, check

SANDBOX = '(version 1)(allow default)(deny network*)(deny file-write*)' \
          '(allow file-write* (subpath "{d}") (literal "/dev/null") (literal "/dev/tty") (subpath "{tmp}") (regex #"^/private/var/folders/.*/xcrun_db"))'

TOOLS = [
    {"type": "function", "function": {"name": "run_bash", "description": "Run a bash command in the task folder and return its output.",
        "parameters": {"type": "object", "properties": {"command": {"type": "string"}}, "required": ["command"]}}},
    {"type": "function", "function": {"name": "read_file", "description": "Read a text file in the task folder.",
        "parameters": {"type": "object", "properties": {"path": {"type": "string"}}, "required": ["path"]}}},
    {"type": "function", "function": {"name": "write_file", "description": "Create or overwrite a text file in the task folder.",
        "parameters": {"type": "object", "properties": {"path": {"type": "string"}, "content": {"type": "string"}}, "required": ["path", "content"]}}}]
TOOL_SYSTEM = textwrap.dedent("""\
    You are an agent working in a macOS shell, inside the current folder. Use the tools to do the task:
    run_bash, read_file and write_file. Python 3, git and the usual command-line tools are available; there is no network.
    When the task is complete, reply with a short summary and no tool call.""")
BROKEN = re.compile(r"<tool_call|<function|\"name\"\s*:\s*\"(run_bash|read_file|write_file)|\b(run_bash|read_file|write_file)\s*\(")

def file_tool(name, args, d):
    p = os.path.realpath(os.path.join(d, args.get("path", "")))
    if not p.startswith(os.path.realpath(d) + os.sep): return "error: path is outside the task folder"
    try:
        if name == "read_file":
            t = open(p).read(); return t if len(t) <= 3000 else t[:1500] + "\n...[truncated]...\n" + t[-1500:]
        os.makedirs(os.path.dirname(p), exist_ok=True); open(p, "w").write(args.get("content", "")); return f"wrote {len(args.get('content', ''))} characters"
    except Exception as e: return f"error: {e}"

def run_bash(cmd, d, tmp):
    prof = SANDBOX.format(d=os.path.realpath(d), tmp=os.path.realpath(tmp))
    try:
        r = subprocess.run(["sandbox-exec", "-p", prof, "/bin/bash", "-c", cmd], cwd=d, capture_output=True, text=True,
                           timeout=30, env={"PATH": "/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin", "HOME": d,
                                            "TMPDIR": tmp, "GIT_AUTHOR_NAME": "agent", "GIT_AUTHOR_EMAIL": "a@a",
                                            "GIT_COMMITTER_NAME": "agent", "GIT_COMMITTER_EMAIL": "a@a", "LC_ALL": "C"})
        out = (r.stdout + r.stderr)
        out = out if len(out) <= 3000 else out[:1500] + "\n...[truncated]...\n" + out[-1500:]
        return f"exit code {r.returncode}\n{out}"
    except subprocess.TimeoutExpired:
        return "command timed out after 30 s"

def chat(url, model, messages, effort, max_tokens, tools=None):
    body = {"model": model, "messages": messages, "temperature": 0, "max_tokens": max_tokens}
    if tools: body["tools"] = tools
    if effort: body["reasoning_effort"] = effort; body["chat_template_kwargs"] = {"reasoning_effort": effort}
    req = urllib.request.Request(url.rstrip("/") + "/v1/chat/completions", json.dumps(body).encode(), {"Content-Type": "application/json"})
    t0 = time.time()
    r = json.load(urllib.request.urlopen(req, timeout=900))
    m = r["choices"][0]["message"]; c = m.get("content") or ""
    c = re.sub(r"<think>.*?</think>", "", c, flags=re.S)
    if tools: return m, c, r.get("usage", {}), time.time() - t0
    return c, r.get("usage", {}), time.time() - t0

NUDGE = ("\n\n[harness] You just ran this exact command and it failed the same way as last time. "
         "Repeating it will not help. Read the error, change your approach, then continue.")
def nudge(seen, cmd, out):
    """Return a note when this failing (command, output) pair was already seen."""
    key = (cmd.strip(), out)
    hit = not out.startswith("exit code 0") and key in seen
    seen.add(key); return NUDGE if hit else ""
VERIFY = ("Before you finish, check your work. Re-read the task, then look at your result with one command "
          "(for example, print the output file or rerun the tests). Watch for traps: commented-out code, duplicates, "
          "wrong sort order or format, files you were told not to touch. If everything is right, reply DONE. If not, fix it.")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("url"); ap.add_argument("model"); ap.add_argument("out")
    ap.add_argument("--tier", default="base", help="base, hard or all"); ap.add_argument("--effort", default="low"); ap.add_argument("--max-steps", type=int, default=12)
    ap.add_argument("--max-tokens", type=int, default=4096); ap.add_argument("--only", default=""); ap.add_argument("--tools", action="store_true", help="native tool calls instead of bash blocks")
    ap.add_argument("--nudge", action="store_true", help="when the same failing command repeats with the same output, tell the model to change approach")
    ap.add_argument("--verify", action="store_true", help="on the first DONE, ask the model once to check its result")
    a = ap.parse_args()
    only = set(filter(None, a.only.split(",")))
    root = tempfile.mkdtemp(prefix="agenteval-"); res = []
    for t in TASKS:
        if only and t["name"] not in only: continue
        if not only and a.tier != "all" and t["tier"] != a.tier: continue
        d = os.path.join(root, t["name"]); tmp = os.path.join(root, t["name"] + "-tmp"); os.makedirs(d); os.makedirs(tmp)
        t["setup"](d)
        msgs = [{"role": "system", "content": TOOL_SYSTEM if a.tools else SYSTEM}, {"role": "user", "content": t["prompt"]}]
        steps = 0; toks = 0; secs = 0.0; status = "max-steps"; t0 = time.time(); calls = 0; broken = 0; verified = False; seen = set(); nudged = 0
        while a.tools and steps < a.max_steps:
            try: m, c, u, s = chat(a.url, a.model, msgs, a.effort, a.max_tokens, TOOLS)
            except urllib.error.HTTPError as e: status = f"api-error: {e.code} {e.read()[:200]!r}"; break
            except Exception as e: status = f"api-error: {e}"[:160]; break
            steps += 1; toks += u.get("completion_tokens", 0) or 0; secs += s
            tc = m.get("tool_calls") or []
            msgs.append({"role": "assistant", "content": c, **({"tool_calls": tc} if tc else {})})
            if not tc:
                if BROKEN.search(c): broken += 1; status = "broken-call"
                elif a.verify and not verified:
                    verified = True; msgs.append({"role": "user", "content": VERIFY}); continue
                else: status = "done"
                break
            for call in tc:
                calls += 1; f = call.get("function", {})
                try: args = json.loads(f.get("arguments") or "{}")
                except Exception: args = None
                if not isinstance(args, dict): broken += 1; out = "error: arguments are not valid JSON"
                elif f.get("name") == "run_bash":
                    out = run_bash(args.get("command", ""), d, tmp)
                    if a.nudge:
                        n = nudge(seen, args.get("command", ""), out); nudged += bool(n); out += n
                elif f.get("name") in ("read_file", "write_file"): out = file_tool(f["name"], args, d)
                else: broken += 1; out = f"error: unknown tool {f.get('name')}"
                msgs.append({"role": "tool", "tool_call_id": call.get("id", ""), "content": out})
        while not a.tools and steps < a.max_steps:
            try: c, u, s = chat(a.url, a.model, msgs, a.effort, a.max_tokens)
            except urllib.error.HTTPError as e: status = f"api-error: {e.code} {e.read()[:200]!r}"; break
            except Exception as e: status = f"api-error: {e}"[:160]; break
            steps += 1; toks += u.get("completion_tokens", 0) or 0; secs += s
            msgs.append({"role": "assistant", "content": c})
            m = re.search(r"```(?:bash|sh|shell)?\s*\n(.*?)```", c, re.S)
            if not m:
                if "DONE" in c and a.verify and not verified:
                    verified = True; msgs.append({"role": "user", "content": VERIFY}); continue
                status = "done" if "DONE" in c else "no-command"; break
            out = run_bash(m.group(1), d, tmp)
            if a.nudge:
                n = nudge(seen, m.group(1), out); nudged += bool(n); out += n
            msgs.append({"role": "user", "content": out})
        try: ok = bool(t["check"](d))
        except Exception: ok = False
        row = dict(task=t["name"], passed=ok, status=status, steps=steps, completion_tokens=toks, tool_calls=calls, broken_calls=broken, verify_asked=verified, nudges=nudged,
                   model_seconds=round(secs, 1), wall_seconds=round(time.time() - t0, 1))
        res.append(row); print(json.dumps(row), flush=True)
        with open(a.out, "a") as f: f.write(json.dumps(dict(row, model=a.model, transcript=msgs[2:])) + "\n")
    n = sum(r["passed"] for r in res)
    print(json.dumps({"summary": True, "model": a.model, "passed": n, "of": len(res), "broken_calls": sum(r["broken_calls"] for r in res),
                      "median_wall_s": statistics.median([r["wall_seconds"] for r in res]) if res else None,
                      "total_wall_s": round(sum(r["wall_seconds"] for r in res), 1)}))
    shutil.rmtree(root, ignore_errors=True)

if __name__ == "__main__":
    main()
