# iPhone 14 Pro · Qwen4 generation at 96 rows

42-token task extraction averaged 2.211 tok/s with grouped Q2_K and 1.859 with standard projections. Both matched every saved token and passed the thermal gate. One trial each.

| Projection | Decode tok/s | First text s | Turn s | Decode GiB | Hits | Expert GPU ms/token | Route wait ms/token | Peak GiB | Peak heat |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| Wide Q2_K | 2.211 | 11.53 | 30.08 | 7.63 | 39.5% | 42.65 | 420.81 | 2.90 | nominal |
| Standard Q2_K | 1.859 | 11.97 | 33.99 | 7.63 | 39.5% | 45.03 | 493.86 | 2.90 | fair |

Each process received the same synthetic library-book task. The initial wide launch logged first text but never recorded a final reply. Its process changed before the next measurement. Cause unknown. Its partial data is included under Incomplete and excluded from speed and accuracy. Standard ran before the completed wide repeat. Both ran on battery, starting at nominal temperature with 30 seconds of final recovery. Timers overlap. Decode counts 41 intervals through EOS. Expert read requests exclude prefill. The wide arm grouped all 1,640 layer evaluations. All eight routed experts were preserved. The expert GPU timer fell by only 2.4 ms per interval while route wait fell by 73.1 ms. This wait includes dependencies on earlier work. The standard run reached fair heat during loading and the grouped reply finished at nominal heat. A single pair cannot isolate the kernel effect from thermal conditions and storage latency.

Private qwen4-local 4c7f166. Same compact Qwen4 weights as the [chat gate](iphone14-qwen4-relaunch.md). TF_QWEN_COMPACT_PILOT=1, TF_QWEN_COMPACT_ROWS=96, TF_COMPACT_PREFIX=1, TF_REVIEW_PROBE=original, TF_QWEN_COMPACT_CAP=160, TF_DECODE_POLICY=metal-defer, TF_EXPERT_CACHE_MIB=352. Only wide sets TF_FUSE_Q2K=1. The review instruction differs from chat so neither run restores a disk prefix. Tokens compared to the [saved reference](iphone14-qwen4-a16-wide.json). [Device receipts](iphone14-qwen4-generation96.json)
