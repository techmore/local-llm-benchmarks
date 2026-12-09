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

### Rerun: more threads, answer started directly

The test app now reads thread count, batch size and an answer-prefill switch from the launch environment. Receipts: `iphone14-inkling-bonsai-thread-sweep.jsonl`, `iphone14-inkling-bonsai-multi-if-t6-prefill.jsonl`.

**Smoke test by setting (both answers exact in every run, phone stayed nominal):**

| Threads | Batch | Prompt reading (tok/s) |
|---|---|---|
| 2 | 8 (old) | 0.90–1.17 |
| 2 | 32 | 0.98–1.07 |
| 4 | 32 | 1.17–1.35 |
| 6 | 32 | 1.24–1.41 |

**Multi-IF, 6 threads, batch 32, answer channel prefilled:**

| | First run (2 threads, thinking allowed) | Rerun |
|---|---|---|
| Prompt reading, 109–111 tokens | 112 s (0.97 tok/s) | **45 s (2.46 tok/s)** |
| Writing | 1.12 tok/s | 1.32 tok/s |
| Visible answer | none (254 of 256 tokens thinking) | 112 tokens, but it repeats the input sentence between `******` separators instead of writing the two requested critiques |
| Thermal | serious after about 9 min | **serious after about 2.2 min**; stopped |

- Six threads and 32-token batches read longer prompts 2.5× faster.
- Skipping thinking hurts this task. The Mac run, with a little thinking, answered it properly.
- With 6 threads the phone hits serious thermal state in about 2 minutes. Heat, not speed, ends the run.

### How much would an expert cache help? (Mac replay)

`inkling-expert-trace.cpp` links Homebrew llama.cpp b12977 and records the `ffn_moe_topk` tensor of every layer visit, CPU only. It ran the six fixed speed prompts on the same Bonsai GGUF: effort 0, answer prefilled, greedy, up to 256 tokens, prefill in 32-token chunks. All six answers were sensible. Log: `inkling-bonsai-expert-routes.jsonl.gz` (58,992 rows). The model has 24 layers. Layers 6–17 run three times (visits 6–41), giving 48 visits per token, each picking 8 of 128 experts.

Sizes in this file, from `gguf-tensor-sizes.py`:

| Part | Size |
|---|---|
| Routed experts | 5.54 GiB (78%), 1.70–2.02 MiB per expert per layer |
| Attention, router, norms, other dense | 0.78 GiB |
| Output head | 0.35 GiB |
| Token embedding | 0.46 GiB (only a few rows used per token) |

Replay with `inkling-expert-cache-replay.py` (LRU keyed by layer and expert, cold at the start of each prompt, decode tokens only):

| Expert cache | Decode hit rate (6 prompts) | Expert reads from storage per token |
|---|---|---|
| none | — | 620–632 MiB (706 MiB if loop passes shared nothing) |
| 0.25 GiB | 9.7% | 634 MiB |
| 0.5 GiB | 14.7% | 600 MiB |
| 1 GiB | 62.1% (59–64) | 265 MiB |
| 1.5 GiB | 74.8% (71–77) | 177 MiB |
| 2 GiB | 82.8% (80–86) | 120 MiB |
| 3 GiB | 93.1% (90–95) | 49 MiB |

- **The three loop passes mostly pick different experts.** Reuse within one token saves only about 12%.
- **Below about 0.6 GiB a cache barely helps,** because one token touches about 620 MiB of distinct experts. From 1 GiB up it pays off quickly. On a 6 GB phone with about 3 GB free, pinning the 1.1 GiB of dense and output weights plus a 1.5–2 GiB expert cache cuts storage reads 3.5–5×.

**Is the phone limited by storage or by the CPU?** On the Mac CPU with the whole file in RAM (`llama-bench -ngl 0 -b 32`), decoding runs at 3.4 tok/s on 2 threads, 6.2 on 6 and 7.3 on 8. The phone manages 1.1 tok/s on 2 threads and 1.3 on 6, with cores at least as fast per thread, which is about 3–5× below the same computation with the weights in RAM. This points to storage reads, and to iOS's own page cache not holding the working set, as a large part of the phone's cost. An explicit cache sized from the table above is the next build. Not yet established: a direct on-phone measurement of read volume (page-fault counters). The Mac `pp64` results (about 1.8 tok/s at every thread count) are not comparable, because Homebrew's build moves large batches to Metal.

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

### Pinning weights on the phone (A/B, 2026-12-09)

Same app, speed mode: one 37-token prompt, answer prefilled, 48 tokens, 4 threads, batch 32, each run started at nominal thermal. `inkling-weight-pin.h` locks the dense tensors (1.21 GB) with mlock on a second shared mapping of the GGUF, and optionally keeps an LRU set of experts locked, fed by llama.cpp's `ffn_moe_topk` graph callback. Receipts: `iphone14-inkling-bonsai-pin-ab.jsonl`.

