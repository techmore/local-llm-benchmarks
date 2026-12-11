# Inkling 2 Mini optimization card: M1 Pro Mac and iPhone 14 Pro

This card is the working memory for everything tried, measured, rejected, or still possible for running Inkling 2 Mini on our two devices. Read it before starting any new optimization work, and update it after each result: add a row, change a status, link the receipt.

Last updated 2026-12-09.


## Functional response time: a pass/fail metric (from 2026-12-09)

Accuracy alone does not qualify a mode. A mode must also answer in a usable time on its device. A mode that misses a target is not shipped as a default, and it goes back on the speed list.

| Task | Mac M1 Pro target | iPhone 14 Pro target |
|---|---|---|
| Time to first visible token (chat) | ≤ 3 s | ≤ 8 s |
| Chat answer of about 200–300 tokens, low effort, end to end | ≤ 30 s | ≤ 90 s |
| Hard task (GSM8K-style, decompile one function), end to end | ≤ 2 min | ≤ 5 min |
| Long document question (128K context), document already read and cached | ≤ 60 s | not a phone target |

Rules:
- Measure end to end: prompt reading, thinking, then the answer. Report the median and the worst of at least 3 runs.
- Measure on a quiet device. Runs that share the GPU are labelled shared and do not count toward pass/fail.
- Report heat with phone numbers. A pass that heats the phone to serious within 5 minutes is a fail.
- Cap thinking at the task's budget. A run that hits the cap without answering is a fail, whatever its accuracy.

Where things stand today (estimates from tok/s; to be replaced by measured end-to-end times):
- **Mac, chat:** Bonsai, 2 GiB cache, about 18 tok/s, so a 300-token answer takes about 17 s. Likely a pass; needs measuring.
- **Phone, chat:** defer 0.05, about 2.4–3.0 tok/s, so 300 tokens take 100–125 s. **Fail.** Defer 0.05 + cache prior 0.05 at 3.9 tok/s gives about 77 s: a pass if its quality holds.
- **Mac, Rosetta decompile:** low effort thinks past 3,000 tokens, about 2.8 min at an uncontended 18 tok/s. **Borderline fail.** It needs a thinking budget or faster decoding.

Speed queue, Mac first: all-resident expert cache (6 GiB), then cache prior on the Mac, then the drafter in lossless mode with smaller blocks. Phone: cache prior, pending its Mac quality check.

## Devices

| | Mac | iPhone |
|---|---|---|
| Model | 2021 MacBook Pro, M1 Pro (8P+2E CPU, 16-core GPU), 32 GB | iPhone 14 Pro, A16 (2P+4E CPU, 5-core GPU), 6 GB |
| OS | macOS 27.2.1 | iOS 27 |
| Usable for the model | about 21 GiB | about 4.1 GB free to the app with `increased-memory-limit` and `extended-virtual-addressing` |
| Limit we keep hitting | engine per-token overhead (48 layer visits) | memory (experts must stream from flash), CPU↔GPU syncs per layer, heat |

## The model, and what matters for speed

- Inkling 2 Mini is a mixture-of-experts model with 128 experts and 8 picked per token.
- It has 24 physical layers. **Layers 6–17 run three times per token**, so each token makes **48 layer visits**. Mapping from visit `v` to physical layer: `v<6 → v`, `v<42 → 6+(v−6)%12`, otherwise `v−24`.
- Bonsai QAT v2 Mobile IQ2_XXS (7.66 GB, SHA-256 `7f6716b2…d40529`) splits as:
  - routed experts 5.54 GiB, 1.70–2.02 MiB per expert per layer;
  - dense 0.78 GiB;
  - output 0.35 GiB;
  - token embedding 0.46 GiB.
- **Each token touches about 620 MiB of distinct experts.** The three loop passes reuse only about 12% of each other's experts.
- Expert cache hit rate from replaying Bonsai routes (LRU, decode only):

  | Cache | Hit rate |
  |---|---|
  | 1 GiB | 62% |
  | 2 GiB | 83% |
  | 3 GiB | 93% |

  smol-metal's aged-LFU cache measured 92% at 2 GiB on the phone during decode.
- **Do not cut the loop passes.** Running 2 passes instead of 3 was 31% faster but broke the output: repetition and garbled text.

## Quality references

All rows use effort low, temperature 0, a 4096-token cap, the fixed 30-question GSM8K set, and the pinned 9-turn Multi-IF slice. Harness: `compare.py` / `multi_if_phone.py`.

| Configuration | GSM8K | Multi-IF strict |
|---|---|---|
| mlx-serve · oQ4e-mtp (Mac daily server) | 29/30 | 7/9 |
| llama.cpp Metal · Bonsai IQ2_XXS | 29/30 | 7/9 |
| smol-metal · Bonsai · 2 GiB cache · exact | 29/30 | 4/9 ¹ |
| smol-metal · UD-IQ1_S · 2 GiB cache · exact | 28/30 | 5/9 |
| smol-metal · Bonsai · GPU routing (skips cache misses) | **21/30** | 5/9 |
| mlx-serve · 2 loop passes | broke | broke |

¹ smol-metal agrees with llama.cpp on 98–99% of tokens when both see the same input (see the parity check below). Its Multi-IF loss comes from one conversation whose output drifted at a 0.04-logit near-tie. A 9-turn slice can't separate the two engines.

## Current best

| Device | Configuration | Decode | Prefill | Exact | Notes |
|---|---|---|---|---|---|
| Mac | mlx-serve 26.12.2 · oQ4e-mtp | **30.6 tok/s** | — | yes | daily server, 16.2 GB resident |
| Mac, phone-sized memory | smol-metal · Bonsai · 2 GiB cache (3.3 GB total) | **18.4 tok/s** | 91 tok/s | yes | the Mac proxy for the phone engine |
| iPhone, short run (48 tokens) | smol-metal · Bonsai · 2 GiB cache, **not mlocked** | **2.42 tok/s** | 6.1 tok/s | yes | |
| iPhone, sustained (192 tokens) | same | **1.48 tok/s** | — | yes | reached serious heat within about a minute |
| iPhone, lossy | smol-metal · GPU routing | 9.5 tok/s, sustained 131 tokens, stayed nominal | 6.2 tok/s | no | GSM8K 21/30. **Not usable as the default** |

