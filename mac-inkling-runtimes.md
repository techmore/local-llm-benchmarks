# Inkling 2 Mini on an M1 Pro (32 GB): three runtimes

Published 2026-12-08T17:57:49-05:00. Raw rows: `mac-inkling-runtimes-results.jsonl`. Harness: `mac-inkling-runtimes.py`.

## Setup

- Workload: the fixed 8-question GSM8K sample from `gsm8k_sample.py` (seed 20261208, same digest check).
- Reasoning effort low (sent as `reasoning_effort` and as `chat_template_kwargs.reasoning_effort`), temperature 0, 4096-token cap, streamed, one warm-up request first. Runs were serialized; nothing else was serving.
- Thinking arrives as `reasoning_content`, `reasoning`, or inline `<|content_thinking|>…<|end_message|>` depending on the runtime. It is removed before scoring; "answer visible" is when the first answer text arrives.
- Each runtime uses its own checkpoint:
  - llama.cpp · GGUF Q2_K_XL: llama.cpp 1.1.1 · Inkling-2-Mini-GSQ-RCO-Q2_K_XL GGUF (9.8 GB) · --reasoning-format none · ctx 8192
  - Ollama · MLX NVFP4: Ollama 0.40.21 · inkling-2-mini:26b-a5b-nvfp4 (MLX runner, 20 GB)
  - TensorFold · EXL3 + DFlash2: TensorFold 1.4.0 · grant-ai/Inkling-2-Mini-EXL3 2.67 bpw + bundled DFlash2 drafter (10.1 GB) · ctx 8192

## Results

| Runtime | Correct | Answer visible, median (s) | Total, median (s) | All 8 (s) | Decode, median (tok/s) | Tokens, median | Correct per min |
|---|---|---|---|---|---|---|---|
| llama.cpp · GGUF Q2_K_XL | 7/8 | 10.5 | 14.2 | 204 | 15.8 | 203 | 2.06 |
| Ollama · MLX NVFP4 | 8/8 | 10.3 | 12.2 | 103 | 24.6 | 277 | 4.65 |
| TensorFold · EXL3 + DFlash2 | 8/8 | 12.2 | 13.8 | 159 | 15.5 | 179 | 3.02 |

- Ollama's MLX build was fastest overall and decoded about 55% faster than the other two.
- llama.cpp missed question 1097 after 1128 tokens of thinking; the other runtimes answered it in 478 and 661 tokens.
- TensorFold's DFlash2 drafter did not make it faster than llama.cpp per token on this chip; the grant-ai card's speed figures are from an M5 Ultra.
- Ollama's `26b-a5b-dflash2-nvfp4` tag needs a newer Ollama than 0.40.21 and was not run.

## Not measured

- Peak memory per runtime. Ollama reported 22 GB loaded; system swap read 5.6 to 6.2 GB used after the runs, with other apps open.
- Thermal state. Eight samples per runtime is enough to report, not to promote small differences.

## Correction to the earlier Multi-IF result

The 15:15 result "Visible replies 0/9" was an artifact. llama.cpp 1.1.1 does not parse Inkling's thinking format, so `--reasoning-budget 0` did nothing and the 256-token cap was spent thinking. With `--reasoning-format none` the model closes its thinking and answers: the first Multi-IF prompt returned a full Vietnamese answer in 57 s (756 tokens). The template's effort levels none, minimal and low gave 379, 341 and 291 tokens on that prompt. Its Multi-IF scores are withdrawn until the nine-turn pilot is rerun.
