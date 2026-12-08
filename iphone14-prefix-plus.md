# Q8 prefix reuse with speculative multirow expert routing disabled

Disabling speculative routing increased prefill time on every stage. Total native prefill rose from **53.98 to 65.30 seconds (+21.0%)**. Keep speculative routing enabled on this Q8 configuration.

The prefix-plus candidate returned **4/4 replies** and cleared **3/4 thermal stages**. Sampled token IDs matched the earlier prefix-only run on **4/4** comparable replies. The prefix-only reference returned all four replies and crossed the thermal cutoff during fourth-stage recovery.

| Stage | Prefix only (s) | Prefix plus (s) | Seconds saved | Prompt tokens, only / plus | IDs match | Thermal gate, only / plus |
| --- | ---: | ---: | ---: | ---: | --- | --- |
| Capture · repeat sentence | 26.916 | 32.333 | -5.417 | 74 / 74 | yes | clean / clean |
| Continue · recall color | 10.803 | 12.922 | -2.119 | 30 / 30 | yes | clean / clean |
| Fresh chat · return digit | 8.702 | 10.593 | -1.890 | 23 / 23 | yes | clean / clean |
| Fresh chat · greeting | 7.557 | 9.448 | -1.891 | 20 / 20 | yes | rework / rework |

The candidate disabled speculative next-layer expert routing during multirow prefill. Both arms retained 16-row prefill chunks, the same single-row decode routing, a bounded 48-position system-prefix snapshot and ordinary on-demand Q8 weights. Both used the same four prompts, greedy decoding and a ten-token cap. Stage 2 continued the original conversation. Stages 3 and 4 each reset the conversation while keeping the model loaded. Native prefill excludes model load. Positive seconds saved means the prefix-plus run finished prefill sooner.

The native counter recorded 429 skipped speculative next-layer expert forecasts during multirow prefill. Storage traffic was unmeasured.

Across the 4 stages with both timings, native prefill summed to 53.978 s for prefix only and 65.295 s for prefix plus. These are separate historical and candidate runs, with one observation per stage.

| Stage | First text, only / plus (s) | Full turn, only / plus (s) | Cumulative prefix hits, only / plus | Peak iOS thermal class, only / plus |
| --- | ---: | ---: | ---: | --- |
| Capture · repeat sentence | 45.586 / 51.164 | 52.264 / 58.035 | 0 / 0 | fair / fair |
| Continue · recall color | 10.806 / 12.926 | 12.680 / 15.007 | 0 / 0 | fair / fair |
| Fresh chat · return digit | 8.706 / 10.598 | 10.254 / 12.046 | 1 / 1 | fair / fair |
| Fresh chat · greeting | 7.560 / 9.450 | 11.112 / 13.852 | 2 / 2 | serious / serious |

Both runs entered from nominal thermal state. The reference started at 65% battery (charging) and the candidate at 70% (charging). Model load was 18.639 s in the reference and 18.820 s in the candidate.

Stage 4 recorded 30.46–30.65 seconds at serious or critical thermal state.
The cutoff occurred during recovery after the fourth reply.

## Interrupted first attempt

The first launch opened the model in 18.362 seconds. Its recovered first reply used 32.193 seconds of native prefill and produced first text in 50.568 seconds. All sampled IDs matched the reference, the snapshot restore count was 0, and the first stage cleared the gate. The developer console lost its connection and the harness restored the production app. No terminal event or later stages were recovered. The paired timings above use the detached retry only.

[Candidate timings and token parity](iphone14-prefix-plus.json) · [Reference measurements](iphone14-system-prefix-followup.json) · [Earlier uncached comparison](iphone14-system-prefix.md)
