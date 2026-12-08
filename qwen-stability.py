"""Check retrieval near the configured serving window on the local Qwen server."""

import json
from urllib.request import Request, urlopen


BASE = "http://127.0.0.1:8194"
RECORD = (
    "Daily operations report: the library dried the entry mats, recorded "
    "returned board games, assigned the next desk shift, checked the ink "
    "inventory, and locked the side entrance before leaving.\n"
)
CODES = ["MAPLE-4186", "COPPER-2751", "ORBIT-9037"]


def post(route, data):
    request = Request(
        BASE + route,
        data=json.dumps(data).encode(),
        headers={"Content-Type": "application/json"},
    )
    with urlopen(request, timeout=240) as response:
        return json.load(response)


def prompt_with_records(record_count):
    segments = [RECORD] * record_count
    for fraction, index, code in zip((0.1, 0.5, 0.9), (1, 2, 3), CODES):
        segments[int(len(segments) * fraction)] += f"Code {index} is {code}.\n"
    message = (
        "Read the report and return just the three numbered codes, in order.\n\n"
        + "".join(segments)
        + "\nReturn just the three codes, in order."
    )
    prompt = post("/apply-template", {
        "messages": [{"role": "user", "content": message}],
        "reasoning_effort": "off",
        "chat_template_kwargs": {"enable_thinking": False},
    })["prompt"]
    count = len(post("/tokenize", {"content": prompt, "add_special": True})["tokens"])
    return prompt, count


def main():
    for target in (4000, 7800):
        record_count = target // 40
        prompt, count = prompt_with_records(record_count)
        record_count = int(record_count * target / count)
        prompt, count = prompt_with_records(record_count)
        if count + 64 > 8192 or abs(count - target) > 280:
            raise RuntimeError(f"Prompt sizing failed for {target} tokens: {count}")
        result = post("/completion", {
            "prompt": prompt,
            "n_predict": 64,
            "temperature": 0,
            "seed": 42,
            "cache_prompt": False,
        })
        content = result["content"]
        passed = all(code in content for code in CODES)
        print(json.dumps({"prompt_tokens": count, "passed": passed, "response": content}), flush=True)
        if not passed:
            raise RuntimeError(f"Retrieval failed at {count} tokens")


if __name__ == "__main__":
    main()
