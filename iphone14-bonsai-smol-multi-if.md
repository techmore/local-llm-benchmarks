# Bonsai IQ2_XXS on iPhone 14 Pro · Multi-IF

Inkling Studio saved **0/9 completed visible replies**, with **no strict accuracy estimate**. Zero individual checks were eligible. The full plan contained nine turns and 27 checks. The terminal reason was **ThermalRework**. Suite wall time was 128.9 seconds.

The first turn reached visible text in **98.02 s**. Its interrupted decode emitted eight tokens over 28.21 seconds (0.28 tokens/s) after 97.88 seconds of prefill for 111 fresh tokens. The app recorded 32.78–40.03 seconds at serious or critical heat, with a 4.67-second maximum sampling gap. The measured peak category was serious. Eight turns remained unrun.

| Conversation / turn | Native finish | New prompt tokens | Generated | Prefill (s) | First visible (s) | Decode (tok/s) | Strict checks | Observed serious/critical (s, lower–upper) |
|---|---|---:|---:|---:|---:|---:|---|---:|
| 1582:0:en/1 | cancelled | 111 | 8 | 97.88 | 98.02 | 0.28 | Ungraded | 32.78–40.03 |
| 1582:0:en/2 | Unrun | — | — | — | — | — | — | — |
| 1582:0:en/3 | Unrun | — | — | — | — | — | — | — |
| 2268:7:en/1 | Unrun | — | — | — | — | — | — | — |
| 2268:7:en/2 | Unrun | — | — | — | — | — | — | — |
| 2268:7:en/3 | Unrun | — | — | — | — | — | — | — |
| 3204:2:en/1 | Unrun | — | — | — | — | — | — | — |
| 3204:2:en/2 | Unrun | — | — | — | — | — | — | — |
| 3204:2:en/3 | Unrun | — | — | — | — | — | — | — |

## Reproduction

One iPhone 14 Pro (A16) ran Bonsai QAT v2 Mobile IQ2_XXS (7,664,593,536-byte GGUF) with the Studio smol-metal engine. It used a 2 GiB expert cache, two readers, miss-defer 0.05, cache prior 0.05, four CPU threads, mlock off, batch 32, ubatch 64 and 2,048-token context. Thinking off directly opened the answer channel. Greedy decoding had a 256-token ceiling. Studio loaded the model in 2.770 seconds after nominal preflight. The suite copied run settings in memory and retained the original conversations, saved preferences and prior receipts.

The nine prompts, their order, the baseline system instruction and the three conversation boundaries match the Qwen pilot. Studio continued the runtime session within each conversation. Full completed visible replies went to the pinned upstream strict scorer. Qwen Q8 passed 3/9 turns and 20/27 checks. Different checkpoints, runtimes and chat templates qualify the comparison. [Qwen Q8 benchmark](iphone14-multi-if.md)

A timer sampled the iOS thermal state approximately every 250 ms during each generation and its recovery. Each stage stops once its lower bound on cumulative serious/critical time exceeds 30 seconds. Transitions and sampling gaps above two seconds count only toward the upper bound. The stage remains open during post-reply cooling while serious/critical, with at least 30 seconds of recovery on the final turn. Wall time starts at suite entry and includes nominal preflight, model load, generations and recovery. First-visible timing uses the application callback and excludes model load. Native decode rate divides generated tokens by native decode seconds.

Studio source base `02aa58b9ef62070773675aff6fffa76aad90d3c5`. Signed diagnostic executable SHA-256 `ef452b498e4044e96b1180d97abff348848417edc85edab671a6b2ec34326b59`. [Suite source](inkling-studio-app/App/BonsaiComparison.swift) · [Measured rows and grades](iphone14-bonsai-smol-multi-if.json) · [Full completed replies](iphone14-bonsai-smol-multi-if-replies.jsonl) · [Official scoring driver](multi_if_phone.py)

## Why the refrigerator result differs

The historical probe's four 37-token prompts had 5.96 s median prefill and 4.03 tokens/s median decode. It used 1,024 context, one native eval per prompt and a sequential full-model SHA-256 pass before each load. The present Studio run used 2,048 context and called eval twice for 64 and 47 tokens. The smol branch uses llama.cpp for vocabulary and initializes a separate Metal engine. Initialization failure returns an error. The app receipt identified smol-metal and a 3.729 GB sampled footprint. The cached and uncached expert lookup counts recorded across this interrupted turn were 7,591 and 7,133. Per-phase disk reads and timings for each separate eval were unavailable. File-cache warming, prompt structure, engine wrapper, context length and thermal throttling remain confounded. The model filename and 7,664,593,536-byte size matched the installed Studio profile. Its expected SHA-256 is `7f6716b2c1afcd00cedf3ca49e2ac61c19074c7eea01f81ab2e4498968d40529`; this run did not rehash the phone file. [Historical thermal probe](iphone14-inkling-smol-heat.jsonl) · [Native Studio bridge](inkling-studio-app/Bridge/InkBridge.mm)
