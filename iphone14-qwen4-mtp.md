# Qwen4 on A16 · native multi-token prediction

The native head predicted 19 of 23 drafts correctly in each run. MTP peaked at 1.244 tok/s. All five replies matched 42 IDs and stayed nominal. Keep greedy chat.

| Mode and cache MiB | Decode tok/s | Decode s | Draft s | Verify s | Replay s | Decode GiB | Prefill tok/s | Prefill s | First text s | Load s | Peak GiB | Accepted |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| MTP 352 | 0.741 | 55.324 | 1.182 | 47.408 | 6.708 | 12.568 | 3.116 | 22.465 | 22.465 | 3.330 | 2.884 | 19/23 |
| Greedy 352 | 2.400 | 17.085 | 0.000 | 0.000 | 0.000 | 7.611 | 3.438 | 20.363 | 20.364 | 3.246 | 2.786 | 0/0 |
| MTP I/O 352 | 0.690 | 59.438 | 1.340 | 50.413 | 7.655 | 12.568 | 3.079 | 22.737 | 22.737 | 3.270 | 2.899 | 19/23 |
| MTP I/O 704 | 1.244 | 32.949 | 1.102 | 30.104 | 1.701 | 7.141 | 3.052 | 22.938 | 22.938 | 3.329 | 3.241 | 19/23 |
| Greedy 704 | 2.543 | 16.126 | 0.000 | 0.000 | 0.000 | 6.137 | 3.459 | 20.239 | 20.240 | 3.271 | 3.129 | 0/0 |

## What cost time

With 704 MiB, the 23 paired verifications alone took 30.1 seconds. The entire 41-interval decode budget at 2.5 tok/s is 16.4 seconds. Even perfect elimination of replay and draft overhead would miss the goal at the measured verification cost. The 704 MiB greedy result exceeds 2.5 once, but the [previous 704 MiB control](iphone14-qwen4-predictive.md) measured 2.198 tok/s. No sustained trial or default change. Each setting has one short sample, well below the six repeats needed to promote a candidate. Full Multi-IF, long-context retrieval and sustained thermals remain untested for MTP.

Block 40 uses the shifted token embedding and four target residual streams, separate attention state and its own HC head with the shared output projection. The target checks both rows. A mismatch restores DeltaNet and PLE states, rewinds KV position and replays the known token. Verification time includes snapshot copies. Committed speed uses 41 intervals after first token, including all draft, verification and rejection costs. Accepted drafts can include EOS. Decode GiB measures requested bytes, including repeated reads.

All runs used the same 70-token library task on battery with the nominal-start gate and 30 seconds of recovery. Exact match includes EOS versus the saved answer. Each row is a fresh process in execution order. First text excludes model loading.

Private qwen4-local revisions 71d82ec (rows 1–2), 63a002a (row 3), 0ee3635 (rows 4–5). TensorFold 7a61f3b, smol-metal c35f441, llama.cpp 1579b025. Qwen4-35B-A3B revision 814bb697ede4b6a3e28d9c6780bf4c88b86b9e21, 25.24 GB Q6 skeleton, Q2_K experts, IQ4_NL PLE, Q8 KV, 2048 context, two readers, greedy, thinking off. TF_QWEN_COMPACT_PILOT=1, TF_REVIEW_PROBE=original, TF_QWEN_COMPACT_ROWS=16, TF_QWEN_COMPACT_CAP=160, TF_EXPERT_CACHE_MIB as shown, TF_DECODE_POLICY=metal-defer, TF_NATIVE_MTP=1 only on MTP rows.

[Device logs](iphone14-qwen4-mtp.json)
