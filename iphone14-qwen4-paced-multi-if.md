# iPhone 14 Pro · Qwen4 deferred waits on Multi-IF

9/9 completed · 6/9 strict · 23/27 checks · 9/9 thermally clean. 2.253 tok/s median after the first token vs 1.919 for the matched compact baseline. 9/9 replies matched token for token.

| Metric | Compact baseline | Deferred waits |
|---|---:|---:|
| Strict prompt passes | 6/9 | 6/9 |
| Instruction checks | 23/27 | 23/27 |
| Thermal gates passed | 9/9 | 9/9 |
| Peak iOS thermal state | fair | nominal |
| Median prefill (s) | 6.42 | 7.18 |
| Median first text (s) | 6.42 | 7.19 |
| Peak process footprint (GiB) | 3.56 | 3.65 |
| Elapsed including recovery (min) | 14.34 | 15.37 |

## Generation speed and quality

Median decode speed after the first token increased by 17.4%. 4 of 9 turns exceeded 2.5 tokens/s. The dashboard quality plot uses the historical convention of all generated tokens divided by decode time (2.262 tok/s here). The table below excludes the first token in both runs. First text and prefill exclude model load.

| Turn | Baseline tok/s | Deferred tok/s | Output tokens | Baseline checks | New checks | Token IDs equal | iOS peak |
|---:|---:|---:|---:|---:|---:|---|---|
| 1 | 2.030 | 2.659 | 131 | 3/3 | 3/3 | Yes | nominal |
| 2 | 2.125 | 2.779 | 102 | 4/4 | 4/4 | Yes | nominal |
| 3 | 2.057 | 2.791 | 118 | 4/5 | 4/5 | Yes | nominal |
| 4 | 1.899 | 2.209 | 84 | 1/1 | 1/1 | Yes | nominal |
| 5 | 1.858 | 2.130 | 91 | 2/2 | 2/2 | Yes | nominal |
| 6 | 1.813 | 2.138 | 92 | 3/3 | 3/3 | Yes | nominal |
| 7 | 2.094 | 2.597 | 256 | 2/2 | 2/2 | Yes | nominal |
| 8 | 1.919 | 2.219 | 256 | 2/3 | 2/3 | Yes | nominal |
| 9 | 1.895 | 2.253 | 256 | 2/4 | 2/4 | Yes | nominal |

Initial cooldown and preflight lasted 157.0 seconds. Time from the first stage through final recovery was 12.75 minutes. Active-turn cooling pauses totaled 0.0 seconds. Between-turn and final recovery totaled 70.6 seconds. [First attempt and thermal stop](iphone14-qwen4-deferred-stop.md)

## Conditions

A16, 6 GB unified memory, TensorFold fork 7327932 with smol-metal c35f441, compact Qwen4-35B-A3B Q6 skeleton, Q2_K experts and IQ4_NL PLE (25.24 GB on disk). Metal I/O, two readers, Q8 KV, 2048 context, 16 rows, greedy, thinking off. The fixed English pilot contains three conversations of three turns. Context resets between conversations. The scorer evaluates visible output including capped replies. 3 replies reached 256 tokens.

Launch with TF_QWEN_COMPACT_MULTI_IF=1, TF_QWEN_COMPACT_ROWS=16, TF_DECODE_POLICY=metal-defer and TF_EXPERT_CACHE_MIB=352 and TF_QWEN_PACED=1. After 20 seconds at fair heat the runner pauses for up to 30 seconds or until the state changes. It also waits at least five seconds and for nominal heat between turns. These pauses count in their respective phase timers. All nine stages passed the recovery checks. The upper bound for serious or critical time across measured stages was 0.00 s. The device started at full charge. All nine stages ended on battery. The saved run started unplugged. This single session changes both cache size and wait policy. Cooling and device conditions can also affect speed.

[Saved compact baseline](iphone14-qwen4-compact-multi-if.md) · [Short trials](iphone14-qwen4-deferred-cache.md) · [Device records and scores](iphone14-qwen4-paced-multi-if.json)
