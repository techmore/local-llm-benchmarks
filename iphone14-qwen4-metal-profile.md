# Compact Qwen4 Metal profile on iPhone 14 Pro

Deferred waits with Metal I/O · 2.266 tok/s median (2.119–2.296). 6/6 above 2. Controls measured 1.739 and 1.952 tok/s. All six matched the 42 reference tokens and stayed nominal. This tests one prompt.

| Policy | Power | Decode tok/s | Decode hits % | Expert GiB | Peak GiB | Load s | First text s | Prefill tok/s | Prefill s | Turn s |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Control A | charging → charging | 1.739 | 0.000 | 21.175 | 2.692 | 3.314 | 21.259 | 3.293 | 21.258 | 44.837 |
| Defer | charging → charging | 2.263 | 0.000 | 21.175 | 2.692 | 3.249 | 18.983 | 3.688 | 18.982 | 37.099 |
| Direct | charging → charging | 1.611 | 0.000 | 21.175 | 2.685 | 3.231 | 20.094 | 3.484 | 20.094 | 45.537 |
| Both | charging → charging | 1.755 | 0.000 | 21.175 | 2.666 | 3.287 | 19.782 | 3.539 | 19.781 | 43.143 |
| Control B | charging → charging | 1.952 | 0.000 | 21.175 | 2.692 | 3.285 | 20.687 | 3.384 | 20.686 | 41.687 |
| Defer 2 | charging → charging | 2.278 | 0.000 | 21.175 | 2.692 | 3.222 | 17.078 | 4.099 | 17.077 | 35.072 |
| Defer 3 | charging → charging | 2.296 | 0.000 | 21.175 | 2.692 | 3.228 | 17.310 | 4.044 | 17.309 | 35.163 |
| Defer 4 | charging → charging | 2.229 | 0.000 | 21.175 | 2.692 | 3.220 | 17.627 | 3.971 | 17.627 | 36.018 |
| Defer 5 | charging → charging | 2.119 | 0.000 | 21.175 | 2.693 | 3.217 | 20.136 | 3.476 | 20.136 | 39.485 |
| Defer 6 | charging → charging | 2.268 | 0.000 | 21.175 | 2.693 | 3.216 | 19.812 | 3.533 | 19.812 | 37.887 |

## Milliseconds per decode interval

| Run | Fetch | Commit | Router wait | Expert wait | Head wait | Router GPU | Expert GPU | Head GPU |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Control A | 0.94 | 0.59 | 202.36 | 339.04 | 27.95 | 126.24 | 48.38 | 16.90 |
| Defer | 1.65 | 0.24 | 410.05 | 9.07 | 16.37 | 105.05 | 41.74 | 15.85 |
| Direct | 372.68 | 0.32 | 146.05 | 78.86 | 16.75 | 123.12 | 47.68 | 16.25 |
| Both | 371.33 | 0.21 | 175.44 | 1.83 | 16.14 | 103.59 | 41.17 | 15.63 |
| Control B | 1.63 | 0.48 | 162.71 | 322.27 | 19.40 | 138.69 | 51.83 | 18.89 |
| Defer 2 | 1.62 | 0.23 | 406.73 | 8.97 | 16.74 | 106.46 | 42.05 | 16.23 |
| Defer 3 | 1.65 | 0.28 | 403.95 | 8.93 | 16.01 | 108.32 | 43.47 | 15.51 |
| Defer 4 | 1.45 | 0.28 | 415.91 | 9.27 | 16.69 | 105.69 | 42.45 | 16.21 |
| Defer 5 | 1.64 | 0.23 | 440.02 | 9.17 | 16.30 | 106.90 | 42.64 | 15.53 |
| Defer 6 | 1.64 | 0.24 | 408.73 | 8.96 | 16.66 | 107.41 | 43.06 | 16.16 |

GPU spans overlap host waits. The expert span includes Q2_K gate, up and down projections plus activation, shared work and reductions. It cannot isolate dequantization. Host fetch measures cache lookup and read dispatch, including completion for direct reads. With Metal I/O the buffer waits on a shared event. Deferring the expert wait moves remaining stall time to the next routing wait.

## Method

A16, 6 GB unified memory, TensorFold on smol-metal c35f441 with local patches. Private qwen4-local revision 05a7e26. ShoggothAnalytics split Qwen4-35B-A3B at revision 814bb697ede4b6a3e28d9c6780bf4c88b86b9e21 occupies 25.24 GB on disk. Q6 skeleton, Q2_K experts, IQ4_NL PLE, Q8 KV, 2048 context, 16 prefill rows, two readers, greedy, thinking off, cap 160. Set TF_QWEN_COMPACT_PILOT=1, TF_QWEN_COMPACT_ROWS=16, TF_REVIEW_PROBE=original, TF_QWEN_COMPACT_CAP=160 and TF_DECODE_POLICY to metal-control, metal-defer, metal-direct or metal-combined. All use 256 MiB of expert cache.

Each fresh launch processed “Please return the library book on Friday.” using the original extraction instruction. CoreDevice reported launch errors before deferred trials five and six. A second attempt returned 2.247 tok/s but its recovery record was incomplete. A further preflight stalled and was restarted. Another attempt ran at 2.086 tok/s with an 88.8 s thermal sampling gap. The raw file includes the excluded attempts. All completed runs matched all 42 token IDs through EOS and preserved the task and date without assigning an owner. The thermal gate waited for nominal, observed 30 seconds of recovery per run and recorded zero serious or critical time. Each report row is a single observation in run order. The dashboard aggregates the deferred Metal I/O runs by median.

Decode uses 41 intervals after the first token. Hits cover 40 layers × 8 experts × 41 intervals. Every arm executed 39,360 Q2_K expert projections over 41 decode intervals. Defer skips 39 CPU waits per token on the same ordered queue. Direct uses the existing positional read pool in place of Metal I/O for decode only. Expert traffic counts requested bytes across prefill and decode. Physical NAND throughput was not measured. First text and turn time exclude model load and thermal waits.

The original prompt and response are represented by the fixed review probe and raw token IDs. Single-prompt parity provides limited quality evidence. Sustained generation, full-context retrieval and Multi-IF remain pending. Repeats followed the second control.

[Native receipts](iphone14-qwen4-metal-profile.json)