## Tested on the Mac (M1 Pro)

| Optimization | Result | Status | Receipt |
|---|---|---|---|
| mlx-serve oQ4e-mtp | 30.6 tok/s, 29/30, 7/9 | **kept (daily)** | `mac-inkling-mlx-servers.md` |
| mlx-serve oQ2.5e-mtp | 30.3 tok/s at 5.3 GB less memory; GSM8K 28/30 | kept as the low-memory option | `mac-inkling-hillclimb.md` |
| omlx 0.8.6rc1 with MTP | 31.4 tok/s, 30/30, but 5/9 and an empty reply | rejected (reliability) | `mac-inkling-mlx-servers.md` |
| Ollama NVFP4 | 23.5 tok/s | rejected (slower, bigger) | `mac-inkling-runtimes.md` |
| TensorFold EXL3 + DFlash2 | 15.5 tok/s | rejected on M1 | `mac-inkling-runtimes.md` |
| llama.cpp Q2_K_XL / Bonsai Metal | 15.8 tok/s | reference only | `mac-inkling-hillclimb-round2.md` |
| mlx-serve PLD off | +0.6% (noise) | rejected | round 2 |
| 2 loop passes instead of 3 | +31% speed, model breaks | **rejected, needs retraining** | round 2 |
| MTP / DSpark drafting (omlx, mlxfast) | about zero net: each verify touches more experts | rejected | rounds 1–2 |
| nanoattention 0.3.76 | 14 tok/s after removing `bf16_linear_tile`; 1 tok/s stock | rejected | `mac-inkling-nanoattention-m1.md` |
| erisinky (Rust + Metal) | 1.45 tok/s | rejected on M1 | round 2 |
| mlxfast (Yukon engine) | 16.2 tok/s; crashes stock on M1 (64-bit atomics) | rejected on M1 | round 2 |
| MAPLE 64-expert prune | loops, no answer | rejected | round 2 |
| smol-metal · UD-IQ1_S | 16.2 tok/s at a 3.1 GB budget | superseded by the Bonsai row | `smol-metal-inkling/` |
| **smol-metal · Bonsai (our Q8_0 embedding patch)** | 18.4 tok/s, 91 tok/s prefill, 29/30 | **kept: phone engine** | `smol-metal-inkling/smol-metal-bonsai-patches.patch` |
| smol-metal vs llama.cpp parity (`ink-vs-llama`) | same top token on 188/192 (CPU), 189/192 (Metal), 395/401 (a Multi-IF reply); every disagreement is a near-tie under 0.35 logits | engine verified | `mac-inkling-hillclimb-round2.md` |
| smol-metal DSpark drafter, as shipped | faster on code (21 vs 10 tok/s), but **lossy**: the verify pass switches on GPU routing | rejected | `smol-metal-inkling/drafter-lossy-verify.txt` |
| smol-metal DSpark drafter, exact verify (`INK_VERIFY_EXACT=1`, our patch) | **slower**: 5–8 tok/s vs 9–13 plain; 4 drafted tokens touch about 3× the experts | rejected | `smol-metal-inkling/drafter-exact-verify.txt` |
| smol-metal GPU routing (`INK_GPU_ROUTE=1`) | 23.3 tok/s median in eval, GSM8K **21/30** | rejected as default; opt-in "fast, less accurate" at most | `smol-metal-inkling/bonsai-gpuroute/` |

## Tested on the iPhone 14 Pro

| Optimization | Decode | Prefill | Status | Receipt |
|---|---|---|---|---|
| llama.cpp CPU, mmap, 2 threads (first run) | 1.12 tok/s | 0.97 tok/s | baseline | `iphone14-inkling-bonsai-smoke.jsonl` |
| 4–6 threads, batch 32 | 1.32 tok/s | 2.46 tok/s | kept for llama.cpp; 6 threads hits serious heat in about 2 min | `…-thread-sweep.jsonl` |
| Lock 1.2 GB dense weights (mlock on a second mapping) | 2.01 tok/s (+30%) | 2.29 tok/s (+31%) | **kept for llama.cpp** | `…-pin-ab.jsonl` |
| mlock-based expert LRU on top | 1.51 tok/s | 1.05 tok/s | rejected: lock churn, more reads | `…-pin-ab.jsonl` |
| Thinking budget (close after N tokens) | first proper Multi-IF answers | — | kept | `…-multi-if-pin-budget96.jsonl` |
| Answer channel prefilled with no thinking | fast, but wrong task output | — | rejected for Multi-IF | `…-t6-prefill.jsonl` |
| Pacing by thermal state | stays fair, 5–6 min per turn | — | works, too slow for 9 turns | `…-multi-if-paced.jsonl` |
| Expert read-ahead `F_RDADVISE` | 1.20–1.27 tok/s (−25%); reads 3.4× more | — | **rejected**: iOS evicts read-ahead pages | `…-readahead-ab.jsonl` |
| **smol-metal port (Metal GPU, MTLIOCommandQueue, aged-LFU cache)**, 1 GiB cache, locked | 2.20 tok/s | 4.97 tok/s | superseded | `iphone14-inkling-smol-cache-sweep.jsonl` |
| smol-metal 1.5 GiB cache, locked | 2.40 tok/s | 6.30 tok/s | ok | same |
| smol-metal 2 GiB cache, **locked** | **0.22 tok/s** | 3.86 tok/s | **never lock a 2 GiB cache**: 0.6 GB left free, reads crawl | same |
| **smol-metal 2 GiB cache, not locked** | **2.42 tok/s** | 6.08 tok/s | **kept (current exact best)** | same |
| same, sustained 256-token prompt | 1.48 tok/s over 130 s | — | heat limits it: serious within about a minute | `iphone14-inkling-smol-sustained.jsonl` |
| Early commit (`INK_EARLY_COMMIT=1`) | 1.75 tok/s | 5.9 tok/s | rejected | `iphone14-inkling-smol-switches.jsonl` |
| GPU routing (`INK_GPU_ROUTE=1`) | **9.06–9.51 tok/s**, stays nominal | 6.2 tok/s | lossy (see the Mac quality row) | `…-switches.jsonl`, `…-sustained.jsonl` |
| Profiling (`INK_PROF=1`) | slows decode to 1.0 tok/s | — | diagnostic: experts take about 54% of GPU time, QKV 21% | `…-switches.jsonl` |