| Run | Prompt reading | Decode | Storage reads during decode |
|---|---|---|---|
| Baseline | 1.75 tok/s | 1.55 tok/s | 9.6 GB |
| **Dense weights locked** | **2.29 tok/s (+31%)** | **2.01 tok/s (+30%)** | 7.3 GB |
| Dense + 1 GiB expert LRU | 1.05 tok/s | 1.51 tok/s | 13.6 GB |
| Baseline again (run last) | 1.88 tok/s | 1.48 tok/s | 10.2 GB |

- **Locking the 1.2 GB of dense weights is a clean win:** 30% faster in both phases, fewer storage reads, and no lock failures. The phone stayed nominal and memory stayed around 2.9 GB available.
- **A 1 GiB expert cache built from mlock/munlock is worse.** Locking and unlocking took 31.6 s of the run, and reads went up. The Mac showed the same at 1.5 GiB. A useful expert cache needs to copy experts into its own buffers, as TensorFold's phone engine does, not to wire file pages.
- **The repeat baseline, run last, matched the first** (1.88 and 1.48 tok/s), so the pinning gain is not an ordering effect: +22–31% on prompt reading and +30–36% on decode against the two baselines.

### Multi-IF with locked weights and a thinking budget (2026-12-09)

The app now locks the dense weights by default (`INKLING_PIN=0` turns it off). `INKLING_THINK_BUDGET=N` lets the model think for N tokens, then writes `<|end_message|><|message_model|><|content_text|>` itself, which is how the chat template separates a thinking message from the answer. Run: 4 threads, batch 32, budget 96, cap 384, effort 0, native template. Receipt: `iphone14-inkling-bonsai-multi-if-pin-budget96.jsonl`.

| Turn | Prompt reading | Writing | Thinking | Visible answer | Thermal |
|---|---|---|---|---|---|
| 1582 / 1 | 109 tokens in 43.5 s (2.50 tok/s) | 156 tokens in 87.0 s (1.79 tok/s) | 96, closed by the budget | 57 tokens, ended on its own (EOS): two funny critiques separated by `******` | serious by the end; run stopped |

- **First proper Multi-IF answer on the phone.** The reply opens with an extra `******` before the first critique; the Mac's reply did not.
- **Speed:** prompt reading 2.6× the first run (0.97 tok/s); writing 1.6× (1.12 tok/s).
- **Heat still ends the run** after the first task, about 2.2 minutes in. The phone was charging (power state 2), which adds heat. Next: pace generation, or a cool-down wait between tasks that tolerates fair or serious for a while.

### Paced Multi-IF (stopped after 2 of 9)

`INKLING_PACE=1`: full speed at nominal; at fair, sleep as long as the last engine call took; at serious, pause until fair; between tasks, wait for fair. A task stops only at critical, or after 15 minutes at serious. Receipt: `iphone14-inkling-bonsai-multi-if-paced.jsonl`.

| Turn | Prompt | Writing (incl. pacing) | Pacing sleep | Answer |
|---|---|---|---|---|
| 1582 / 1 | 109 tokens in 43.8 s | 156 tokens in 204 s | 99 s | two critiques, EOS |
| 1582 / 2 | 188 tokens in 70.2 s | 157 tokens in 310 s | 68 s | contains all three required keywords, EOS |

The phone stayed at fair, with no serious pauses. Pacing works but costs about 5–6 minutes per turn, so the run was stopped to free the phone.

### Expert read-ahead (`F_RDADVISE`) on the phone: rejected

The `ffn_moe_topk` callback asks the file system to start reading all slices of the chosen experts (`fcntl F_RDADVISE`) before the matmul faults them in. On the Mac (6 threads, dense weights locked) this doubled decode (2.70 to 5.45 tok/s); `madvise(WILLNEED)` was slower (1.70). Receipt: `iphone14-inkling-bonsai-readahead-ab.jsonl`.

| iPhone 14 Pro, 4 threads, dense locked | Prompt | Decode | Storage reads in decode |
|---|---|---|---|
| Read-ahead off (2 runs) | 2.38–2.49 tok/s | 1.64 tok/s | 6.9–7.2 GB |
| F_RDADVISE (2 runs) | 1.48–1.58 tok/s | 1.20–1.27 tok/s | 23.9–24.6 GB |

With about 3 GB free, iOS evicts the read-ahead pages before they are used, so reads more than triple. On the phone, experts have to be read into memory the engine owns, not hinted to the page cache.

## smol-metal (custom Metal engine that streams experts)

