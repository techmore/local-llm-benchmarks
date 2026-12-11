# Qwen4 on iPhone 14 Pro · A16 wide dispatch

All six trials stayed nominal. Wide 16 matched every token at 2.254–2.298 tok/s, inside the control range. Wide 32 cut prefill by 21% but changed one word. No run reached 2.5 tok/s.

| Trial | Decode tok/s | Prefill tok/s | Prefill s | First text s | Load s | Peak GiB | Turn s | Expert GPU ms/tok | Route wait ms/tok | Peak heat |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Control 16 · 1 | 1.841 | 3.167 | 22.103 | 22.104 | 6.326 | 2.784 | 44.372 | 44.264 | 498.214 | 0 |
| Wide 16 · 2 | 2.254 | 3.465 | 20.204 | 20.205 | 3.368 | 2.786 | 38.392 | 42.730 | 407.993 | 0 |
| Wide 32 · 3 | 2.243 | 4.396 | 15.922 | 15.923 | 3.258 | 2.795 | 33.755 | 41.969 | 413.622 | 0 |
| Wide 16 · 4 | 2.298 | 3.474 | 20.147 | 20.148 | 3.252 | 2.785 | 37.986 | 43.242 | 403.342 | 0 |
| Control 16 · 5 | 2.453 | 3.807 | 18.390 | 18.390 | 3.271 | 2.786 | 35.107 | 44.926 | 377.532 | 0 |
| Wide + I/O 16 · 6 | 2.145 | 3.317 | 21.103 | 21.105 | 3.240 | 2.788 | 40.221 | 42.721 | 427.203 | 0 |

The two controls spanned 1.841–2.453 tok/s and bracketed both wide 16 runs at 2.254 and 2.298. The first control also spent 6.33 seconds loading versus about 3.3 thereafter. Run order and cache warmth could affect the result. The first four 16-row trials each requested 8.17 GB of expert data during decode. Expert GPU time fell by about 1–2 ms/token while route waits varied by 121 ms/token. The next useful test is measuring the time from each Metal read submission to data readiness, then trying bounded read-ahead without dropping experts.

At 32 rows prefill took 15.92 seconds, 21% less than the mean of the two wide 16 runs. The wording changed, so this remains a separate exploratory result. The [previous paced nine-turn run](iphone14-qwen4-paced-multi-if.md) remains the quality reference. No default changed.

Single-wave Metal I/O at 16 rows took 21.10 seconds for prefill with 2.145 tok/s decode. All launches with measurements started on battery.

The [upstream wide kernel](https://github.com/ThinkOffApp/TensorFold/commit/b3bca08f5) uses a different two-bit layout. We retained Q2_K arithmetic and all eight experts, grouping 24 projection dispatches into two per layer. Device counters confirmed 1,640 grouped layers per wide reply and zero in controls. Route wait can include pending expert work and I/O. Timers overlap.

Private qwen4-local 5dc8253, TensorFold 7a61f3b, smol-metal c35f441, llama.cpp 1579b025. Qwen4-35B-A3B revision 814bb697ede4b6a3e28d9c6780bf4c88b86b9e21, 25.24 GB split Q6 skeleton, Q2_K experts, IQ4_NL PLE, Q8 KV, 2048 context, two readers, greedy, thinking off. TF_QWEN_COMPACT_PILOT=1, TF_REVIEW_PROBE=original, TF_QWEN_COMPACT_CAP=160, TF_EXPERT_CACHE_MIB=352, TF_DECODE_POLICY=metal-defer, TF_FUSE_Q2K=1 only for Wide and TF_QWEN_COMPACT_ROWS as shown. Wide + I/O additionally sets SMOL_PF_IO=1 for single-wave Metal reads during prefill. CoreDevice returned 10004 on the second control and Metal I/O launches. Both were retried.

“Please return the library book on Friday.” All 16-row replies matched the saved 42 IDs through EOS. At 32 rows the answer omitted “explicit” at token 33, preserving the task and date. The parity guard stopped further 32-row trials. Decode uses (tokens − 1) / decode seconds, so that row has a different denominator. This single prompt cannot establish general accuracy. Load precedes the turn. Heat 0 means nominal and 1 fair, including 30 seconds of recovery. These are exploratory trials. Six repeats per setting, sustained quality and long-context retrieval are required before promotion.

[Device logs](iphone14-qwen4-a16-wide.json)
