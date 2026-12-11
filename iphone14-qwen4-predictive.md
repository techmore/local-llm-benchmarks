# A16 · predictive expert loading

Selective 704 MiB reached 2.537 then 2.364 tok/s. All eight replies matched 42 tokens and stayed nominal. The 2.5 target did not hold on repeat.

| Trial | Decode tok/s | Decode GiB | Hits % | Request to GPU ms/batch | Forecast wait ms/tok | Prefill tok/s | Prefill s | First text s | Load s | Peak GiB | Turn s | Useful/issued | Heat |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Control 352 · 1 | 2.426 | 7.611 | 39.657 | 5.873 | 0.000 | 3.317 | 21.103 | 21.104 | 3.304 | 2.785 | 38.006 | 0/0 | 0 |
| History 352 · 2 | 2.474 | 9.101 | 27.843 | 5.625 | 0.000 | 3.684 | 18.999 | 19.000 | 3.232 | 2.785 | 35.573 | 0/0 | 0 |
| Ahead 352 · 3 | 2.444 | 10.324 | 29.131 | 5.790 | 0.469 | 3.642 | 19.220 | 19.220 | 3.269 | 2.808 | 35.992 | 315/1441 | 0 |
| Control 352 · 4 | 1.918 | 7.611 | 39.657 | 6.176 | 0.000 | 3.792 | 18.462 | 18.462 | 3.231 | 2.785 | 39.844 | 0/0 | 0 |
| Selective 352 · 5 | 1.816 | 10.610 | 24.405 | 6.277 | 0.008 | 3.094 | 22.623 | 22.624 | 3.302 | 2.804 | 45.203 | 464/1119 | 0 |
| Control 704 · 6 | 2.198 | 6.137 | 51.341 | 5.297 | 0.000 | 3.215 | 21.773 | 21.773 | 3.238 | 3.129 | 40.426 | 0/0 | 0 |
| Selective 704 · 7 | 2.537 | 6.250 | 51.502 | 5.433 | 0.001 | 3.221 | 21.729 | 21.734 | 3.226 | 3.131 | 37.889 | 22/139 | 0 |
| Selective 704 · 8 | 2.364 | 6.250 | 51.502 | 5.273 | 0.001 | 3.451 | 20.282 | 20.282 | 3.256 | 3.131 | 37.626 | 22/139 | 0 |

The 352 MiB controls varied from 1.918 to 2.426 tok/s with identical traffic. History increased requests by 19.6%. Adding read-ahead used 315 of 1,441 guesses immediately (21.9%) and increased traffic again. The stronger filter with standard eviction got 464 of 1,119 right (41.5%) but cache hits fell to 24.4%. Speculative reads compete with real demand in the same cache.

Doubling the control cache cut requested bytes by 19.4% and raised hits from 39.7% to 51.3%. That did not establish a speedup. Do not enable this in normal chat. A useful follow-up would keep speculative reads in a separate staging slot so unused predictions cannot evict demand entries. One Ahead launch returned CoreDevice 10004 before measurement and succeeded on retry.

At 704 MiB both selective trials used 22 of 139 predictions immediately. They requested 6.250 GiB versus 6.137 GiB for the matching control. The repeat missed the speed target, ending the repeat gate. Sustained validation was deferred. All trials started on battery.

## Separate opportunity for multi-token prediction

The local backbone GGUF header contains 41 blocks and one nextn_predict_layers block. Block 40 contains nextn.eh_proj, enorm, hnorm and hc_head weights. The backend subtracts the prediction block from the active count, and CompactQwen evaluates one generated token at a time. No MTP was active here. A future trial should measure two-token verification cost, accepted drafts, state restoration on rejection, and committed tokens per second against exact greedy output.

## Method

Control uses aged LFU over 32 unpinned candidates. History scores all experts per layer with 0.85 decay each token and adds one per selection, evicting the lowest score among up to 96 unpinned candidates. Ahead adds a Metal read for the highest scoring absent expert above 1.4 in the next layer. It pins the current layer’s active slots and waits for the separate read before using the cache again. Selective retains the control eviction policy and raises the forecast threshold to 2.5. The 704 MiB budget is available only for this short probe. Each mode computes all eight selected experts.

Speed uses 41 intervals after the first token. Demand hits include prefetched experts, with 13,120 selections per reply. Useful means selected immediately in the next layer. Decode GiB counts requested bytes including speculative reads. It cannot distinguish physical flash traffic from OS cache hits. Timing runs from demand fetch entry to the start of the expert GPU command buffer for async batches. This includes scheduling and queue delay. Forecast wait is residual host blocking after routing. Timers overlap. Heat 0 is nominal, 1 fair, including 30 seconds of recovery.

All replies matched the saved 42 IDs through EOS on “Please return the library book on Friday.” These short trials cannot establish sustained quality. Require six valid repeats per setting, long-context retrieval and sustained Multi-IF before promotion. See the [previous nine-turn reference](iphone14-qwen4-paced-multi-if.md).

iPhone 14 Pro, private qwen4-local c89002c for trials 1–4 and 95f3042 thereafter, TensorFold 7a61f3b, smol-metal c35f441, llama.cpp 1579b025. Compact Qwen4-35B-A3B revision 814bb697ede4b6a3e28d9c6780bf4c88b86b9e21, 25.24 GB Q6 skeleton, Q2_K experts, IQ4_NL PLE, Q8 KV, 2048 context, two readers, greedy, thinking off. TF_QWEN_COMPACT_PILOT=1, TF_REVIEW_PROBE=original, TF_QWEN_COMPACT_ROWS=16, TF_QWEN_COMPACT_CAP=160, TF_EXPERT_CACHE_MIB=352 or 704, TF_DECODE_POLICY=metal-defer, TF_PREDICT=base/hot/ahead/select. Each trial launches a fresh process.

[Device logs](iphone14-qwen4-predictive.json)