[`hyperionaidev/smol-metal`](https://github.com/hyperionaidev/smol-metal) at `7fb7f29`, MIT, about 19k lines of Objective-C++ and Metal, built from source against llama.cpp b12977. It reads an unmodified GGUF, keeps dense weights resident, and streams experts with `MTLIOCommandQueue` into an aged-LFU expert cache it owns. It needs `token_embd` in IQ4_XS, so it refuses the Bonsai file. These runs use `unsloth/Inkling-2-Mini-GGUF` `Mainline_Support/Inkling-2-Mini-UD-IQ1_S` (7.76 GB, sha256 `17a7ff34acb0e1fe…`) with default engine settings (exact top-8 routing).

Speed (`smol-check --ctx 4096 --prompt-tok 256 --decode 128`, M1 Pro, while mlx-serve held its 17 GB):

| Expert cache | Resident + cache + KV | Prefill | Decode | Cache hit |
|---|---|---|---|---|
| 2 GiB | 0.87 + 2.0 + 0.2 GB | 69.1 tok/s | 16.18 tok/s | 89.7% |
| 3 GiB | 0.87 + 3.0 + 0.2 GB | 110.1 tok/s | 18.21 tok/s | 92.2% |

Quality, through `smol-server` (2 GiB cache), with the same harness and effort `low` as the Bonsai row. Files are in `smol-metal-inkling/`.

| | GSM8K (30) | Multi-IF strict | Median decode in the eval |
|---|---|---|---|
| smol-metal · UD-IQ1_S · 2 GiB cache | 28/30 | 5/9 (9/9 completed) | 11.6 tok/s |
| llama.cpp Metal · Bonsai IQ2_XXS · fully resident | 29/30 | 7/9 | 16.2 tok/s |
| mlx-serve · oQ4e-mtp (reference) | 29/30 | 7/9 | 30.3 tok/s |

- **The architecture the phone needs already exists:** dense weights resident, an owned LFU expert cache and Metal IO streaming. On a Mac it decodes at about 16 tok/s with a phone-sized memory budget of about 3.1 GB. The best llama.cpp phone runs reach 2.0 tok/s.
- **UD-IQ1_S loses some instruction following** (5/9 against 7/9). To keep Bonsai's quality, smol-metal must accept Bonsai's `token_embd` type, or run a higher-bit unsloth file (UD-IQ2_XXS is 8.49 GB).
- **Not established yet:** iOS support. smol-metal is macOS-only, and its CPU path is tuned for M1 P-cores and AMX. The A16 has a 5-core GPU and slower flash, so phone speed will be well below the Mac's.

### smol-metal on the Bonsai file

Bonsai stores `token_embd` as Q8_0; smol-metal only had an IQ4_XS embedding kernel. Adding `ink_embed_q8_0` and letting the loader pick it by type was the only change needed: Bonsai's experts (IQ2_XXS / IQ1_S gate-up, Q2_0 down), attention and output types were already supported. Patch: `smol-metal-inkling/smol-metal-q8-embed-and-checker.patch` (on smol-metal `7fb7f29`; not sent upstream).

| M1 Pro, `smol-check --prompt-tok 256 --decode 128`, 2 GiB expert cache | Prefill | Decode | Cache hit |
|---|---|---|---|
| UD-IQ1_S | 69.1 tok/s | 16.18 tok/s | 89.7% |
| **Bonsai IQ2_XXS** (1.09 GiB resident + 2.0 GiB cache + 0.2 GiB KV) | **90.6 tok/s** | **18.37 tok/s** | 90.7% |

**Same computation as llama.cpp.** `ink-vs-llama` (in the patch) runs both engines on the same tokens and compares the greedy pick at every position, with smol-metal fed llama.cpp's tokens (teacher-forced):

| | Same top token |
|---|---|
| 3 prompts × 64 tokens, vs llama.cpp CPU | 188/192 |
| same, vs llama.cpp Metal | 189/192 |
| Multi-IF 1582 turn 1, llama.cpp's full 401-token reply | 395/401 |

Every disagreement is a near-tie (top-two logit gap 0.005–0.35). Free-running text therefore drifts after 14–28 tokens, as it also does between llama.cpp CPU and Metal.

Quality, same harness and effort `low`:

| | GSM8K (30) | Multi-IF strict | Median decode in eval |
|---|---|---|---|
| **smol-metal · Bonsai · 2 GiB cache** | 29/30 | 4/9 | 14.4 tok/s |
| llama.cpp Metal · Bonsai · fully resident | 29/30 | 7/9 | 16.2 tok/s |
| smol-metal · UD-IQ1_S · 2 GiB cache | 28/30 | 5/9 | 11.6 tok/s |

GSM8K matches. Multi-IF differs on 3 of 9 turns: the 1582 thread (smol writes `*****` where `******` was asked, which fails all three turns' separator check) and one keyword check in 3204. On 1582 turn 1, smol-metal agrees with llama.cpp's reply token for token except at 6 near-ties, including agreeing on the six-star separator; its own run took a different word at token 70 (a 0.04-logit tie) and ended up on a different answer. With 9 turns, a single drift like that moves the score by 3, so this slice cannot separate the two engines; a larger Multi-IF sample is needed before calling a quality difference.
