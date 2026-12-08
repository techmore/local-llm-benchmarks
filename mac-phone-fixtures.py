"""Run the six prespecified iPhone capability fixtures against the Mac Qwen 4 server."""
import argparse
import hashlib
import json
import re
import time
from urllib.request import Request, urlopen

from capability_suite import fixtures, score

SYSTEM = ("You are running entirely on this iPhone through the TensorFold engine. "
          "You work offline and need no internet connection. The app reads your answers aloud when the user asks by voice.")


def content_score(answer, expected):
    regex = r"\[[^\n\[\]]*\]" if isinstance(expected, list) else r"(?<![\w.])-?\d+(?!\w|\.\d)"
    candidates = re.findall(regex, answer)
    return score(answer, expected) or len(candidates) == 1 and score(candidates[0], expected)


def post(base, path, data):
    req = Request(base + path, json.dumps(data).encode(), {"Content-Type": "application/json"})
    with urlopen(req, timeout=180) as response:
        return json.load(response)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", default="http://127.0.0.1:8197")
    args = parser.parse_args()
    for seed, subset in [(17, list(fixtures(17))), (29, list(fixtures(29))[:2])]:
        for case, prompt, expected in subset:
            messages = [{"role":"system","content":SYSTEM}, {"role":"user","content":prompt}]
            template = post(args.base, "/apply-template", {
                "messages":messages, "chat_template_kwargs":{"enable_thinking":False}, "reasoning_effort":"off",
            })["prompt"]
            assert "<think></think>" in template and SYSTEM in template and prompt in template
            started = time.monotonic()
            result = post(args.base, "/completion", {
                "prompt":template, "cache_prompt":False, "temperature":0, "n_predict":48, "seed":42,
            })
            answer = result["content"]
            timing = result["timings"]
            print(json.dumps({"seed":seed, "case":case, "prompt":prompt, "expected":expected, "reply":answer,
                              "exact":score(answer,expected), "recognized":content_score(answer,expected),
                              "prompt_tokens":timing["prompt_n"], "generated_tokens":timing["predicted_n"],
                              "template_sha256":hashlib.sha256(template.encode()).hexdigest(),
                              "stop_type":result.get("stop_type"), "elapsed_seconds":round(time.monotonic()-started,3)}),flush=True)


if __name__ == "__main__":
    main()
