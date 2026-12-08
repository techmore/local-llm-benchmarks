# LFM3-1.7B on the iPhone 14 Pro

8/9 Multi-IF replies completed, 7 strict passes and 22/23 individual checks passed. Known-answer fixtures returned 0 exact answers among 6 completed of six planned.

| Nine-turn Multi-IF | LFM3-1.7B Q4_K_M | Historical Qwen 4 NVFP4, resident Q8 |
| --- | ---: | ---: |
| Replies completed | 8/9 | 9/9 |
| Strict prompt passes | 7/8 scored | 3/9 scored |
| Individual checks passed | 22/23 scored | 20/27 scored |
| Median per-turn decode | 33.76 tok/s | 1.83 tok/s |
| Session elapsed | 69.3 s | 1,574 s |
| Strict passes per elapsed minute | 6.064 | 0.114 |

The session clock includes initial thermal preflight, model load, generation and thermal recovery. The historical Qwen clock starts at the first app event and includes its between-turn cooling waits. The two runs used different thermal policies, runtimes and tokenizers. Per-token speeds describe each tokenizer. Correct replies per elapsed minute counts complete replies satisfying every checked instruction. Both sessions used the same public prompts, 2,048-token context, greedy sampling and 256-token output limit. [Qwen results and conditions](iphone14-multi-if.md) · [Registered comparison](iphone-lfm3-protocol.md)

## Known-answer accuracy

The model passed 0/6 exact checks and 0/6 content checks among completed prompts. The table keeps all six planned cases. The two integer tasks cover arithmetic, two ordering tasks require the correct job sequence, and the other tasks cover filtering and Python tracing.

| Fixture | Expected | LFM exact | LFM content | Historical Qwen exact | Historical Qwen content |
| --- | --- | --- | --- | --- | --- |
| arithmetic-17 | `28` | Fail | Fail | Fail | Fail |
| ordering-17 | `["fir", "elm", "pine", "ash"]` | Fail | Fail | Fail | Pass |
| structured_filter-17 | `["ash", "pine"]` | Fail | Fail | — | — |
| code_trace-17 | `-24` | Fail | Fail | — | — |
| arithmetic-29 | `59` | Fail | Fail | — | — |
| ordering-29 | `["yew", "fir", "ash", "pine"]` | Fail | Fail | — | — |

4 completed replies reached the 48-token budget. The first ordering answer returned a valid JSON array in the wrong order, and the filtering answer included an extra item.
On the second arithmetic problem, LFM3 wrote the correct value, 59, inside an explanation. The prompt required only the final integer. Neither exact grading nor the preregistered content parser accepted the reply.

Both model configurations completed 2 of the same six cases. Each single-turn case used a fresh conversation and a 48-token cap. This small set tests the named skills. [Qwen task-level evidence](iphone14-tg32-accuracy.md)

## Timings and conditions

Multi-IF terminal reason was `ThermalReworkInRecovery`. Model load took 0.19 s. The phone entered from nominal at 75% (charging).

Known-answer terminal reason was `complete`. Model load took 0.22 s. The phone entered from nominal at 75% (charging).

| Multi-IF turn | Strict | New prompt tokens | Output tokens | Native prefill (s) | First visible fragment after submit (s) | Full turn (s) |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1582:0:en/1 | Pass | 105 | 98 | 0.59 | 0.59 | 3.54 |
| 1582:0:en/2 | Pass | 27 | 101 | 0.13 | 0.13 | 3.13 |
| 1582:0:en/3 | Pass | 40 | 109 | 0.29 | 0.29 | 3.53 |
| 2268:7:en/1 | Pass | 96 | 153 | 0.37 | 0.37 | 4.86 |
| 2268:7:en/2 | Pass | 31 | 162 | 0.11 | 0.11 | 4.90 |
| 2268:7:en/3 | Pass | 31 | 162 | 0.11 | 0.11 | 4.90 |
| 3204:2:en/1 | Pass | 99 | 256 | 0.35 | 0.35 | 7.88 |
| 3204:2:en/2 | Fail | 383 | 256 | 1.04 | 1.04 | 8.62 |

An earlier app build exited when iOS required a scene-based window lifecycle. It produced no inference or timing samples. The benchmark used the corrected independent app and the same on-device model file.

The benchmark read and verified the 1.10 GB file immediately before opening it, so the first model-open measurement had a warmed file cache. First-fragment timing excludes model load. The per-turn receipt includes restored or replayed history behavior and thermal bounds. The native harness uses llama.cpp on the phone and LFM3’s non-thinking chat format. [Measurements and known-answer replies](iphone14-lfm3.json) · [Replayable Multi-IF replies](iphone14-lfm3-replies.jsonl) · [Official weights](https://huggingface.co/LiquidAI/LFM3-1.7B-GGUF)
