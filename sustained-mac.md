# Sustained Qwen 4 generation on the M1 Pro

The M1 Pro generated 24,320 tokens across 95 completed requests in 15.14 minutes, with 0 failed requests. Median server-reported decode was 27.20 tok/s. The full workload delivered 26.77 output tok/s including fresh prompt processing, client turnaround and system sampling.

| Request start | Requests | Prompt tokens per request | Total output tokens | Median first-token latency | Median decode |
| --- | ---: | ---: | ---: | ---: | ---: |
| 0–5 min | 31 | 52 | 7,936 | 0.413 s | 26.93 tok/s |
| 5–10 min | 32 | 52 | 8,192 | 0.412 s | 27.28 tok/s |
| 10–15 min | 32 | 52 | 8,192 | 0.397 s | 27.28 tok/s |

Requests are assigned to windows by start time. The final request finished after the 15-minute boundary. Last-window median decode differed from the first by +1.3%. Across all requests, median first-token latency was 0.406 s and median prefill was 128.33 tok/s. All 95 responses had 256 tokens and the same output hash.

## Device and load

- Apple M1 Pro, 16 GPU cores, 32 GB unified memory, macOS 27.2.1. llama.cpp 1.1.1 (build 12977, revision `1579b0254`), Unsloth Qwen4-35B-A3B UD-IQ4_XS at `252c8a4e6592fd0e6e9a603f0230eb55eddcbe5c`.
- Sampled llama-server resident memory peaked at 19.45 GiB. This is process RSS sampled at request boundaries about every 25–40 seconds. GPU allocations and transient peaks can differ.
- System-wide swap usage started at 3.82 GiB, peaked at 3.82 GiB and ended at 3.66 GiB.
- Every `pmset -g therm` sample reported zero recorded thermal or performance warnings. Die temperature and clock speed were unmeasured.
- A separate download of iPhone model files was started on the Mac and background development work continued during this test. CPU, storage and memory contention were uncontrolled.

## Reproduce

Start the server with the [baseline settings](README.md#reproduce). This run used a fresh process and previously accessed model files. llama-server logged model readiness after 3.176 seconds. Send a 32-token warmup, then repeat the same library-planning prompt with prompt caching disabled, greedy decoding, 52 prompt tokens and a 256-output-token cap. One request ran at a time for a minimum of 900 seconds. The fixed prompt tests sustained generation on one workload. Its results do not establish performance on longer chats or unrelated prompts.

```shell
python3 sustained-mac.py --pid "$LLAMA_SERVER_PID" --seconds 900 --tokens 256 > sustained-mac-samples.jsonl
```

[Harness](sustained-mac.py) · [Prompt and streaming measurement](benchmark-qwen4.py) · [Raw observations](sustained-mac-samples.jsonl)
