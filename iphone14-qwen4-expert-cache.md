# Compact Qwen4 expert cache on iPhone 14 Pro

512 MiB cut expert traffic by 26% but its 1.98 tok/s fell between the 256 MiB controls (1.92–2.01). Keep 256 MiB. Four completed runs matched exactly and stayed nominal. One interrupted control was retried.

| Cache | Decode tok/s | Decode hits % | Expert GiB | Peak GiB | Load s | First text s | Prefill tok/s | Prefill s | Turn s |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 256 MiB A | 2.01 | 0.00 | 21.17 | 2.69 | 3.22 | 17.88 | 3.92 | 17.88 | 38.26 |
| 352 MiB | 1.43 | 39.66 | 16.17 | 2.78 | 3.32 | 21.98 | 3.18 | 21.98 | 50.71 |
| 512 MiB | 1.98 | 43.03 | 15.75 | 2.94 | 3.22 | 19.75 | 3.54 | 19.75 | 40.44 |
| 256 MiB B | 1.92 | 0.00 | 21.17 | 2.69 | 3.17 | 19.81 | 3.53 | 19.81 | 41.11 |

## Method

A16, 6 GB unified memory, TensorFold on smol-metal c35f441 with local patches. Private qwen4-local revisions 77d2675 (A) and 2ec9c34 (cache probes and B) use the same inference math. ShoggothAnalytics split Qwen4-35B-A3B at revision 814bb697ede4b6a3e28d9c6780bf4c88b86b9e21 occupies 25.24 GB on disk. Q6 skeleton, Q2_K experts, IQ4_NL PLE, Q8 KV, 2048 context, 16 prefill rows, two readers, greedy, thinking off, cap 160. Set TF_QWEN_COMPACT_PILOT=1, TF_QWEN_COMPACT_ROWS=16, TF_REVIEW_PROBE=original, TF_QWEN_COMPACT_CAP=160 and TF_EXPERT_CACHE_MIB to the row budget.

Each fresh launch processed “Please return the library book on Friday.” using the original extraction instruction. The first attempt at control B stopped logging after first text and was interrupted and retried. Its partial receipt is excluded from speed summaries. All four completed runs matched all 42 token IDs through EOS and preserved the task and date without assigning an owner. The thermal gate waited for nominal, observed 30 seconds of recovery per run and recorded zero serious or critical time. Each row is a single observation in run order.

Decode uses 41 intervals after the first token. Hits cover 40 layers × 8 experts × 41 intervals. Control A recorded zero total hits, so its decode hits are also zero. Expert traffic counts requested bytes across prefill and decode. Physical NAND throughput was not measured. First text and turn time exclude model load and thermal waits.

Single-prompt parity provides limited quality evidence. Six-sample replication, sustained generation, full-context retrieval and Multi-IF remain pending.

[Native receipts](iphone14-qwen4-expert-cache.json)
