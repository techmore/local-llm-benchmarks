# Compact Qwen4 decode policies on iPhone 14 Pro

Both techniques together reached 1.912 tok/s versus 1.997 and 1.998 for the controls. Decode reads fell 32%, but no candidate beat 2 tok/s. Keep the standard policy.

| Policy | Decode tok/s | Decode hits % | Expert GiB | Peak GiB | Load s | First text s | Prefill tok/s | Prefill s | Turn s |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Control A | 1.997 | 0.000 | 21.175 | 2.692 | 3.247 | 19.208 | 3.644 | 19.207 | 39.743 |
| Retain | 1.832 | 32.027 | 17.135 | 2.692 | 3.215 | 22.095 | 3.168 | 22.095 | 44.471 |
| Overlap | 1.892 | 0.000 | 21.175 | 2.666 | 3.191 | 19.247 | 3.637 | 19.247 | 40.912 |
| Both | 1.912 | 32.027 | 17.135 | 2.680 | 3.245 | 19.762 | 3.543 | 19.756 | 41.200 |
| Control B | 1.998 | 0.000 | 21.175 | 2.692 | 3.232 | 15.995 | 4.377 | 15.994 | 36.515 |

## Method

A16, 6 GB unified memory, TensorFold on smol-metal c35f441 with local patches. Private qwen4-local revision 74af6b1. ShoggothAnalytics split Qwen4-35B-A3B at revision 814bb697ede4b6a3e28d9c6780bf4c88b86b9e21 occupies 25.24 GB on disk. Q6 skeleton, Q2_K experts, IQ4_NL PLE, Q8 KV, 2048 context, 16 prefill rows, two readers, greedy, thinking off, cap 160. Set TF_QWEN_COMPACT_PILOT=1, TF_QWEN_COMPACT_ROWS=16, TF_REVIEW_PROBE=original, TF_QWEN_COMPACT_CAP=160 and TF_DECODE_POLICY to control, retain, overlap or both. All use 256 MiB of expert cache.

Each fresh launch processed “Please return the library book on Friday.” using the original extraction instruction. The first closing control generated 42 tokens at 1.765 tok/s but lacked a final thermal receipt. It was retried and excluded from the plot. One overlap launch failed before measurement and succeeded on retry. All five completed runs matched all 42 token IDs through EOS and preserved the task and date without assigning an owner. The thermal gate waited for nominal, observed 30 seconds of recovery per run and recorded zero serious or critical time. Each row is a single observation in run order.

Decode uses 41 intervals after the first token. Hits cover 40 layers × 8 experts × 41 intervals. Retention assigns six slots per layer and gives router priority to early choices on misses. Overlap submits resident experts first (two reads if cold) and fetches remaining weights while the command buffer is in flight. The count of two-wave submissions records scheduling, not GPU utilization. Expert traffic counts requested bytes across prefill and decode. Physical NAND throughput was not measured. First text and turn time exclude model load and thermal waits.

The original prompt and response are represented by the fixed review probe and raw token IDs. Single-prompt parity provides limited quality evidence. Six-sample replication, sustained generation, full-context retrieval and Multi-IF remain pending.

[Native receipts](iphone14-qwen4-decode-policy.json)
