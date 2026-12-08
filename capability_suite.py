"""Small reproducible capability checks for Qwen 4. Uses synthetic inputs only."""
import argparse
import json
import random
import time
from urllib.request import Request, urlopen


def fixtures(seed):
    rng = random.Random(seed)
    start = rng.randint(20, 80)
    spent = rng.randint(2, 9)
    price = rng.randint(3, 7)
    deposit = rng.randint(10, 19)
    yield "arithmetic", (f"A till has {start} credits. A clerk pays for {spent} items at {price} credits each, "
                         f"then deposits {deposit} credits. Return only the final integer."), start - spent * price + deposit
    labels = rng.sample(["ash", "elm", "fir", "oak", "yew", "pine"], 4)
    a, b, c, d = labels
    yield "ordering", (f"Order these four jobs. {d} follows {c}. {a} precedes {b}. {b} precedes {c}. "
                       "Return only a JSON array of the job names from first to last."), labels
    records = [(name, rng.randint(1, 8)) for name in labels]
    pivot = rng.randint(3, 6)
    yield "structured_filter", (f"Records {json.dumps(records)}. Select quantities strictly above {pivot}. "
                                "Return only a JSON array of the qualifying names sorted alphabetically."), sorted(
                                    name for name, qty in records if qty > pivot)
    nums = rng.sample(range(2, 12), 5)
    yield "code_trace", ("What does this Python print? Return only the integer.\n"
                         f"s = 1\nfor n in {nums}:\n    s = (s + n) * 2 if n % 2 else s - n\nprint(s)"), trace(nums)


def trace(nums):
    s = 1
    for n in nums:
        s = (s + n) * 2 if n % 2 else s - n
    return s


def score(reply, expected):
    try:
        result = json.loads(reply.strip())
    except ValueError:
        return False
    return type(result) is type(expected) and result == expected


def ask(messages, endpoint, schema=None):
    payload = {"model": "qwen4-35b-a3b", "messages": messages, "temperature": 0,
               "seed": 42, "max_tokens": 96, "cache_prompt": False,
               "chat_template_kwargs": {"enable_thinking": False}}
    if schema is not None:
        payload["response_format"] = {"type": "json_schema", "json_schema": {"name": "answer", "schema": schema}}
    request = Request(endpoint + "/v1/chat/completions", data=json.dumps(payload).encode(),
                      headers={"Content-Type": "application/json"})
    with urlopen(request, timeout=300) as response:
        return json.load(response)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", default="http://127.0.0.1:8194")
    parser.add_argument("--seeds", nargs="+", type=int, default=[17, 29, 43])
    parser.add_argument("--turns", type=int, default=24)
    parser.add_argument("--constrain-format", action="store_true", help="Constrain output to an integer or array of strings, without supplying the answer")
    args = parser.parse_args()

    def run(case, prompt, expected, metadata, history):
        history.append({"role": "user", "content": prompt})
        start = time.monotonic()
        schema = {"type": "integer"} if isinstance(expected, int) else {"type": "array", "items": {"type": "string"}}
        result = ask(history, args.url, schema if args.constrain_format else None)
        reply = result["choices"][0]["message"]["content"]
        history.append({"role": "assistant", "content": reply})
        print(json.dumps({"case": case, "constrained": args.constrain_format, **metadata, "prompt": prompt, "expected": expected, "answer": reply,
                          "passed": score(reply, expected), "seconds": round(time.monotonic()-start, 3),
                          "usage": result.get("usage"), "timings": result.get("timings")}), flush=True)

    for seed in args.seeds:
        for case, prompt, expected in fixtures(seed):
            run(case, prompt, expected, {"seed": seed}, [])
    rng = random.Random(813)
    balances = {"amber": 30, "cobalt": 50, "jade": 70}
    history = []
    for index in range(args.turns):
        source, dest = rng.sample(list(balances), 2)
        amount = rng.randint(1, min(7, balances[source]))
        prompt = ("Keep the balances of three accounts across turns. Initial balances are " +
                  json.dumps(balances) + ". " if index == 0 else "")
        balances[source] -= amount
        balances[dest] += amount
        key = rng.choice(list(balances))
        prompt += f"Move {amount} from {source} to {dest}. Return only the current integer balance of {key}."
        run("state_tracking", prompt, balances[key], {"turn": index+1}, history)


if __name__ == "__main__":
    main()
