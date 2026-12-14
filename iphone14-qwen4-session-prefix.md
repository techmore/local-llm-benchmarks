# iPhone 14 Pro · compact Qwen4 system prefix

Two fresh chats averaged 8.53 → 2.89 s to first text (2.95×). Including setup, total prefill was 30.00 → 24.07 s. Combined fresh chats averaged 2.68 s (3.19× vs control). Total turn time for control, reuse and reuse with deferred waits and 352 MiB was 44.86, 47.87 and 34.67 s. All passed 4/4 with identical tokens. One run each on charge.

| Mode | Stage | Reused | Evaluated | First text s | Turn s | Decode tok/s | Peak GiB | Heat |
|---|---|---:|---:|---:|---:|---:|---:|---|
| 96 tiled | Repeat sentence | 0 | 74 | 8.912 | 16.094 | 1.11 | 2.720 | nominal |
| 96 tiled | Recall color | 0 | 30 | 4.023 | 5.563 | 1.95 | 2.723 | nominal |
| 96 tiled | Fresh digit | 0 | 71 | 8.636 | 10.731 | 0.48 | 2.724 | nominal |
| 96 tiled | Fresh Vietnamese | 0 | 68 | 8.427 | 12.476 | 1.48 | 2.727 | nominal |
| 96 + reuse | Repeat sentence | 0 | 74 | 12.197 | 28.417 | 0.49 | 2.785 | nominal |
| 96 + reuse | Recall color | 0 | 30 | 6.088 | 9.939 | 0.78 | 2.787 | nominal |
| 96 + reuse | Fresh digit | 56 | 15 | 2.778 | 3.367 | 1.70 | 2.788 | nominal |
| 96 + reuse | Fresh Vietnamese | 56 | 12 | 3.008 | 6.151 | 1.91 | 2.792 | nominal |
| Reuse + 352 MiB + defer | Repeat sentence | 0 | 74 | 11.963 | 18.115 | 1.30 | 2.879 | nominal |
| Reuse + 352 MiB + defer | Recall color | 0 | 30 | 5.768 | 7.787 | 1.49 | 2.881 | nominal |
| Reuse + 352 MiB + defer | Fresh digit | 56 | 15 | 3.031 | 4.161 | 0.88 | 2.882 | nominal |
| Reuse + 352 MiB + defer | Fresh Vietnamese | 56 | 12 | 2.320 | 4.608 | 2.62 | 2.885 | nominal |

Summed turn time was 44.86 s for control and 47.87 s for reuse, excluding model load and recovery. Order was reuse, control, then combined. The initial turn pays for a split batch and a 63.7 MiB in-memory snapshot. The second turn continues the previous conversation. Only the last two start fresh with a snapshot available. They restore 56 tokens each before processing the new message. No user message is part of the snapshot.

Aggregate decode across 18 intervals per arm

- Tiled control averaged 1.21 tok/s, 0.0% hits, 315.0 MiB requested per interval.
- Prefix reuse averaged 0.76 tok/s, 0.0% hits, 315.0 MiB requested per interval.
- Prefix reuse, 352 MiB and deferred waits averaged 1.55 tok/s, 38.3% hits, 194.5 MiB requested per interval.

Reads are requested expert bytes. OS caching can change physical traffic. The combined run changes two decode settings together. Run order, device activity and file cache warmth may influence these results.

The first turn slowed from 8.91 to 11.96 s in the combined mode. Total turn time fell 22.7% versus control. The 256 MiB cache cannot hold the 315 MiB requested over a single uncached decode interval. Adding 96 MiB allowed reuse between tokens.

One four-stage run per mode, charging at launch, nominal start, 30 s final recovery. Short answers make decode rates noisy. This tests first text on short new prompts. Sustained speed and Multi-IF quality remain untested for this change. Chat defaults are unchanged.

Private qwen4-local 4de6526, compact Qwen4 Q6 skeleton, Q2_K experts, IQ4_NL PLE, Q8 KV, 256 MiB expert cache, two readers, greedy, MTP off. TF_QWEN_COMPACT_FOUR=1 and TF_QWEN_COMPACT_ROWS=96 in both runs. Both candidates set TF_COMPACT_PREFIX=1. The combined trial used 5ba4233 with TF_DECODE_POLICY=metal-defer and TF_EXPERT_CACHE_MIB=352. Decode counts intervals after token one. [Device events](iphone14-qwen4-session-prefix.json)
