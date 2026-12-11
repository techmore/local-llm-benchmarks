# Compact Qwen4 at 16 rows · iPhone 14 Pro Multi-IF

Compact Qwen4 finished **9/9** prompts, with **6/9** planned prompts passing every official instruction and **23/27** checks passing across the completed replies. The saved NVFP4 baseline completed **9/9**, with **3/9** strict prompt passes and **20/27** checks.

| Metric | Saved NVFP4 · resident Q8 | Compact Qwen4 · 16 rows |
| --- | ---: | ---: |
| Replies completed | 9/9 | 9/9 |
| Strict prompt passes out of planned | 3/9 | 6/9 |
| Checks passed out of scored | 20/27 | 23/27 |
| Replies that reached the cap | 5 | 3 |
| Model load (s) | 17.77 | 3.24 |
| Median prefill, 9 matched turns (s) | 12.52 | 6.42 |
| Median first text, 9 matched turns (s) | 12.55 | 6.42 |
| Median decode, 9 matched turns (tok/s) | 1.83 | 1.93 |
| Whole session elapsed (min) | 26.23 | 14.34 |
| Completed replies/min | 0.343 | 0.627 |
| Strictly compliant replies/min | 0.114 | 0.418 |
| Peak iOS thermal state | serious | fair |
| Peak process footprint (GiB) | 2.99 | 3.56 |

The compact thermal gate ended with `clean`. **9/9** planned stages were thermally clean. Observed serious-or-critical time is bounded by **0.00–0.00 s** across recorded stages. Largest thermal sampling gap: 0.52 s. The historical NVFP4 run used a different thermal protocol, so the compact heat bounds have no equivalent baseline measure.

The compact phone started at 100% battery (unplugged). The saved NVFP4 run was sampled unplugged, and the operator reported removing the case and using an aluminum block around turn five. Power, cooling, checkpoints, and runtimes differ across the two runs.

## Per turn

| Stage | NVFP4 official checks | Compact official checks | Compact generated tokens | Compact prefill (s) | Compact first text (s) | Compact decode (tok/s) | Compact peak iOS state |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 1 | 3/3 | 3/3 | 131 | 35.32 | 35.32 | 2.05 | nominal |
| 2 | 3/4 | 4/4 | 102 | 5.66 | 5.66 | 2.15 | nominal |
| 3 | 4/5 | 4/5 | 118 | 7.71 | 7.72 | 2.07 | nominal |
| 4 | 0/1 | 1/1 | 84 | 26.65 | 26.65 | 1.92 | nominal |
| 5 | 1/2 | 2/2 | 91 | 6.03 | 6.03 | 1.88 | nominal |
| 6 | 3/3 | 3/3 | 92 | 5.94 | 5.94 | 1.83 | nominal |
| 7 | 2/2 | 2/2 | 256 | 22.33 | 22.33 | 2.10 | nominal |
| 8 | 2/3 | 2/3 | 256 | 6.42 | 6.42 | 1.93 | nominal |
| 9 | 2/4 | 2/4 | 256 | 5.84 | 5.84 | 1.90 | fair |

The same nine public prompts, system instruction, 2,048-token context, greedy decoding, 256-token output cap, and official scorer were used. Both runs kept the previous replies in each three-turn conversation and reset state between conversations. Reply times exclude load and cooling. Completed length-capped answers were scored as emitted. Unfinished turns remain in the planned denominator and are excluded from matched speed medians. The strict checks measure instruction following.

The compact candidate kept its existing per-stage cutoff of more than 30 observed seconds at serious or critical and stopped on a nonclean thermal verdict. Its final completed stage uses the recorded recovery policy. These are single physical sessions on different configurations and operating conditions.

[Saved NVFP4 report](iphone14-multi-if.md) · [Numeric data](iphone14-qwen4-compact-multi-if.json) · [Device receipt](iphone14-qwen4-compact-multi-if-receipt.jsonl) · [Scorer input](iphone14-qwen4-compact-multi-if-replies.jsonl)
