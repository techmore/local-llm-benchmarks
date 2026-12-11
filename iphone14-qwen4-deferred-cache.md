# Qwen4 on iPhone 14 Pro · deferred waits

352 MiB with deferred waits led at 2.333 tok/s. All four matched 42 tokens and passed the thermal gate. The 2.5 target remains open.

| Mode and MiB | Decode tok/s | Decode hits % | Peak GiB | Load s | First text s | Prefill s | Turn s | Peak thermal class |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Defer 352 | 2.333 | 39.657 | 2.785 | 3.282 | 21.572 | 21.572 | 39.143 | 0 |
| Defer 512 | 1.847 | 43.034 | 2.942 | 3.284 | 22.792 | 22.790 | 44.991 | 1 |
| Join 352 | 2.023 | 39.657 | 2.787 | 3.222 | 19.859 | 19.855 | 40.117 | 0 |
| Join 256 | 2.267 | 0.000 | 2.691 | 3.204 | 19.557 | 19.557 | 37.639 | 0 |

The prior six-run [256 MiB reference](iphone14-qwen4-metal-profile.md) measured 2.266 tok/s median. The best single run was about 3% faster than that median. Run-to-run variation could explain this gap. We selected it for a separate nine-turn evaluation.

The A16 ran the 25.24 GB compact Qwen4 split model (Q6 skeleton, Q2_K experts, IQ4_NL PLE) via smol-metal c35f441, Q8 KV, context 2048, 16 rows, two readers, greedy, thinking off. The first two rows used private qwen4-local 05a7e26. The joined trials used 5d261e8. Both policies defer 39 host waits per token. Join encodes the expert pass and next routing pass together. All runs used Metal I/O.

Launch with TF_QWEN_COMPACT_PILOT=1, TF_REVIEW_PROBE=original, TF_QWEN_COMPACT_ROWS=16, TF_QWEN_COMPACT_CAP=160, TF_EXPERT_CACHE_MIB matching the row and TF_DECODE_POLICY=metal-defer or metal-join. Synthetic request “Please return the library book on Friday.” All runs match the saved original token sequence through EOS. Speed uses 41 intervals after the first token. Peak thermal class 0 means nominal, 1 means fair. The gate waits for nominal before timed inference. A 512 MiB launch failed before measurement with CoreDevice 10004 and was retried.

[Device data](iphone14-qwen4-deferred-cache.json)
