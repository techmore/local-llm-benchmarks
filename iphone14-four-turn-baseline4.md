# Four-turn iPhone test · Q8 on-demand control

The iPhone completed **4/4** turns. The thermal gate returned **clean**. The control opened the model inside an already-running foreground app. The clock starts when the fixture is ready for turn one.

| Turn | Ready to first text, including preparation (s) | Submit to first text (s) | Ready to saved answer (s) | Fresh / generated tokens | Peak iOS thermal class | Estimated hot time (s) |
| ---: | ---: | ---: | ---: | ---: | --- | ---: |
| 1 | 46.32 | 46.32 | 52.20 | 74 / 8 | nominal | 0.0–0.0 |
| 2 | 10.80 | 10.80 | 13.57 | 30 / 2 | nominal | 0.0–0.0 |
| 3 | 7.77 | 7.77 | 9.17 | 20 / 1 | nominal | 0.0–0.0 |
| 4 | 15.25 | 15.25 | 46.53 | 42 / 62 | fair | 0.0–0.0 |

The original attempt stopped in turn one after the phone changed networks and iOS suspended the app. Its trace retained a model-open time of 18.21 seconds and zero completed replies. The table covers the retry.

Timing starts at the per-turn ready marker or the submit marker and ends at the first non-whitespace engine fragment. Screen paint and network delivery were unmeasured. Fresh token counts cover the generation call. Separate prefix preparation, when enabled, appears in the raw events.

At entry the phone reported nominal thermal state, 35% battery and charging. Case and surface were unconfirmed.

All three short replies matched after case and punctuation normalization. Two matched exactly. The second reply capitalized “Purple boat.”

The story contained **50 words**, with **4/4** registered checks passed. It stayed within 40–60 whitespace-separated words and included the whole words “purple,” “boat” and “lake.”

> The purple boat drifted silently across the quiet lake at dawn. Its violet hull reflected perfectly on the glassy water. A single oar rested inside. No one rowed it anywhere in particular. The boat simply existed, beautiful and unhurried, until the sun climbed high and the lake began to shimmer.

The final recovery observation lasted 30.49 seconds.

[Registered four-turn protocol](iphone-quality.md#four-turn-follow-on) · [Sanitized receipt](iphone14-four-turn-baseline4.json) · [Independent Multi-IF quality pilot](iphone14-multi-if.md)
