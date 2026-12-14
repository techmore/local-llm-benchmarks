# Compact Qwen4 on A16 · first text after relaunch

First text after model load took 12.67 s on setup and 4.56 s on relaunch (2.78×). Decode averaged 1.28 tok/s on relaunch and 1.84 with wide Q2_K. All 12 answers matched the reference. One run per mode.

| Trial | Power | Peak iOS heat | Load s | First text s | Load + first s | Initial prefill GiB | Four turns s | Decode tok/s |
|---|---|---|---:|---:|---:|---:|---:|---:|
| Setup | battery → charging | fair | 3.67 | 12.67 | 16.33 | 5.62 | 37.43 | 1.36 |
| Relaunch | charging → battery | nominal | 3.49 | 4.56 | 8.05 | 1.96 | 29.31 | 1.28 |
| Relaunch + wide | battery | nominal | 3.17 | 4.31 | 7.48 | 1.96 | 23.22 | 1.84 |

The first process computed and saved 56 public instruction and role tokens. The 63.7 MiB write took 0.308 s. The next two processes evaluated only the 18 remaining input tokens. Disk checks and restore took 0.246 and 0.237 s. No user message is included. New installs and cache misses pay setup again. The first chat response is measured from submission. Load plus first excludes app launch, thermal waiting and recovery.

| Trial | Stage | Reused | Evaluated | First text s | Turn s | Decode tok/s | Peak GiB | Heat |
|---|---|---:|---:|---:|---:|---:|---:|---|
| Setup | Repeat sentence | 0 | 74 | 12.667 | 17.215 | 1.76 | 2.934 | nominal |
| Setup | Recall color | 0 | 30 | 4.868 | 7.201 | 1.29 | 2.934 | nominal |
| Setup | Fresh digit | 56 | 15 | 2.998 | 4.706 | 0.59 | 2.934 | nominal |
| Setup | Fresh Vietnamese | 56 | 12 | 3.701 | 8.311 | 1.30 | 2.934 | fair |
| Relaunch | Repeat sentence | 56 | 18 | 4.561 | 9.232 | 1.71 | 2.878 | nominal |
| Relaunch | Recall color | 0 | 30 | 4.357 | 5.966 | 1.86 | 2.880 | nominal |
| Relaunch | Fresh digit | 56 | 15 | 3.127 | 4.521 | 0.72 | 2.881 | nominal |
| Relaunch | Fresh Vietnamese | 56 | 12 | 3.145 | 9.586 | 0.93 | 2.885 | nominal |
| Relaunch + wide | Repeat sentence | 56 | 18 | 4.314 | 10.095 | 1.38 | 2.878 | nominal |
| Relaunch + wide | Recall color | 0 | 30 | 4.187 | 5.497 | 2.29 | 2.880 | nominal |
| Relaunch + wide | Fresh digit | 56 | 15 | 2.674 | 3.135 | 2.17 | 2.881 | nominal |
| Relaunch + wide | Fresh Vietnamese | 56 | 12 | 2.253 | 4.497 | 2.67 | 2.884 | nominal |

Each process ran the same four short prompts with a 10-token cap. The second prompt continues the conversation. The last two reuse state in memory. Token IDs were checked against the [prior 352 MiB gate](iphone14-qwen4-session-prefix.md). Decode counts 18 intervals across four answers per run. Read volumes count requested expert bytes. Power, run order, iOS caching and short answers limit comparisons. The phone waited for nominal temperature before each run and kept the 30-second recovery. A launch failed before measurement and was retried. The relaunch preflight recorded charging, then the phone was unplugged during the wait. The app was brought back to the foreground before the timed stages. Power is sampled at preflight and after each stage. The first grouped run returned all replies but lacked the final recovery record. It is excluded from the graph and included under Incomplete in the raw data. The table shows the repeat. No sustained accuracy or 10× claim.

Private qwen4-local 4c7f166. Qwen4 814bb697, Q6 skeleton, Q2_K experts, IQ4_NL PLE, Q8 KV, 2048 context. TF_QWEN_COMPACT_FOUR=1, TF_COMPACT_PREFIX=1, TF_PREFIX_DISK=1, TF_QWEN_COMPACT_ROWS=96, TF_EXPERT_CACHE_MIB=352, TF_DECODE_POLICY=metal-defer. Only the last arm sets TF_FUSE_Q2K=1. Normal chat defaults remain unchanged.

[Device events](iphone14-qwen4-relaunch.json)
