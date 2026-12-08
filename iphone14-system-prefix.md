# Q8 system-prefix reuse on iPhone 14 Pro

Prefix reuse returned **4/4 replies** and cleared **3/4 thermal stages**. The uncached control returned three replies and crossed the 30-second thermal cutoff in recovery on stage 3.

| Stage | Control prefill (s) | Reuse prefill (s) | Control / reuse forwarded tokens | Reuse thermal gate | Sampled IDs match control |
| --- | ---: | ---: | --- | --- | --- |
| Capture · sentence | 27.04 | 26.92 | 74 / 74 | clean | yes |
| Continue · color | 10.86 | 10.80 | 30 / 30 | clean | yes |
| Fresh chat · digit | 25.35 | 8.70 | 71 / 23 | clean | yes |
| Fresh chat · greeting | — | 7.56 | — / 20 | rework | unmeasured |

On the first fresh chat, the engine forwarded 23 prompt positions instead of 71, cutting native prefill by **65.7%**. All sampled tokens on the first three stages matched the physical control. The fourth reply matched the Mac reference digest. Its recovery interval crossed the thermal cutoff after the answer had been saved.

The snapshot captures the shared system prefix on the first prompt. The second prompt continues the same chat. Stages 3 and 4 reset the conversation and keep the model loaded. A higher restore count on those stages confirms the engine reused cached positions. Prefill timings come from the native engine and exclude model load.

The independent snapshot run started at nominal thermal state, 65% battery. The control also started nominal, at 60%. Both used resident Q8, NVFP4 experts, a 2,048-token context, a 256 MiB expert cache, greedy decoding and a ten-token output cap. Each arm loaded its model once. Short replies and one sample per stage limit the inference to this workload. The fourth control stage never ran.

Candidate stage 4 reached 30.30–30.52 seconds at serious or critical thermal state.
[Combined native measurements](iphone14-system-prefix.json) · [Independent candidate receipt](iphone14-system-prefix-followup.json) · [Protocol](iphone-quality.md#independent-snapshot-follow-up)
