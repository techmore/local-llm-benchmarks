# Four-turn iPhone test · Q8 prefix priming

The iPhone completed **3/4** turns. The thermal gate returned **rework**. During the fourth turn, iOS remained at serious thermal state for an estimated **30.39–30.69 seconds**. The preset cutoff stopped generation before a story was saved. The model opened inside an already-running foreground app.

| Turn | Ready to first text, including preparation (s) | Submit to first text (s) | Ready to saved answer (s) | Fresh / generated tokens | Peak iOS thermal class | Estimated hot time (s) |
| ---: | ---: | ---: | ---: | ---: | --- | ---: |
| 1 | 44.47 | 7.17 | 50.01 | 18 / 8 | fair | 0.0–0.0 |
| 2 | 12.15 | 9.83 | 14.07 | 25 / 2 | fair | 0.0–0.0 |
| 3 | 7.83 | 5.09 | 9.10 | 15 / 1 | fair | 0.0–0.0 |
| 4 | unavailable | unavailable | unavailable | unavailable | serious | 30.39–30.69 |

Timing starts at the per-turn ready marker or the submit marker and ends at the first non-whitespace engine fragment. Screen paint and network delivery were unmeasured. Fresh token counts cover the generation call. Separate prefix preparation, when enabled, appears in the raw events.

At entry the phone reported fair thermal state, 35% battery and charging. Case and surface were unconfirmed.

All three saved answers exactly matched the control reply hashes. Two matched the reference strings exactly, and the third differed only in capitalization. The fourth story has no score.

## Paired comparison

Each turn has one observation per arm. On turn one, preparation reduced submit-to-first text from 46.32 to 7.17 seconds. Including the preparation itself, time to first text changed from 46.32 to 44.47 seconds. Turns two and three both took longer with preparation included.

Both arms started charging at 35% battery. The control started nominal and the candidate started fair, so these data cannot isolate the thermal effect of priming. Keep on-demand Q8 as the control and rework prefix priming before testing a longer conversation. [On-demand Q8 control](iphone14-four-turn-baseline4.md)

| Turn | Ready → first, control / primed | Submit → first, control / primed | Identical reply hash |
| ---: | ---: | ---: | --- |
| 1 | 46.32 / 44.47 | 46.32 / 7.17 | yes |
| 2 | 10.80 / 12.15 | 10.80 / 9.83 | yes |
| 3 | 7.77 / 7.83 | 7.77 / 5.09 | yes |

[Registered four-turn protocol](iphone-quality.md#four-turn-follow-on) · [Sanitized receipt](iphone14-four-turn-prime4.json) · [Independent Multi-IF quality pilot](iphone14-multi-if.md)
