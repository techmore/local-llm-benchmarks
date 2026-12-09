#!/usr/bin/env python3
"""Ask Inkling 2 Mini, running locally on the Mac (smol-server, OpenAI-style API), to help build this app.

Modes:
  review  FILE   critique a screen, given its visible text and layout notes (from a screenshot or accessibility dump)
  copy    BRIEF  draft UI copy for a brief
  prompts N      generate N varied test prompts for the chat screen, as JSON lines
  check   FILE   grade chat answers: FILE holds JSON lines {"prompt": ..., "answer": ...}

Every request and reply is appended to helper-log/<mode>.jsonl so the loop can be audited.
"""
import argparse
import json
import pathlib
import time
import urllib.request

HERE = pathlib.Path(__file__).resolve().parent.parent
LOG = HERE / "helper-log"


def ask(url, prompt, effort="low", max_tokens=1500, system=None, temperature=0.2):
    msgs = ([{"role": "system", "content": system}] if system else []) + [{"role": "user", "content": prompt}]
    body = {"messages": msgs, "max_tokens": max_tokens, "temperature": temperature, "reasoning_effort": effort, "stream": False}
    req = urllib.request.Request(url + "/v1/chat/completions", json.dumps(body).encode(), {"Content-Type": "application/json"})
    t0 = time.time()
    with urllib.request.urlopen(req, timeout=1800) as r:
        out = json.load(r)
    msg = out["choices"][0]["message"]
    return msg.get("content") or "", msg.get("reasoning_content") or "", time.time() - t0, out.get("usage", {})


def log(mode, row):
    LOG.mkdir(exist_ok=True)
    with open(LOG / f"{mode}.jsonl", "a") as fh:
        fh.write(json.dumps(row, ensure_ascii=False) + "\n")


REVIEWER = ("You review app screens for a small team. Be concrete and brief. Judge clarity of wording, what a first-time user "
            "would not understand, missing feedback, and layout problems. Never invent features the screen does not have.")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("mode", choices=["review", "copy", "prompts", "check"])
    ap.add_argument("arg")
    ap.add_argument("--url", default="http://127.0.0.1:8098")
    ap.add_argument("--effort", default="low")
    ap.add_argument("--tag", default="")
    a = ap.parse_args()

    if a.mode == "review":
        screen = pathlib.Path(a.arg).read_text()
        prompt = ("Here is one screen of 'Inkling Studio', an app that runs the Inkling 2 Mini language model locally on an "
                  "iPhone 14 Pro and a Mac, for chat, benchmarks, projects and performance tracking.\n\n" + screen +
                  "\n\nList the 5 most useful improvements, most important first. For each: the problem in one sentence, then "
                  "the exact change (with replacement wording where it is about text). No preamble.")
        ans, think, secs, usage = ask(a.url, prompt, a.effort, 2000, REVIEWER)
        log("review", {"tag": a.tag or a.arg, "prompt": prompt, "answer": ans, "seconds": secs, "usage": usage})
        print(ans)
    elif a.mode == "copy":
        prompt = a.arg + "\n\nGive 3 options, each on its own line starting with '- '. No other text."
        ans, think, secs, usage = ask(a.url, prompt, a.effort, 800, temperature=0.7)
        log("copy", {"tag": a.tag, "prompt": prompt, "answer": ans, "seconds": secs})
        print(ans)
    elif a.mode == "prompts":
        n = int(a.arg)
        prompt = (f"Write {n} varied test prompts for a chat app running a small local model. Mix: arithmetic with one clear "
                  "numeric answer, a short factual question, a formatting instruction (e.g. exactly 3 bullet points), a rewrite "
                  "task, and a planning task. Output only JSON lines, one per prompt, like "
                  '{"prompt": "...", "kind": "math|fact|format|rewrite|plan", "expect": "short description of a correct answer"}')
        ans, think, secs, usage = ask(a.url, prompt, a.effort, 2000, temperature=0.8)
        rows = []
        for line in ans.splitlines():
            line = line.strip().rstrip(",")
            if line.startswith("{"):
                try:
                    rows.append(json.loads(line))
                except json.JSONDecodeError:
                    pass
        log("prompts", {"tag": a.tag, "answer": ans, "parsed": len(rows), "seconds": secs})
        for r in rows:
            print(json.dumps(r, ensure_ascii=False))
    else:
        for line in pathlib.Path(a.arg).read_text().splitlines():
            item = json.loads(line)
            prompt = ("Grade this answer from a small local model.\nQuestion: " + item["prompt"] +
                      ("\nWhat a correct answer looks like: " + item["expect"] if item.get("expect") else "") +
                      "\nAnswer: " + item["answer"] +
                      "\n\nReply with PASS or FAIL on the first line, then one sentence why.")
            ans, think, secs, usage = ask(a.url, prompt, a.effort, 1200)
            verdict = "PASS" if ans.strip().upper().startswith("PASS") else "FAIL"
            log("check", {"tag": a.tag, "prompt": item["prompt"], "answer": item["answer"], "verdict": verdict, "why": ans, "seconds": secs})
            print(json.dumps({"verdict": verdict, "prompt": item["prompt"][:80], "why": ans.strip().splitlines()[-1][:200]}, ensure_ascii=False))


if __name__ == "__main__":
    main()
