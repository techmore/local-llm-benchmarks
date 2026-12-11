# Compact chat · A16 four-stage gate

Across the three completed pairs, prefill fell from 46.02 to 22.50 seconds (51% less). Tiled passed 4/4 at nominal heat. The control stopped during stage four. 3/3 paired token sequences matched.

| Mode | Stage | Input | Output | Prefill s | First text s | Prefill tok/s | Decode tok/s | Turn s | Peak GiB | Heat |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 16 rows | Repeat sentence | 74 | 9 | 24.735 | 24.735 | 2.992 | 0.782 | 34.959 | 2.671 | nominal |
| 16 rows | Recall color | 30 | 4 | 5.905 | 5.906 | 5.080 | 1.535 | 7.859 | 2.673 | nominal |
| 16 rows | Fresh digit | 71 | 2 | 15.384 | 15.385 | 4.615 | 1.062 | 16.326 | 2.674 | nominal |
| 96 tiled | Repeat sentence | 74 | 9 | 9.012 | 9.013 | 8.211 | 1.084 | 16.395 | 2.721 | nominal |
| 96 tiled | Recall color | 30 | 4 | 4.240 | 4.240 | 7.076 | 1.788 | 5.917 | 2.723 | nominal |
| 96 tiled | Fresh digit | 71 | 2 | 9.244 | 9.244 | 7.681 | 0.533 | 11.119 | 2.724 | nominal |
| 96 tiled | Fresh Vietnamese | 68 | 7 | 7.211 | 7.211 | 9.430 | 2.126 | 10.033 | 2.728 | nominal |

The standard process was absent after logging 64 of 68 input tokens on stage four. The cause is unknown. The incomplete stage is excluded from paired results. Summed turn time for stages 1–3 excluding load and cooldown went from 59.14 s to 33.43 s. Each trial held one model open. The second question depended on the first reply. Stages three and four started fresh contexts. The checks require an exact sentence, color recall, a single digit and a Vietnamese greeting. Decode uses intervals after the first token and is noisy on these short replies.

The 96-row trial ran first on 13bf2d3. The 16-row comparison followed on ac60149, adding the opt-in chat setting with unchanged benchmark code. Both used the same 256 MiB cache, two readers, greedy decoding, no MTP or deferred waits, 2048 context, Q8 KV and a 10-token cap. Each started unplugged at nominal heat and only the tiled trial completed final recovery. TF_QWEN_COMPACT_FOUR=1 and TF_QWEN_COMPACT_ROWS=96 or 16.

Qwen4-35B-A3B 814bb697ede4b6a3e28d9c6780bf4c88b86b9e21, 25.24 GB Q6 skeleton, Q2_K experts, IQ4_NL PLE. TensorFold 7a61f3b, smol-metal c35f441 and llama.cpp 1579b025. Preliminary, one run per mode. Long-context retrieval, repeated speed trials and sustained Multi-IF are pending. No automatic promotion.

[Device measurements](iphone14-qwen4-tiled-gate.json)
