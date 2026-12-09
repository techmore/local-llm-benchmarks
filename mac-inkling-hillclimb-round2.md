# Inkling 2 Mini hill climb on the M1 Pro, round 2: PLD, loop passes, erisinky, two phone quants

Published 2026-12-09. Raw rows: `mac-inkling-hillclimb-round2-raw.jsonl` (every speed sample, every GSM8K and Multi-IF reply and score, erisinky output, server log excerpts). Round 1: [mac-inkling-hillclimb.md](mac-inkling-hillclimb.md). Method: the pinned inference optimisation skill (see `AGENTS.md`): control, candidate, control; one change at a time; a lossy change must pass the quality tests.

## Setup

- 2021 MacBook Pro, M1 Pro, 32 GB, macOS 27.2.1, AC power (the harness refuses to start on battery), one server at a time, each run starts only when at least 19 GB is free or inactive.
- **Speed test:** six fixed prompts, greedy, thinking off, 400-token cap, one discarded warm-up, each prompt twice (12 samples). `mac-inkling-speedbench.py`.
- **Quality:** the fixed 30-question GSM8K sample and the pinned 9-turn English Multi-IF slice, 4096-token cap, temperature 0, effort low.

## mlx-serve settings (oQ4e-mtp, mlx-serve 26.12.2)

| Run, in order | Change | Samples | Decode (tok/s) |
|---|---|---|---|
| control A | none | 12 | 30.70 |
| no PLD | `--no-pld` | 12 | 30.87 |
| control B | none | 12 | 30.69 |
| 2 loop passes | `--config-overrides` `loop_config.num_passes = 2` | 12 | 40.26 |
| control C | none | 12 | 30.68 |

The three controls agree within 0.02 tok/s, so the run-to-run noise here is well under 1%.

- **PLD off: rejected.** +0.6% is inside the spread of the prompts. PLD stays at mlx-serve's default.
- **2 loop passes: rejected on quality.** The server log confirms 36 layer visits instead of 48, and decode rose 31%. The model broke, so the quality run was stopped after 3 Multi-IF turns:
  - Turn 1 of conversation 1582 repeated "Nhi" until it stopped, with no answer.
  - Turn 1 of conversation 2268 answered but garbled a phrase ("at 2 time").
  - Turn 2 of conversation 2268 repeated one line of thinking for 2,284 tokens.

  Inkling's middle layers are trained to run three times; cutting a pass needs retraining.

## erisinky (Rust + Metal engine for Inkling)

Branch `feat/m1-m4-and-compressed-models` at `b103582` (the M1–M4 support branch), release build. Model: lmstudio-community `Inkling-2-Mini-Q4_K_M.gguf`. Command: `inkling bench -f <essay prompt> --slow`, the exact three-pass path.

| Metal path | Prefill (tok/s) | Decode (tok/s) |
|---|---|---|
| Metal 4 (default) | 40.6 | 1.45 |
| Metal 3.2 fallback (`INK_METAL3=1`) | 39.7 | 1.44 |

There was no swap or memory pressure. **Rejected on this Mac:** about 0.7 s per token. Its reported 63 tok/s is on an M5 Pro. The drafting modes were not tried, because the base path is too slow for drafting to matter.

## Two 2-bit quants for streaming to the iPhone (llama.cpp b12977 on the Mac)

The iPhone app uses llama.cpp. These runs check answer quality on the Mac before anything is copied to the phone. Server: `llama-server -ngl 99 -c 16384 --parallel 1 --reasoning-format none --jinja`.

| Checkpoint | File | Decode (tok/s, 12 samples) | GSM8K | All 30 (s) | Multi-IF strict | Turns completed |
|---|---|---|---|---|---|---|
| Bonsai QAT v2 Mobile IQ2_XXS (Tsunderee) | 7.1 GB | 15.82 | **29/30** | 643 | **7/9** | 9/9 |
| MAPLE 64-expert IQ2_XXS (AmSach) | 4.5 GB | 15.45 | not run | — | stopped | 0/1 |
| Reference: oQ4e-mtp · mlx-serve (2026-12-08) | 16.9 GB | 30.33 | 29/30 | 295 | 7/9 | 9/9 |

- **Bonsai keeps the full model's scores.** It matches oQ4e on both tests in 42% of the file size. Its replies were somewhat longer: the rewrite prompt took 378 tokens versus about 112. It is the first candidate for the streamed iPhone build. Not yet run on the phone.
- **MAPLE: rejected.** All 12 speed samples ran to the 400-token cap. Multi-IF turn 1 of conversation 1582 hit the 4,096-token cap repeating "Could be about mother's duty is nuôi dạy con cái?" with no answer. Pruning half the experts damaged the model, so the run was stopped.
- llama.cpp decodes Inkling at about half mlx-serve's speed on this Mac at any size, so the Mac-side speed numbers say little about the phone.

## Still open

- **mlxfast** (`Layr-Labs/mlxfast-inkling2-mini-engine`, a Swift and MLX Swift engine tuned in a public competition, 67.8 to 128.0 tok/s on an M5 Max) is built from source on this Mac. Its test needs the 20.2 GB original checkpoint.
- **Aurora Linux:** `aurora-inkling-speedtest.sh` runs the same six prompts through omarchy-mlx v0.7.56 on the Mac's Aurora partition, with `mlx-community/Inkling-2-Mini-4bit`. A matching macOS run of that same checkpoint is still to do.
- **Not measured:** peak memory and thermal state for the llama.cpp rows. The MAPLE GSM8K run was skipped once it looped.
