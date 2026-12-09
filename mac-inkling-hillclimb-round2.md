# Inkling 2 Mini hill climb on the M1 Pro, round 2: PLD, loop passes, erisinky, mlxfast, two phone quants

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

- **Bonsai keeps the full model's scores.** It matches oQ4e on both tests in 42% of the file size. Its replies were somewhat longer: the rewrite prompt took 378 tokens versus about 112. It is the first candidate for the streamed iPhone build. See the iPhone run below.
- **MAPLE: rejected.** All 12 speed samples ran to the 400-token cap. Multi-IF turn 1 of conversation 1582 hit the 4,096-token cap repeating "Could be about mother's duty is nuôi dạy con cái?" with no answer. Pruning half the experts damaged the model, so the run was stopped.
- llama.cpp decodes Inkling at about half mlx-serve's speed on this Mac at any size, so the Mac-side speed numbers say little about the phone.

## Bonsai on the iPhone 14 Pro (A16, 6 GB)

The same 7,664,593,536-byte GGUF (SHA-256 `7f6716b2…d40529`, matching Hugging Face) was sent to the phone in 115 SHA-checked 64 MiB blocks and run by a separately built copy of the signed llama.cpp b13083 test app: CPU only, 2 threads, model memory-mapped from storage, Extended Virtual Addressing entitlement. Phone on power, starting cool. Receipts: `iphone14-inkling-bonsai-smoke.jsonl`, `iphone14-inkling-bonsai-multi-if.jsonl`.

**Smoke test (answer channel prefilled, effort 0):**

| | Bonsai IQ2_XXS | AD-IQ1_S (2026-12-08) |
|---|---|---|
| Model load | 10.1 s | 9.2 s |
| App memory | 221 MB | 220 MB |
| "Reply with only the digit 7" (23 tokens) | "7" after 23.3 s | "7" after 23.7 s |
| "2 plus 2" (29 tokens) | "4" after 28.0 s | "4" |
| Thermal | nominal throughout | ended fair |

**Multi-IF (native template, effort 0, 256-token cap, 2,048 context):**

| Turn | Prompt tokens | Prefill | Generated | Decode | Visible answer | Thermal after |
|---|---|---|---|---|---|---|
| 1582 / 1 | 109 | 112.2 s (0.97 tok/s) | 256, hit the cap | 227.9 s (1.12 tok/s) | none: 254 tokens were thinking | fair |
| 1582 / 2 | 131 | 133.5 s (0.98 tok/s) | 42 | stopped | none | serious after 30 s; run stopped |

- **Bonsai runs on the phone and answers correctly when it doesn't have to think.** Load time, memory and the two exact answers match the smaller AD-IQ1_S model. The 7.7 GB file fits in about 220 MB of app memory because the weights are read from storage.
- **Speed is set by the CPU path, not the model file:** about 1 tok/s to read the prompt and 1.1 tok/s to write.
- **Multi-IF can't finish on this path.** At effort 0 the model still thought for the whole 256-token budget, and on the Mac the same first answer used 270 tokens. One answer takes about 6 minutes, and the phone reached serious thermal state about 9 minutes in. The smoke test works because it opens the answer channel itself, which skips thinking.
- **Next levers for the phone:** prefill the answer channel or add a thinking cap in the Multi-IF fixture; try more CPU threads (2 of the A16's 6 cores are used); and a Metal/GPU build. All three apply to any model file, so Bonsai stays the phone candidate for quality.

## mlxfast (Swift engine from the Yukon speed competition)

`Layr-Labs/mlxfast-inkling2-mini-engine` at `9a6a899`, the current record, which reached 128.0 tok/s on an M5 Max against a 67.8 baseline. It was built from source, with no prebuilt tools. The checkpoint is the pinned original `thinkingmachines/Inkling-2-Mini@fcd43a42`: NVFP4 and MXFP8 experts with BF16 elsewhere, 19.5 GB. The engine was driven with the six fixed prompts by `mac-inkling-mlxfast-speed.py`, through its worker's free-run decode.

| Mode | Samples | Decode (tok/s) | First token (s) |
|---|---|---|---|
| Serial | 12 | 16.23 (15.8–16.5) | 1.15 |
| MTP depth 2 | 5 | 11.7–16.1 | — |
| Reference: mlx-serve oQ4e, serial | 12 | 30.7 | 0.34 |

- **The stock build crashes on the M1.** Its certified LM-head kernel uses 64-bit atomics, which need an M3 or newer. `DARKBLOOM_INKLING2_CERTIFIED=0` turns it off, and every token then takes the full computation.
- **The default KV grant of 8 GiB wired about 28 GB** and pushed the Mac into swap. All runs above use `--kv-bytes` of 1 GiB. The MTP run then ran out of that grant on its sixth prompt.
- **Free-run decoding ignores stop tokens,** so every sample decoded exactly 400 tokens. mlx-serve stops at the end of each answer.
- **Rejected on this Mac.** Serial decoding runs at about half mlx-serve's speed, and drafting is slower than serial, as omlx's MTP was. The competition tunes for the M5 Max, whose hardware handles NVFP4 and 64-bit atomics natively. The engine is still the closest thing to one Swift codebase for both Mac and iPhone, so a rerun is worth doing if an M1 or iPhone track appears.

## Still open

- **Aurora Linux:** `aurora-inkling-speedtest.sh` runs the same six prompts through omarchy-mlx v0.7.56 on the Mac's Aurora partition, with `mlx-community/Inkling-2-Mini-4bit`. A matching macOS run of that same checkpoint is still to do.
- **Not measured:** peak memory and thermal state for the llama.cpp rows. The MAPLE GSM8K run was skipped once it looped.
