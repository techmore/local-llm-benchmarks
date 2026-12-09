# Inkling 2 Mini on mlx-serve and omlx (M1 Pro, 32 GB)

Published 2026-12-08T23:31:58-05:00. Same tests and harness as `mac-inkling-vs-qwen4.md`. Raw rows: `mac-inkling-mlx-servers-replies.jsonl`; per-server scores and swap readings in `mac-inkling-vs-qwen4/`.

## Setup

- Checkpoint for both: `mlx-community/Inkling-2-Mini-oQ4e-mtp` (16.9 GB, oMLX mixed 4-bit with a bundled DSpark draft head). Ollama's run used its own `26b-a5b-nvfp4` build (20 GB).
- mlx-serve 26.12.2 (Homebrew), default settings: it skipped `mtp.safetensors` and enabled its n-gram (PLD) drafting; context sized to 30,720 tokens from memory; 15.1 GiB resident.
- omlx 0.8.6rc1 (Homebrew, all five custom kernels loaded): MTP drafting turned on by itself for this pack, accepting about 60 to 65% of drafted tokens. Its prefill memory guard rejected prompts on balanced and on aggressive; it ran with aggressive and a 22 GB custom ceiling. The user's omlx settings were restored afterwards.
- Effort low, temperature 0, 4096-token cap, serialized runs, one model loaded at a time.

## Results

| Runtime | GSM8K | All 30 | Median | Decode tok/s | Multi-IF strict | Multi-IF answer visible | Swap used |
|---|---|---|---|---|---|---|---|
| Inkling · Ollama 0.40.21 · NVFP4 (earlier run) | 28/30 | 393 s | 10.1 s | 23.5 | 7/9 (9/9 completed) | 17.8 s | 3.1 → 6.1 GB |
| Inkling 2 Mini · mlx-serve 26.12.2 · oQ4e-mtp · effort low | 29/30 | 295 s | 7.4 s | 30.6 | 7/9 (9/9 completed) | 18.2 s | 4.3 → 4.1 GB |
| Inkling 2 Mini · omlx 0.8.6rc1 · oQ4e-mtp · effort low | 30/30 | 267 s | 7.3 s | 31.4 | 5/9 (7/9 completed) | 12.3 s | 3.8 → 2.3 GB |

## Failures

- omlx: Multi-IF conversation 1582, turn 2 returned a stream with no text and no finish reason; nothing was logged as an error. The conversation stopped there, so turn 3 was not run. The server process exited with status 3 after the run.
- omlx before the ceiling change: the guard rejected prompts needing about 17.2 GB against a 16.9 to 17.1 GB limit.

## Reading it

- On this Mac both MLX servers decode about 30% faster than Ollama with a smaller checkpoint.
- mlx-serve completed every turn with the same quality as Ollama. omlx was the fastest and had the best math score but was not reliable on default memory settings.
