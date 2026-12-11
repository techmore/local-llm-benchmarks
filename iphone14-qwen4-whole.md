# Whole-prompt prefill on iPhone 14 Pro

Tiled prefill cut mean first text from 20.89 to 8.71 s (58%). Both tiled replies matched all 42 tokens. All five trials stayed nominal. Decode still fell short of a consistent 2.5 tok/s.

| Trial | Batches | Prefill s | Prefill tok/s | Prefill GiB | First text s | Load s | Decode tok/s | Peak GiB | Turn s | Output tokens | Exact | Heat |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 16 rows · 1 | 5 | 22.121 | 3.164 | 8.562 | 22.121 | 3.199 | 1.592 | 3.129 | 47.873 | 42 | yes | 0 |
| Whole · 2 | 1 | 8.636 | 8.106 | 4.118 | 8.636 | 3.218 | 2.229 | 3.179 | 26.578 | 41 | no | 0 |
| Tiled · 3 | 1 | 8.685 | 8.060 | 4.126 | 8.686 | 3.283 | 2.277 | 3.180 | 26.694 | 42 | yes | 0 |
| Tiled · 4 | 1 | 8.727 | 8.021 | 4.126 | 8.727 | 3.317 | 2.110 | 3.179 | 28.157 | 42 | yes | 0 |
| 16 rows · 5 | 5 | 19.664 | 3.560 | 8.562 | 19.664 | 3.140 | 2.515 | 3.130 | 35.963 | 42 | yes | 0 |

The two tiled trials requested 4.126 GiB during prefill versus 8.562 GiB for each control. Tiled decode ranged from 2.110 to 2.277 tok/s and controls from 1.592 to 2.515. This supports a prefill gain on this prompt. The small sample and wide spread preclude a decode speed claim. The second control encountered CoreDevice 10004 before measurement and succeeded on retry. No normal chat or TestFlight defaults changed.

Whole uses a single batch of 70 tokens with a 96-row limit. Tiled reads the same experts in one pass but groups their projections by the original 16-token boundaries. The first whole run dropped “explicit” from the final sentence and the guard stopped that series. The due date and task remained correct. One process per row, unplugged, nominal startup and 30 s recovery. Heat 0 is nominal and 1 fair. First text excludes model load. Prefill GiB counts requested bytes before decoding. Exact compares IDs through EOS with the saved 42-token reply to “Please return the library book on Friday.” Decode counts intervals after the first token. Small pilot only. Long-context retrieval, six repeats per setting and sustained Multi-IF remain required before promotion.

[TensorFold’s phone measurements](https://github.com/ThinkOffApp/TensorFold/blob/phone-preview/docs/ios-phone.md) use a different checkpoint layout and hardware. Our test uses local greedy generation and GPU prefill. No Neural Engine execution is claimed.

Private qwen4-local a6c2f94 for trials 1–2 and 13bf2d3 thereafter, TensorFold 7a61f3b, smol-metal c35f441, llama.cpp 1579b025. Qwen4-35B-A3B revision 814bb697ede4b6a3e28d9c6780bf4c88b86b9e21, 25.24 GB split Q6 skeleton, Q2_K experts, IQ4_NL PLE, Q8 KV, 2048 context, two readers, thinking off. TF_QWEN_COMPACT_PILOT=1, TF_REVIEW_PROBE=original, TF_QWEN_COMPACT_CAP=160, TF_EXPERT_CACHE_MIB=704, TF_DECODE_POLICY=metal-defer, TF_NATIVE_MTP=0, TF_QWEN_COMPACT_ROWS=16 or 96.

[Device logs](iphone14-qwen4-whole.json)