**What the phone numbers show:**
- With smol-metal, storage reads are no longer the limit. Going from a 1 GiB to a 2 GiB cache cut reads per token from 171 MB to 59 MB, but decode stayed at about 0.41 s per token.
- The limit is 48 GPU→CPU synchronizations per token: read the router, look up the cache, start the reads, then resume.
- GPU routing removes those syncs and runs at about 110 ms per token, the GPU's real ceiling. The exact path's waiting also seems to drive the heat.

## Possible, not yet tested (ranked)

| # | Idea | Exact? | Expected | Evidence and source | Status |
|---|---|---|---|---|---|
| 1 | **Skip only low-weight misses.** Skip a missing expert only when its routing weight is under τ, and load it in the background for later tokens. τ=0 is exact, τ=1 is GPU routing. | dial | quality-controlled speed | smol-metal `INK_DEFER`; GPU routing's damage came from dropping *heavy* experts too | **running on the Mac: τ = 0.05, 0.12** |
| 2 | **Event-chained exact GPU pipeline.** One GPU pass per token. At each layer the GPU publishes its picks; a CPU thread waits on a Metal event and issues MTLIO reads only for misses; the GPU waits on that event only for visits with a miss. Combined with #1 as the threshold. | yes (τ=0) | 5–7 tok/s exact; less heat | GPU ceiling of about 110 ms per token from GPU routing; about 51% of visits have no miss at a 92% hit rate. Nobody has published this pattern working (survey) | next build |
| 3 | GPU-side cache lookup with indirect dispatch: no CPU at all when every expert hits | yes | part of #2 | ferrum-kernels pattern | with #2 |
| 4 | Encode ahead and commit without waiting (flash-moe style): pre-encode layer L+1 while L runs | yes | removes CPU encode time | flash-moe measured about 0.01 ms per layer of CPU work; AiiStream found the GPU idle 41% of the time from per-layer sync | with #2 |
| 5 | Predict the next layer's experts and prefetch them (`INK_PREFETCH_K`, `INK_COACT_PF`) | yes | +0–70% | AiiStream +72.6% (exact, mlx); flash-moe and BigMoeOnEdge got slower from bandwidth contention; smol's author rejected it on Mac SSDs. Untried on the phone | try on the phone with capped reads |
| 6 | Protect looped-layer experts in the cache (`INK_CORE_PIN`, `INK_PRIOR_CORE`). Layers 6–17 are 36 of the 48 visits. | yes | higher hit rate | Inkling-specific | open |
| 7 | Warm the cache at load from our routing log (popular experts first) | yes | removes the cold start | `inkling-bonsai-expert-routes.jsonl.gz` | open |
| 8 | Pack each expert as one contiguous blob (smol `.inkpack`; "LLM in a Flash" bundling) | yes | fewer, larger reads | Swiftlet, flash-moe | open; check `.inkpack` supports Bonsai's types |
| 9 | Compute some cached experts on the CPU or AMX alongside the GPU (`INK_CPU_EXPERTS`) | yes | +10–25% once the GPU is the limit | smol's M1 path | after #2 |
| 10 | Thermal-aware pacing in smol mode | n/a | sustained speed | llama.cpp pacing worked | after #2 |

**Ruled out, with reasons:**
- **Apple Neural Engine:** needs static Core ML graphs, can't read IQ2 / Q2_0 formats, and can't follow per-token expert routing. No MoE results exist from ANEMLL or NPUMoE.
- **Speculative decoding with streamed experts:** we measured it slower when exact, as did flash-moe and SwiftLM.
- **Page-cache hints:** `F_RDADVISE` and `madvise` both lost on the phone.
- **mlock-based caches:** lost on the phone; and a locked 2 GiB cache collapses decode.
- **App-level LRU of file pages:** slower in our runs and in SwiftLM's.
- **Lossy expert skipping or pruning without a threshold:** GSM8K 21/30; the MAPLE prune broke the model.
- **Cutting loop passes:** breaks the model.

## Ecosystem survey (2026-12-09)

Read-only review of public repos. Numbers are each project's own.

