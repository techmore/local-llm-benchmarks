# Inkling 2 Mini AD-IQ1_S on iPhone 14 Pro

0/9 prompts produced a completed visible answer. 0/9 native generations reached EOS or their token cap. Strict answer accuracy is unmeasured. None of the 27 planned checks had a completed visible answer to evaluate. Terminal status was `stopped` with reason `ThermalRework`.

The fixture schedules three preselected Multi-IF conversations, each with three turns. The 2,048-token context resets between conversations. Generation uses greedy sampling, 256 output tokens including channel markers and hidden reasoning, and the checkpoint’s native template at zero thinking effort. The model selects its output channel. [Fixed prompts and pinned strict scorer](multi_if_phone.py)

Only completed, nonempty assistant text enters the quality score. A budget-limited turn that produces only private reasoning contributes an empty assistant message to the next prompt. The data flags later replies conditioned on an empty prior turn. The grader sees no reasoning text. The separate short digit test prefills the text channel. [Digit-test protocol](iphone14-inkling-pilot.md)

| Turn | Native finish | Raw / hidden / visible tokens | First visible | Turn time | Strict checks |
|---|---|---:|---:|---:|---:|
| 1582:0:en/1 | ThermalRework | 46 / 44 / 0 | — | 120.63 s | — |
| 1582:0:en/2 | Unsubmitted | — | — | — | — |
| 1582:0:en/3 | Unsubmitted | — | — | — | — |
| 2268:7:en/1 | Unsubmitted | — | — | — | — |
| 2268:7:en/2 | Unsubmitted | — | — | — | — |
| 2268:7:en/3 | Unsubmitted | — | — | — | — |
| 3204:2:en/1 | Unsubmitted | — | — | — | — |
| 3204:2:en/2 | Unsubmitted | — | — | — | — |
| 3204:2:en/3 | Unsubmitted | — | — | — | — |

The iPhone used upstream llama.cpp b13083 with CPU mmap, lazy row loading, two CPU threads, eight-row batches, and zero GPU layers. The phone read and verified the complete GGUF before the timed model open. First visible time runs from prompt submission to the first nonwhitespace text update on the main thread. Raw token counts include generated channel markers and exclude terminal EOS. [AtomicChat checkpoint](https://huggingface.co/AtomicChat/Inkling-2-Mini-GGUF/tree/412917a4dbf42232b5366e00e5913926e63f2973)

[Per-turn visible answers, scores and native measurements](iphone14-inkling-multi-if.json)
