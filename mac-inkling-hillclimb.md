# Inkling 2 Mini hill climb on the M1 Pro, round 1: speed baseline, oQ2.5e, nanoattention, LFM3 reference

Published 2026-12-09. Raw rows: `mac-inkling-hillclimb-raw.jsonl` (speed summaries with every prompt, all GSM8K and Multi-IF replies and scores, nanoattention attempts). Speed harness: `mac-inkling-speedbench.py`. Quality harness and scorer: same as [mac-inkling-vs-qwen4.md](mac-inkling-vs-qwen4.md). Runtime and project list: [runtimes-catalog.md](runtimes-catalog.md).

## Setup

- 2021 MacBook Pro, M1 Pro, 32 GB, macOS 27.2.1, AC power. One model served at a time; runs serialized.
- **Speed test (new workload):** six fixed prompts (essay, code, explanation, list, word problem, rewrite), greedy, effort none / thinking off, 400-token cap, one discarded warm-up, each prompt twice (12 samples). Decode = (completion tokens − 1) / (time after first token).
- **Quality:** fixed 30-question GSM8K sample and the pinned 9-turn English Multi-IF slice, 4096-token cap, temperature 0. Inkling at effort low.

## Speed: six fixed prompts

| Configuration | Samples | Decode, median of prompt medians (tok/s) | First token, median (s) | Resident |
|---|---|---|---|---|
| Inkling · mlx-serve 26.12.2 · oQ4e-mtp (16.9 GB) | 12 | 30.33 | 0.34 | 16.2 GB |
| Inkling · mlx-serve 26.12.2 · oQ2.5e-mtp (11.6 GB) | 12 | 30.32 | 0.51 | 10.9 GB |
| LFM3-1.7B · mlx-serve 26.12.2 · MLX 8-bit, thinking off | 12 | 81.76 | 0.09 | 1.8 GB |

Every prompt fell between 28.7 and 31.0 tok/s for both Inkling quants.

## Quality

| Configuration | GSM8K | All 30 (s) | Multi-IF strict | Multi-IF turns completed |
|---|---|---|---|---|
| Inkling · mlx-serve · oQ4e-mtp · effort low (2026-12-08) | 29/30 | 295 | 7/9 | 9/9 |
| Inkling · mlx-serve · oQ2.5e-mtp · effort low | 28/30 | 377 | 7/9 | 9/9 |
| LFM3-1.7B · thinking off | 22/30 | 109 | 6/9 | 9/9 |
| LFM3-1.7B · thinking on | 28/30 | 355 | 6/9 | 6/9 |
| Qwen 4 · llama.cpp · thinking off (2026-12-08) | 29/30 | 96 | 5/9 | 9/9 |

LFM3 with thinking on spent the whole 4096-token budget thinking on the first turn of conversation 3204, which ended that conversation. Two GSM8K questions also hit the cap.

## Findings

1. **Inkling decode on mlx-serve is not limited by weight bytes.** oQ2.5e reads about 30% fewer expert bytes per token than oQ4e and decoded at the same 30.3 tok/s. The ceiling is the engine's per-token work: 48 layer passes of small expert kernels, run serially (mlx-serve's log: `spec=disabled (inkling2_loop serves serial-only)`). A smaller quant buys memory, not speed, on this runtime.
2. **oQ2.5e keeps nearly all the quality** (GSM8K 28/30, Multi-IF 7/9) in 5.3 GB less memory, but thought longer, so all 30 math questions took 28% longer. It also leaves room for a 107,520-token context versus 30,720. This supports a 2–3-bit expert recipe for a streamed iPhone build.
3. **omlx's MTP drafting nets about zero on this MoE.** From the 2026-12-08 omlx log: 2.16 tokens per round at about 68 ms per round, versus about 33 ms per plain step. Each verify touches more experts, so it costs about two steps.
4. **nanoattention 0.3.76 does not run Inkling usefully on the M1 Pro.** With `mlx-community/Inkling-2-Mini-4bit`:
   - At 4096 context: the Metal command buffer ran out of memory.
   - At 1024 context: `NonFiniteLogits`, with no text.
   - `--knobs reference`: works, at 1.0 tok/s.
   - `--knobs exact`: `ArenaTooLarge`.

   The DFlash2 drafter was not tried because the base path failed. Its published Inkling results are from an M3 Ultra; its M1 work covers Qwen 4 only.
5. **LFM3-1.7B is the fast floor:** 2.7× Inkling's decode, answers in about 0.1 s, about a quarter of the GSM8K questions wrong without thinking, and unreliable with thinking.

## Not measured

- Peak memory as a footprint; resident figures are mlx-serve's own `bytes_resident`.
- Thermal state.
- Six-sample promotion rule: the speed rows have 12 samples each, but oQ2.5e is not promoted because it is not faster.