| Project | Device and model | Result | Core technique | Exact? |
|---|---|---|---|---|
| [flash-moe](https://github.com/danveloper/flash-moe) + [Anemll/Flash-iOS](https://github.com/Anemll/Flash-iOS) | iPhone 17: Qwen3.5-35B-A3B 5.5 tok/s; M3 Max: 397B 4.4–5.7 tok/s | parallel `pread` into repacked expert files, OS page cache, no waiting on GPU commits | no (4/2-bit tiering) |
| [AiiStream](https://github.com/apirathaiya/aiistream-q3.6) (Apache-2.0) | M5 16 GB: Qwen3.6-35B 15.0 vs 8.74 tok/s | next-layer expert prediction and prefetch; token-identical | yes |
| [SwiftLM](https://github.com/SharpAI/SwiftLM) (MIT) | 32 GB Mac: 14.1 tok/s | speculative `pread` of the previous token's experts (70% hit); about 48 evals per token | yes, except its top-k option |
| [Swiftlet](https://github.com/leonickson1/Swiftlet) (Apache-2.0) | iPhone 17: about 1 tok/s, 2.5 GB | fixed-stride packing, one `pread` per expert, LRU | yes |
| llama.cpp [PR #25294](https://github.com/ggml-org/llama.cpp/pull/25294) (open) | 2.4× over mmap + `--cpu-moe` | slot cache, async I/O pool, decaying-hotness eviction | claimed; long-run divergence reported |
| llama.cpp [#20757](https://github.com/ggml-org/llama.cpp/issues/20757) | M3 Pro: Metal slot pool halved speed | per-layer cross-backend sync | warning |
| [BigMoeOnEdge](https://github.com/Helldez/BigMoeOnEdge) | Android 12 GB, gpt-oss-120b 1.3 tok/s | O_DIRECT dense weights into anonymous memory (6× less compute stall); depth-4 prefetch hurt | yes |
| ferrum-kernels / moeflux (Rust) | — | GPU top-k with indirect dispatch; deferred commits | yes |

Takeaway: the projects with the biggest exact gains attack the same per-layer synchronization we measured, or hide reads behind compute. None has published a working MTLSharedEvent / MTLIOCommandBuffer chain.

## How to reproduce

- **Mac smol-metal:**
  - Clone `hyperionaidev/smol-metal` at `7fb7f29`, apply `smol-metal-inkling/smol-metal-bonsai-patches.patch`, and build against llama.cpp b12977 (`cmake -B build -DLLAMA_DIR=...`).
  - Tools: `smol-check`, `smol-server`, `ink-vs-llama` (parity) and `ink-spec` (drafter).
- **iPhone app:** `iphone-inkling-bench-app/` (XcodeGen).
  - Copy the patched smol-metal `src/` and `include/` to `vendor/smol/`, and `build/shaders/{ggml_mv,inkling2}.metal` to `SmolShaders/`.
  - The app links the llama.cpp b13083 xcframework, which provides ggml and gguf; the headers match b12977 for every symbol smol-metal uses.
  - Run with `smolrun.sh <build-dir> "tag cacheMB ioThreads ubatch mlock [INK_X=..,..]"` and `TOK=<n>`.
  - The receipts are `bonsai-speed-<tag>.jsonl`.
- **Quality:** `compare.py --effort low` against any OpenAI-style server, then `multi_if_phone.py`.

## 2026-12-09 results: cache-miss middle ground and comparison model (Mac, M1 Pro)

Bonsai IQ2_XXS on smol-metal, 2 GiB expert cache, low effort, 4,096-token cap. Speeds were measured with other models sharing the GPU, so only quality is comparable.

| Mode | GSM8K | Multi-IF strict |
|---|---|---|
| Exact (CPU routing) | 29/30 | 4–7/9 (near-tie sensitive) |
| `INK_GPU_ROUTE=1` (skip every miss) | 21/30 | 5/9 |
| `INK_DEFER=0.05` (skip misses under 5% of routing weight) | 29/30 | 7/9 |
| `INK_DEFER=0.12` | 27/30 | 7/9 |
| `INK_GPU_ROUTE=1 INK_CPU_RESCUE_TAU=0.10` (GPU routing; CPU computes misses at or above 10% exactly) | 28/30 | 7/9 |
| `INK_GPU_ROUTE=1 INK_CPU_RESCUE_TAU=0.05` | 27/30 | 4/9 |

- CPU rescue already exists in smol-metal. GPU routing signals an `MTLSharedEvent`; P-core threads compute the rescued experts, reading from the RAM cache or the SSD; the GPU waits on `ev_cpu` for that layer only. Local Inkling found it in a review of the smol-metal README.
- Rescue at 10% and defer at 5% both match exact quality. The rescue and defer differences at 5% vs 10% fall within this suite's near-tie noise.
- Next on the phone: speed and heat of `INK_GPU_ROUTE=1 INK_CPU_RESCUE_TAU=0.10` against exact (2.4 tok/s) and GPU routing (9.1–9.5 tok/s). Risk: the CPU waits for the GPU in a busy-spin loop, which may cost heat on the A16.

### Comparison model: Nanbeige4.3-3B replaces LFM3-1.7B

llama.cpp b12977 Metal, Q4_K_M, default thinking, same harness.

| Model | GSM8K | Multi-IF (completed turns) | Decode (GPU shared) |
|---|---|---|---|
| Nanbeige4.3-3B | 27/30 | 6/6 of 9 | 13.9 tok/s |
| LFM3-1.7B | 25/30 | 4/4 of 9 | 48.4 tok/s |

Both models stopped Multi-IF early when a thinking turn hit the 4,096-token cap. The app now defaults Nanbeige to thinking off for benchmarks.

### Long context (queued)

Inkling 2 Mini supports a 1,048,576-token context. Only 4 of its 24 layers use global attention; the rest use 1,024-token sliding windows. The KV cache is about 30 KB per token at Q8_0: about 7.5 GB at 256K and about 15 GB at 512K. `tools/ink_longctx.mm` plants three facts at 10%, 50% and 90% depth and asks for them back. At 8K it recalled 3/3 with a 3.0 GB peak. The 32K–512K ladder is held until the Mac is idle.

### Phone: CPU rescue at 10% (2026-12-09)

iPhone 14 Pro, Bonsai, 2 GiB cache unlocked, io 4, ubatch 64, 48 tokens, thermal nominal throughout. Receipts: `iphone14-inkling-smol-rescue.jsonl`.

| Mode | Decode | Hit rate | Decode SSD read | GPU time |
|---|---|---|---|---|
| Exact | 2.72 tok/s | 83.8% | 2.92 GB | 9.1 s |
| GPU routing + CPU rescue ≥10% | 2.29 tok/s | 77.9% | 3.75 GB | 21.5 s |
| GPU routing (skip every miss) | 9.32 tok/s | 74.7% | 1.55 GB | 5.5 s |

Rescue is slower than exact on the phone, for two reasons:
- Each rescued miss is read from SSD synchronously on the CPU (`io.run_all` into `rescue_gu_buf`) while the GPU waits on `ev_cpu`.
- Rescued experts never enter the expert cache, so the same experts miss again, and the hit rate drops.

Rejected as shipped. A rescue worth trying needs both of these changes:
1. Issue rescue reads through the cache's async IO and insert the experts into the cache.
2. Start those reads before the layer that needs them, for example by predicting from the previous loop visit's routing, since layers 6–17 repeat 3×.

The sustained 256-token rescue run did not start, because the phone was locked.

### Phone: cached rescue (`INK_RESCUE_V2=1`), 2026-12-09

The patch: the GPU computes every cached expert, the CPU computes only rescued (missing, ≥ tau) experts, and rescued experts are kept in a 48-expert CPU RAM cache so later loop passes reuse them.

| Mode, 48 tokens | Decode | CPU per token |
|---|---|---|
| Exact | 2.72 tok/s | — |
| Rescue ≥10%, original | 2.29 tok/s | 48 experts, 332 ms compute; 17 SSD rescues, 314 ms IO |
| Rescue ≥10%, cached (v2) | 1.44 tok/s | 19.4 experts, 448 ms compute (about 23 ms each); 11 SSD rescues, 432 ms IO; 33% rescue-cache hit rate |

Rejected. On the A16, each rescued expert costs 20–40 ms of synchronous read plus CPU compute while the GPU waits. With 17–19 rescues per token, CPU rescue cannot beat exact mode, whatever the caching.

Next candidate on the phone is `INK_DEFER=0.05`: skip misses under 5% of routing weight, and load the rest through the normal async path. On the Mac it matched exact quality (GSM8K 29/30, Multi-IF 7/9). Its phone speed is untested.

The 20% rescue and the 256-token heat runs did not start, because the phone auto-locked.

### Phone: low-weight skip (`INK_DEFER`), 2026-12-09

iPhone 14 Pro, Bonsai, 2 GiB cache unlocked, io 4, ubatch 64. Receipts: `iphone14-inkling-smol-defer.jsonl`. Mac quality is from the table above.

| Mode | Tokens | Decode | Hit rate | Thermal | Mac GSM8K / Multi-IF |
|---|---|---|---|---|---|
| Exact | 48 | 2.42–2.72 tok/s | 84% | nominal | 29/30, 4–7/9 |
| Exact | 256 | 1.48 tok/s | — | **serious** | — |
| `INK_DEFER=0.05` | 48 | 2.40 tok/s | 83% | nominal | 29/30, 7/9 |
| `INK_DEFER=0.05` | 232 (ended) | **2.99 tok/s** | 91% | **nominal** | 29/30, 7/9 |
| **`INK_DEFER=0.12`** | 48 | **4.27 tok/s** | 88% | nominal | 27/30, 7/9 |
| `INK_GPU_ROUTE=1` | 48 / 256 | 9.3 / 9.5 tok/s | 75% | nominal | 21/30, 5/9 |

- **Defer 5%:** exact-level quality. It doubles sustained speed over exact (2.99 vs 1.48 tok/s) and stays cool, because the skipped low-weight misses cut sustained SSD traffic.
- **Defer 12%:** +60–75% over exact at 48 tokens, with a small GSM8K cost (−2/30).
- **Next:** defer 12% sustained (heat), and defer 8% as the midpoint. Defer 5% is the new exact-quality phone default.

Follow-up runs on the same setup:

| Mode | Tokens | Decode | Hit rate | Thermal |
|---|---|---|---|---|
| `INK_DEFER=0.08` | 48 | 3.29 tok/s | 85% | nominal |
| `INK_DEFER=0.12` | 178 (ended) | **4.11 tok/s** | 95% | **nominal** |

Defer 12% holds 4.1 tok/s through a long answer without heating: 2.8× exact's sustained 1.48 tok/s. 8% has not had a Mac quality run.

### Local Inkling's review of smol-metal (2026-12-09)

Local Inkling 2 Mini (Bonsai on smol-server, 32K context) read the smol-metal docs, research notes and 112 `INK_*` switches in 15 chunks. It returned 50 findings against our 9 needs. Each was checked against `ink_engine.mm`.

- **Exist and are verified in code:**
  - MTLIO → MTLSharedEvent streaming;
  - GPU routing (`INK_GPU_ROUTE`) with CPU rescue (`INK_CPU_RESCUE_TAU`);
  - defer (`INK_DEFER`);
  - cache-prior routing bias (`INK_CACHE_PRIOR`), which favours a resident expert of similar rank over a miss;
  - miss substitution ratio (`INK_MISS_SUB`, `INK_MISS_MIN_RES`);
  - top-p and probability-tau pruning (`INK_TOP_P`, `INK_PROB_TAU`);
  - prefetch switches (`INK_PREFETCH_K`, `INK_COACT_PF`, `INK_PF_PRIO`, `INK_GPU_PF_ROUTE`);
  - early commit;
  - the DSpark drafter.
- **Research notes only, not implemented:** HOBBIT-style low-precision substitution on a miss, draft-router or next-layer expert prediction, and hot/cold per-expert bit allocation. Inkling labelled several of these as features. Read its output as "mentioned in the repo", not "implemented".
- **Verdict on Inkling as a reviewer:** useful for finding things. The CPU-rescue lead came from its first answer. It does not separate implemented from proposed, so every claim needs a grep.
- **Untested on the phone and worth trying next:** `INK_CACHE_PRIOR` (prefer cached experts at routing time, rather than skipping), combined with `INK_DEFER=0.05`; and `INK_PREFETCH_K` / `INK_COACT_PF`.

### Phone: cache prior plus defer 5% (2026-12-09, 48 tokens, nominal thermal)

| Mode | Decode | Hit rate |
|---|---|---|
| `INK_DEFER=0.05` | 2.40 tok/s | 83% |
| + `INK_CACHE_PRIOR=0.02` | 3.50 tok/s | 86% |
| + `INK_CACHE_PRIOR=0.05` | **3.94 tok/s** | 87% |
| + `INK_CACHE_PRIOR=0.10` | 3.95 tok/s | 87% |

Cache prior adds a bonus to cached experts in the routing score, so a resident expert of similar rank wins over a miss. At 0.05 it is +64% over defer alone, with coherent text that diverges from exact after a few words. The Mac quality run (GSM8K, Multi-IF) for `INK_DEFER=0.05 INK_CACHE_PRIOR=0.05` is queued.

### Phone, in Inkling Studio: llama.cpp vs smol-metal on long answers (2026-12-09)

Same prompt, temperature 0, 256-token cap, both runs starting at nominal heat (app commit ac7aa88).

| Engine | Tokens | Write | Prompt read | Peak heat |
|---|---|---|---|---|
| llama.cpp (CPU only, 4 threads, mmap, no mlock or pinning) | 231 | 2.08 tok/s | 1.9 tok/s | fair |
| smol-metal, defer 0.05 | 233 | 2.38 tok/s | 6.0 tok/s | fair |

The earlier 3.16 tok/s from llama.cpp at 48 tokens was a short-run effect. smol-metal is ahead on long writing and 3× on prompt reading. The in-app smol figure is below the probe app's 2.99 tok/s; that gap is unexplained and may be app overhead or the different prompt.

### Cache prior keeps exact quality (Mac, 2026-12-09)

`INK_DEFER=0.05 INK_CACHE_PRIOR=0.05`, Bonsai, smol-metal, 2 GiB, low effort: **GSM8K 29/30, Multi-IF 7/9.** That is the same as exact and as defer 0.05 alone. Mac decode median 14.8 tok/s (GPU partly shared).

**New phone default:** `INK_DEFER=0.05 INK_CACHE_PRIOR=0.05`, 3.94 tok/s at 48 tokens (stayed nominal). Its 300-token chat estimate is about 77 s, against a 90 s target. The in-app response-time run on the phone is next.

Mac cache size, 300-token chat end to end, GPU shared with another run (to be re-measured quiet): 2 GiB 28.3–32.4 s; 6 GiB (all experts resident) 21.1–27.6 s, improving as the cache filled.

### Mac: a 6 GiB, all-resident expert cache is the new default (quiet Mac, 2026-12-09)

300-token chat answer, low effort, end to end, 4 runs each (`mac-inkling-smol-cache-response.txt`):

| Cache | End to end | First token | Decode |
|---|---|---|---|
| 2 GiB | 30.6–47.5 s | 1.35–2.52 s | 6.6–10.3 tok/s |
| **6 GiB** | **16.5–20.5 s** | 0.56–2.17 s | **16.4–19.6 tok/s** |

With all 5.54 GiB of experts resident, decode stops depending on SSD reads and on memory pressure from other apps. 6 GiB passes the Mac chat target (≤ 30 s) with room to spare; 2 GiB is borderline. The Mac has the RAM (32 GB), so smol-metal on the Mac should use `--cache-mib 6144`. This also makes speculative verify IO-free on the Mac, which is a precondition for prompt-lookup drafting.

### Phone heat: Inkling alone does not reach serious (iPhone 14 Pro, 2026-12-10)

Each setting ran four ~174–247-token answers back to back, with launch-to-launch gaps of a few seconds. Every setting started at nominal heat, checked every 30 s with a heat-only launch of the probe app. Receipts: `iphone14-inkling-smol-heat.jsonl`.

| Setting | Decode per answer | Tokens at serious | Peak heat |
|---|---|---|---|
| defer 0.05 + prior 0.05, 4 read threads | 3.10 / 3.57 / 3.44 / 4.32 tok/s | 0 | fair |
| defer 0.12 + prior 0.05, 4 read threads (*) | 3.75 / 3.96 / 3.92 / 3.18 tok/s | 0 | fair |
| **defer 0.05 + prior 0.05, 2 read threads** | **4.12 / 4.43 / 3.94 / 3.40 tok/s** | **0** | fair once, back to nominal by the end |

- (*) The app session installed a build on the phone during this setting's runs, so this row may be disturbed (more likely slower and warmer, not cooler).
- None of the three reached serious. The app's earlier Response-time heat FAIL most likely came from a warm start, so the app now waits for nominal heat before that test.
- 2 read threads was no slower than 4, and on this run slightly faster and cooler: fewer parallel SSD reads, with the same hit rate. That's one run per setting, so it's a lead to confirm in the app.
- On longer answers the 12% skip gives no clear speed win over 5% (its 48-token 4.27 tok/s didn't hold up), and it costs GSM8K (27/30 vs 29/30). Stay at 5%.
- Busy-waiting isn't the heat source: smol-metal spins the CPU only while experts run on the CPU, which the phone default doesn't do.

### Engines and models looked at but not run (2026-12-10)

- **BaseRT (basecompute):** it supports the M1 and has an Inkling 2 converter, but its engine ships only as a closed, prebuilt `libbaseRT.dylib`; the repo holds the converter, headers and bindings. Skipped at the user's call, since our rule is engines built from source.
- **tinygrad:** no Apple Silicon LLM benchmark shows it ahead of MLX or llama.cpp, and it has no Inkling support. Kernel experiments only.
- **smolmaxxing:** a patched llama.cpp that streams MoE experts from flash on Android CPUs. It confirms our approach: its expert "pool" is our cache, and its routing bias is our cache prior (misses halved for +0.7% perplexity). Its Qwen3.6-35B-A3B phone GGUF (12.3 GB) reaches 4.9–5.7 tok/s on a 2022 mid-range Android phone. That makes it a phone challenger to Inkling, and it's queued for the bake-off.

### JetBrains Junie Local: Inkling at 500K context (read 2026-12-10)

Source: [JetBrains blog, 3 Dec 2026](https://blog.jetbrains.com/junie/2026/12/inkling-2-mini-junie-local/). Code: [JetBrains-Hardware/llama.cpp `inkling2-mini-500k`](https://github.com/JetBrains-Hardware/llama.cpp/tree/inkling2-mini-500k), 141 commits on top of llama.cpp. The algorithm is written up in `docs/development/kvq-algorithm.md`.

- **What they did:**
  - Keep a 2-bit-key, 1-bit-value ("K2V1") copy of the KV cache on the GPU, and the full Q8 cache in RAM.
  - Two layers before each global-attention layer, predict the 1,024 most-attended positions and prefetch their Q8 rows.
  - Compute exact attention on those rows and approximate attention on the rest.
  - Keep a 4,096-row LRU of hot rows per layer.
- **Quality:**
  - Matches the full Q8+BF16 reference's top-1 token 97.8% of the time (KLD 0.008), and holds flat from 32K to 384K.
  - Terminal-Bench 2.1: 44/88, against 40/88 for stock llama.cpp.
  - Their weights are unsloth UD-Q3_K_XL.
- **Speed:**
  - RTX 4090: 106 tok/s decode at 64K, 76 at 384K.
  - On unified memory (DGX Spark) at 384K: 2.15× decode and 3.2× prefill over stock llama.cpp, because each token reads far less KV data.
- **For us:**
  - It's the answer to our context ladder. Our decode fell from 6.1 tok/s at 32K to 2.9 at 128K, because every token reads the whole global-attention KV. Their method makes that read almost constant.
  - Their branch is mostly CUDA: 38 CUDA files against 6 Metal files, and "tested only on Nvidia". The K2V1 kernels would need porting to Metal, in llama.cpp's Metal backend or in smol.
  - The faster prefill comes from attention-kernel work that applies to a normal cache too. That's the other half of our 256K problem, where prefill took hours.

## Prime LoRA on Bonsai: rejected (2026-12-10)

nokeepai's Prime LoRA (r32, trained to cut over-thinking on the full-precision model) was converted with our Rosetta converter and loaded into llama.cpp b12977 on top of Bonsai IQ2_XXS. The Mac had only this test running, but mlx-serve was still holding 16 GB during the base arm, so times compare only within this A/B. Effort was low, temperature 0, with a 4,096-token cap per step.

| Bonsai, llama.cpp | Agent tasks (20) | Total time | Steps that hit the 4,096-token cap | GSM8K (30) |
|---|---|---|---|---|
| Without Prime | **18/20** | **19.5 min** | 0 | 29/30 (median 215 tokens) |
| With Prime | 14/20 | 52.8 min | 4 | 29/30 (median 173 tokens vs 215) |

- On log-triage, doc-extract, csv-join and write-a-tool, Prime thought for about 9.5 minutes each and never issued a command. Without Prime, Bonsai passed all four in under a minute each.
- With Prime, env-vars ended early: the model said DONE before the job was finished.
- On the tasks Prime passed, it used about the same tokens and time as base. At low effort Bonsai already writes short answers, so there is no over-thinking for Prime to cut.
- Receipts: `agenteval/prime-ab-base.jsonl`, `agenteval/prime-ab-prime.jsonl`.

## MoL-Hybrid decode (3-pass prompt, 1-pass writing): rejected (2026-12-10)

callmejie6's MoL-Hybrid-3 reads the prompt with all 3 loop passes, then writes every token with 1 pass that reads the pass-3 memory. It claims a 2.19× decode speedup with quality matched on four small suites. We built it into smol-metal as `INK_DECODE_PASSES=1`: written tokens use pass-1 compute on the pass-3 attention and convolution slots, and the next turn re-reads them with 3 passes. We compared it with exact 3-pass decoding on the same Bonsai IQ2_XXS, with defer 0.05, cache prior 0.05, a 6 GiB cache, effort low and temperature 0, with the Mac idle apart from this test.

| smol, Bonsai | 300-token answer | Agent tasks (20) | Total agent time | GSM8K (30) | Multi-IF strict (9) |
|---|---|---|---|---|---|
| Exact | 15.1–16.0 s | **19/20** | **9.6 min** (median 22 s per task) | **29/30** | **7/9** |
| Hybrid | **10.6–11.3 s** | 14/20 | 27.3 min (median 73 s) | 0 of the first 11 | 2/9 |

- Writing was 1.42× faster, not 2.19×: prompt reading, attention and the output head don't shrink.
- Answer quality collapsed:
  - GSM8K arithmetic slips: a 3/8-of-a-day question answered 63 instead of 189.
  - Format drift: `#### 63 hours` where the format asks for a bare number.
  - Duplicated code blocks.
  - Answers stopped before the job was done.
- On agent work it is a net loss. The weaker steps add retries, so the 20 tasks took 2.8× as long as exact.
- The blog's tests used 10-token answers and suites of 8–30 items, which don't expose this.
- The code stays in smol behind its switch, off by default. A confidence-gated version (1 pass by default, 3 passes when the model is unsure) is possible but low priority.
- Receipts: `receipts-molhybrid/`.

## Model bake-off on the M1 Pro, llama.cpp b12977 (2026-12-10)

Every model ran on the same engine, one at a time, with the Mac otherwise idle. Settings: effort low where the model has it, temperature 0, 32K context. Agent tasks used our 20-task eval with bash blocks; the speed test was a 300-token streamed answer. GSM8K and Multi-IF ran 4 requests at a time, which affects only their times, not their scores.

| Model | File | 300-token answer | Agent tasks (20) | Total agent time | GSM8K (30) | Multi-IF strict (9) |
|---|---|---|---|---|---|---|
| Inkling 2 Mini, Bonsai IQ2_XXS | 7.7 GB | 18.2–19.1 s | 18/20 | 19.2 min | 29/30 | **7/9** |
| Shrunky-Balanced 18B (Inkling, compressed) | **6.1 GB** | 18.1–18.8 s | **20/20** | **13.4 min** | 29/30 | 3/9 |
| Gemma 4 26B-A4B UD-IQ2_M | 10.0 GB | **8.8–8.9 s** | 3 of 4, stopped | about 165 s per task | — | — |
| Inkling LA-REAP-64E IQ4_XS | 7.7 GB | 18.3–19.1 s | 0 of 4, stopped | runaway thinking | — | — |

- **Shrunky** won the agent tasks and tied on GSM8K. Its Multi-IF loss came from one runaway: the first turn of conversation 1582 thought until the 4,096-token cap with an empty answer, which voids all three turns of that conversation. It also missed formatting checks in conversation 3204. Multi-IF has only 3 conversations here, so this needs a larger instruction-following test before Shrunky replaces Bonsai.
- **Gemma 4** writes twice as fast (4B active parameters, no loops), but at its default thinking level it used 1–12K tokens per step. It was slower per task and failed env-vars by thinking without ever issuing a command.
- **LA-REAP-64E:** pruning to 64 experts broke it for agent work, consistent with the MAPLE prune result.
- **Not run:** gpt-oss-20b and Qwen 3.6 35B-A3B (the user expected both to lose, and the files were deleted to make room); Qwen 4 (a 32 GB GGUF; the user skipped it).
- Receipts: `receipts-bakeoff/`.

### Layer-specific A16 tuning references

Keep all three visits to each looped layer during the next timing probes. The earlier two-pass and hybrid results both lost answer quality. The current A16 test keeps the checkpoint and prompt fixed while measuring each prefill microbatch, including requested expert bytes, time spent waiting for reads, and time to first visible text. An opt-in candidate switches off speculative contiguous reads while retaining demand reads. [Matched A16 prompt and thermal result](iphone14-bonsai-smol-multi-if.md)

The prefetchable Inkling store uses separate per-layer expert files, calibrated 4-bit resident projections for its phone-small profile, and NVFP4 copies of physical layers 20–23. Its author reports data for iPhone 15 Plus and tests agreement with the original engine. For the existing Bonsai GGUF, the smallest transferable experiment is improving which expert reads enter the cache or overlap GPU work while holding routing, weights and all loop passes fixed. The A16 measurements should establish whether this saves time before trying a new file format. [Prefetchable Inkling store](https://huggingface.co/jalenluorion/Inkling-2-Mini-prefetchable-store)

## Shrunky on smol, MTPLX, verify and the M4 mini (2026-12-10)

All agent numbers are the 20-task agenteval suite (bash blocks unless noted), one GPU job at a time.

### Shrunky-Balanced-18B on smol-metal (M1 Pro)

smol now runs 96-expert models: build with `-DINK_N_EXPERT=96 -DINK_N_FF=1024` (CXX and OBJCXX flags), and the routing
shaders get the real expert count at load. Shrunky's Q4_K embedding was converted to Q8_0
(`Shrunky-Balanced-18B-embdQ8.gguf`, 6.31 GB). **Speculative suffix decoding is still broken for 96 experts** (garbage
output); run with `SMOL_SUFFIX_SPEC=0`.

| Shrunky | Agent tasks | Median | Total | GSM8K | Multi-IF | 300-token answer |
|---|---|---|---|---|---|---|
| smol, no speculation | 20/20 | 24 s | 11.3 min | 28/30 | 6/9, no runaways | 14.7–16.2 s |
| smol, 1,024-token thinking budget | 20/20 | 25 s | 11.5 min | 28/30 | 6/9 | 15.1–16.2 s |
| llama.cpp (bake-off) | 20/20 | ~40 s | 13.4 min | 29/30 | 3/9, runaways | 18.1 s |

The Multi-IF runaways were llama.cpp, not the model.

### Thinking budget in smol-server

Per request `thinking_budget` (or `reasoning_budget`, `max_thinking_tokens`), or `INK_THINK_BUDGET` for a server default.
When the budget runs out, smol writes Strata's wrap-up line ("I have thought about this long enough; time to give my
answer.") and closes the thinking (`INK_THINK_WRAPUP=0` for a bare cut). Usage reports `thinking_forced`. At 1,024 tokens it
cost nothing on Shrunky (table above); at 128 tokens it costs accuracy (4-question probe: bare cut 2/4, wrap-up 3/4).

### Inkling 4-bit on MTPLX (M1 Pro)

| MTPLX, `inkling-mtplx-bare-speed` (17 GB) | Agent tasks | Median | Total | GSM8K | 300-token answer |
|---|---|---|---|---|---|
| multi-token drafting | 20/20 | 18 s | 7.7 min | 27/30 | 16.1–16.9 s (222 tokens) |
| one token at a time | 20/20 | 19 s | 7.6 min | | 15.6–16.4 s |
| native tool calls | 19/20, 0 broken | 27 s | 9.0 min | | |

Fastest agent setup on this Mac. Drafting gave no speedup on the M1 Pro; the gain is the full 4-bit model wasting fewer
steps. Needs 17 GB, so not for a 16 GB machine.

### Harness verify step (`agenteval --verify`)

| With verify | Agent tasks | Total | Without verify |
|---|---|---|---|
| Bonsai, smol | 19/20 (missed receipt-medians: repeated one broken script to max steps) | 20.6 min | 19/20 (missed env-vars), 9.6 min |
| Shrunky, smol | 20/20 | 16.9 min | 20/20, 11.3 min |

Verify fixes the env-vars comment trap but adds 50–100% time. Not on by default. `--nudge` (tell the model when an
identical failing command repeats) targets the receipt-medians loop; measured in the harness bake-off below.

### M4 mini (16 GB, base M4) as the server

`techmores-Mac-mini-3` (192.168.222.222, user `techmore`), smol and llama.cpp b12977 built with a venv cmake.

| Shrunky on smol | Agent tasks | Median | Total | 300-token answer |
|---|---|---|---|---|
| M4 mini, 16 GB | 19/20 (env-vars) | 24 s | 13.1 min | 14.5–15.2 s |
| M1 Pro, 32 GB | 20/20 | 24 s | 11.3 min | 14.7–16.2 s |

Same speed per token as the M1 Pro, about 20 tok/s, with 47% of memory free. Good enough to be the always-on server.

### Hermes Agent as the harness (Shrunky on smol, M4 mini)

20/20, median 62 s, 23 min total: more careful than agenteval (passes env-vars and receipt-medians) but about 2.5×
slower. The first Hermes run's 0/20 was the test sandbox blocking Hermes's control socket, fixed in `hermes_eval.py`.
