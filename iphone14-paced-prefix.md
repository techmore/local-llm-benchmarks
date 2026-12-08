# Thermal pacing with Q8 prefix reuse on iPhone 14 Pro

**Pacing cleared all four thermal stages** and saved all four replies. After nominal entry, the session took **304.74 s**, compared with **111.42 s** for the historical unpaced run. The first follow-up waited **183.47 s** for text, including cooling. All 4 saved replies matched the reference token IDs. The longest between-turn pacing wait was 172.3 s after stage 1. Qualified for the separate nine-turn pilot.

| Stage | Native prefill (s), unpaced / paced | Wait before submit (s), unpaced / paced | Wait-inclusive first text (s), unpaced / paced | Ready to saved reply (s), unpaced / paced |
| --- | ---: | ---: | ---: | ---: |
| Capture · repeat sentence | 26.92 / 27.51 | 160.00 / 5.22 | 205.58 / 51.19 | 212.26 / 59.05 |
| Continue · recall color | 10.80 / 11.16 | 0.01 / 172.30 | 10.82 / 183.47 | 12.70 / 185.71 |
| Fresh chat · return digit | 8.70 / 9.22 | 0.01 / 5.15 | 8.71 / 14.38 | 10.26 / 15.92 |
| Fresh chat · greeting | 7.56 / 8.44 | 0.00 / 5.17 | 7.56 / 13.63 | 11.12 / 17.90 |

The first request’s wait starts at initial preflight. Later requests assume the next fixed prompt is ready the moment the previous native reply finishes. Wait-inclusive first text adds the interval before submission to the first non-whitespace engine callback after submission. Native prefill excludes loading and deliberate waits. The foreground fixture measured engine callbacks. Transport, screen painting and human typing were unmeasured.

| Session span | Unpaced | Paced |
| --- | ---: | ---: |
| Initial preflight | 159.99 s | 5.21 s |
| Model load | 18.64 s | 18.45 s |
| After nominal start through terminal recovery | 111.42 s | 304.74 s |
| Including initial preflight and terminal recovery | 271.41 s | 309.95 s |

| Stage | Thermal verdict, unpaced / paced | Peak iOS state, paced | Post-reply observation, paced (s) | Prefix hits, unpaced / paced | Sampled IDs matched |
| --- | --- | --- | ---: | ---: | --- |
| Capture · repeat sentence | clean / clean | fair | 172.29 | 0 / 0 | yes |
| Continue · recall color | clean / clean | nominal | 5.14 | 0 / 0 | yes |
| Fresh chat · return digit | clean / clean | nominal | 5.16 | 1 / 1 | yes |
| Fresh chat · greeting | rework / clean | nominal | 30.33 | 2 / 2 | yes |

The comparison uses separate physical runs with one observation per stage. The historical prefix-only run saved all four replies and crossed the hot-time cutoff in fourth-stage recovery. The paced arm used the same snapshot and weights, with default speculative expert routing. It required five continuous observed nominal seconds before model load and each later submission. Each between-turn wait remained under the preceding stage’s thermal monitor. Total monitored between-turn pacing time was **182.57 s**. None of the four stages recorded serious or critical thermal state.

Initial nominal preflight was 159.99 s in the historical run and 5.21 s in the paced run. Entry battery was 65% in the reference (charging) and 70% in the paced arm (charging). After the nominal entry marker the comparison includes model loading, generation and every observed between-turn and terminal wait.

All four token-ID vectors and cumulative restore counts matched. This result permits the separate nine-turn fixture under the registered gate. It provides one observation on four short prompts.

## Earlier interrupted attempt

The first attempt started at 75% battery (unplugged) and entered at nominal after 5.20 s and opened the model in 18.753 s. It exited before returning an answer or emitting a stage verdict or terminal event. Its timings are separate from the retry.

[Sanitized timing receipt](iphone14-paced-prefix.json) · [Historical prefix-only reference](iphone14-system-prefix-followup.json) · [Pacing protocol](iphone-quality.md#thermal-pacing-with-q8-prefix-reuse) · [Where reply time goes](iphone-latency-priorities.md)
