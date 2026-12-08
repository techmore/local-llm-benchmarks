# M1 Pro prompt-length sweep on Qwen 4

Increasing the input from 512 to 4,096 tokens changed median client time to first visible text from 1.58 s to 12.54 s. All 12 measured requests completed with 256 generated tokens each.

| Input tokens | Measured requests | First text, median (range) | Median prefill | Median decode |
| ---: | ---: | ---: | ---: | ---: |
| 512 | 6 | 1.58 s (1.35–1.70) | 324.35 tok/s | 29.04 tok/s |
| 4,096 | 6 | 12.54 s (11.70–13.75) | 326.59 tok/s | 26.52 tok/s |

The client measured elapsed time from request submission until it received the first nonempty streamed text chunk. Prefill and decode rates come from llama.cpp's native timing for the completed request. The harness checked the effective input and output counts on every run. One complete warmup at each length is retained in the raw file and excluded from the table.

## Setup

This run used the 32 GB, 16-GPU-core M1 Pro, macOS 27.2.1, llama.cpp 1.1.1 build 12977, and Unsloth UD-IQ4_XS revision `252c8a4e6592fd0e6e9a603f0230eb55eddcbe5c`. The server used one Metal slot, 8,192 context tokens, lazy memory mapping, the PLE tensor on the CPU, thinking off and cache reuse disabled. The model files had previously been accessed. A separate checkpoint download was active on the Mac during collection.

The synthetic input consists of a repeated English sentence tokenized once per length and sliced to the exact count. The harness submits raw token IDs directly to the native completion endpoint, uses greedy decoding with prompt caching disabled, and forces 256 output tokens even if the model predicts an end token. The 512-token block ran first. The run measures processing speed on this input; answer accuracy and retrieval at longer contexts require different tests.

The 512 and 4,096 input sizes and 256 output tokens follow two conditions from Pratik Gx's M5 Pro study. The M5 Pro study used another machine, model format, runtime and harness. [External dataset at its published revision](https://huggingface.co/datasets/pratikgx/qwen4-35b-a3b-m5-pro-mac-mini-bench/tree/48a1e1941864b1e9f4417964f0ffd0deb339943b)

## Reproduce

Launch the [baseline server](README.md#reproduce) on port 8197 with `--cache-reuse 0`, then run the following command.

```shell
python3 mac-context-sweep.py --base http://127.0.0.1:8197 --runs 6
```

[Raw runs including warmups](mac-context-samples.jsonl) · [Timing harness](mac-context-sweep.py)
