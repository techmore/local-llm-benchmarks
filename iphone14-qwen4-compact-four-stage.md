# iPhone 14 Pro · Compact Qwen4 four-stage gate

The same four prompts as the saved iPhone gate, with one loaded compact model instance. Stage 2 reused the live conversation. Stages 3 and 4 reset sequence state while keeping the model loaded. After five nominal seconds at startup, the stages ran back-to-back with a 30-second recovery sample after the fourth reply. Each reply was capped at ten generated tokens.

## 8 prefill rows

4/4 replies completed, 4/4 passed their instruction checks, and 4/4 stages were thermally clean. Device terminal outcome: `clean`.

| Stage | Accuracy | Prefill (s) | First text (s) | Peak iOS state | Hot time upper bound (s) |
| --- | --- | ---: | ---: | --- | ---: |
| 1 · Repeat sentence | Pass | 26.35 | 26.35 | nominal | 0.00 |
| 2 · Recall color | Pass | 8.02 | 8.02 | nominal | 0.00 |
| 3 · Fresh digit | Pass | 19.03 | 19.03 | nominal | 0.00 |
| 4 · Fresh Vietnamese greeting | Pass | 17.97 | 17.97 | nominal | 0.00 |

Battery at launch: 100% (full). Model load: 3.33 s. Launch to terminal receipt: 119.05 s.

## 16 prefill rows

4/4 replies completed, 4/4 passed their instruction checks, and 4/4 stages were thermally clean. Device terminal outcome: `clean`.

| Stage | Accuracy | Prefill (s) | First text (s) | Peak iOS state | Hot time upper bound (s) |
| --- | --- | ---: | ---: | --- | ---: |
| 1 · Repeat sentence | Pass | 20.18 | 20.18 | nominal | 0.00 |
| 2 · Recall color | Pass | 5.51 | 5.51 | nominal | 0.00 |
| 3 · Fresh digit | Pass | 18.53 | 18.53 | nominal | 0.00 |
| 4 · Fresh Vietnamese greeting | Pass | 14.88 | 14.89 | nominal | 0.00 |

Battery at launch: 100% (charging). Model load: 3.30 s. Launch to terminal receipt: 108.83 s.

## Same 116-token prompt used in the original 39-second prefill

| Prefill rows | Prefill (s) | First text (s) | Decode (tok/s) | Strict instruction checks | Peak iOS state |
| ---: | ---: | ---: | ---: | ---: | --- |
| 8 | 36.39 | 36.39 | 2.22 | 3/3 | nominal |
| 16 | 30.42 | 30.42 | 2.20 | 3/3 | nominal |

The 16-row run took 16.4% less prefill time than the same-build eight-row control.


The sampled token IDs differed between the two configurations. The strict score above measures instruction compliance.

Stage 1 is checked for the exact sentence, stage 2 for the two words “purple boat” with case and final punctuation ignored, stage 3 for the single digit, and stage 4 for a recognized Vietnamese greeting. The matched long-prompt comparison uses the pinned Multi-IF scorer. iOS reports thermal categories rather than temperature. These are single observations per configuration.

[Prior compact Qwen4 run](iphone14-qwen4-compact.md) · [Thermal protocol](iphone-quality.md) · [Raw data](iphone14-qwen4-compact-four-stage.json)
