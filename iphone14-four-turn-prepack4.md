# Four-turn iPhone test · Q8 prepacked resident weights

The iPhone completed **3/4** turns. The thermal gate returned **rework**. Each arm ran on a freshly opened model in a foreground app process that was already running. No cold app-launch latency was measured.

| Turn | Ready to first text, including preparation (s) | Submit to first text (s) | Ready to saved answer (s) | Fresh / generated tokens | Peak iOS thermal class | Estimated hot time (s) |
| ---: | ---: | ---: | ---: | ---: | --- | ---: |
| 1 | 37.42 | 37.42 | 45.88 | 74 / 8 | fair | 0.0–0.0 |
| 2 | 10.77 | 10.77 | 12.72 | 30 / 2 | fair | 0.0–0.0 |
| 3 | 7.69 | 7.69 | 8.86 | 20 / 1 | fair | 0.0–0.0 |

Timing starts at the per-turn ready marker or the submit marker and ends at the first non-whitespace engine fragment. Screen paint and network delivery were unmeasured. Fresh token counts cover the generation call. Separate prefix preparation, when enabled, appears in the raw events.

At entry the phone reported nominal thermal state, 45% battery and charging. Case and surface were unconfirmed.

Turn 1 passed the normalized reference check: **true**. Exact match: **true**.

Turn 2 passed the normalized reference check: **true**. Exact match: **false**.

Turn 3 passed the normalized reference check: **true**. Exact match: **true**.

Stage 4 crossed the thermal cutoff before it saved a reply. iOS serious-or-critical time was bounded at 30.33–30.41 seconds. Keep the Q8 on-demand control as the sustained reference.

## Paired comparison

Each turn has one observation per arm. Latencies are in seconds.

| Turn | Ready → first, control / candidate | Submit → first, control / candidate | Identical reply hash |
| ---: | ---: | ---: | --- |
| 1 | 46.32 / 37.42 | 46.32 / 37.42 | yes |
| 2 | 10.80 / 10.77 | 10.80 / 10.77 | yes |
| 3 | 7.77 / 7.69 | 7.77 / 7.69 | yes |

On-demand model load measured **19.38 s** with on-phone conversion and **10.52 s** using Mac-prepacked Q8. The native loader accepted the package for all 425 resident matrices. Both configurations stream NVFP4 experts from the same checkpoint. Each has one timed model load and the operating-system file cache was uncontrolled.

[Registered four-turn protocol](iphone-quality.md#four-turn-follow-on) · [Sanitized receipt](iphone14-four-turn-prepack4.json) · [Independent Multi-IF quality pilot](iphone14-multi-if.md)
