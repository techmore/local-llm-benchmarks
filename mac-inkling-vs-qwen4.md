# Inkling 2 Mini vs Qwen 4 on an M1 Pro (32 GB)

Published 2026-12-08T22:41:25-05:00. Harness: `mac-inkling-vs-qwen4.py` (uses `mac-inkling-runtimes.py`). Raw replies: `mac-inkling-vs-qwen4/all-replies.jsonl`; per-configuration scores and swap readings in `mac-inkling-vs-qwen4/`.

## Setup

- Same tests for every configuration: the pinned 3-conversation, 9-turn English Multi-IF slice (same system prompt and scorer as the earlier pilots) and a fixed 30-question GSM8K sample (seed 20261208).
- Temperature 0, 4096-token cap, streamed, one warm-up request. Runs serialized; only one model loaded at a time.
- Inkling 2 Mini: Ollama 0.40.21, `inkling-2-mini:26b-a5b-nvfp4` (MLX, 20 GB), reasoning effort low. Inkling always thinks; low is its practical setting.
- Qwen4-35B-A3B: llama.cpp 1.1.1, UD-IQ4_XS GGUF (31 GB, per-layer table on CPU), ctx 8192, thinking off and thinking on.
- Thinking text is removed before scoring. "Answer visible" is when the first answer text arrives.

## Results

| Configuration | GSM8K | GSM8K all 30 | GSM8K median | Median tokens | Multi-IF strict | Multi-IF checks | Multi-IF answer visible, median | Decode tok/s | Swap used |
|---|---|---|---|---|---|---|---|---|---|
| Inkling 2 Mini · Ollama MLX NVFP4 · effort low | 28/30 | 393 s | 10.1 s | 203 | 7/9 | 25/27 | 17.8 s | 23.5 | 3.1 → 6.1 GB |
| Qwen4-35B-A3B · llama.cpp UD-IQ4_XS · thinking off | 29/30 | 96 s | 3.0 s | 76 | 5/9 | 21/27 | 0.4 s | 30.3 | 6.0 → 10.4 GB |
| Qwen4-35B-A3B · llama.cpp UD-IQ4_XS · thinking on | 30/30 | 192 s | 6.0 s | 146 | 6/9 | 22/27 | 10.2 s | 30.4 | 10.5 → 12.2 GB |

## Reading it

- Quality is close on these tests. Qwen 4 with thinking on had the best math score; Inkling had the best Multi-IF score. Thirty and nine samples cannot separate one or two answers.
- Speed is not close. Qwen 4 with thinking off answers in about 3 s and starts showing text in under half a second. Inkling spends most of its time thinking before any answer appears.
- Qwen 4 with thinking on is still about twice as fast as Inkling on GSM8K, with a slightly higher score.
- Missed GSM8K questions: index 675 (both Inkling and Qwen thinking off answered 17, expected 33); index 187 (Inkling answered 106.12, expected 106).
- Swap rose from 6.1 GB to 12.5 GB used across the Qwen runs; Qwen's 31 GB file is larger than this Mac's memory and is partly paged.

## Not measured

Peak memory per configuration and thermal state.
