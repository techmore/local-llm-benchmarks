# Inkling 2 Mini Multi-IF on M1 Pro

At the lowest documented reasoning effort, Inkling delivered **0/9 visible replies** within a 256-token cap. Setting llama.cpp's reasoning budget to zero produced **0/9 visible replies** under the same cap. Both runs returned a terminal event for all nine requests.

| Configuration | Visible replies | Strict turns | Individual checks | Capped | Turns with streamed reasoning | Median native decode |
|---|---:|---:|---:|---:|---:|---:|
| minimum effort | 0/9 | 0/9 | 0/27 | 9/9 | 9/9 | 13.78 tok/s |
| zero reasoning budget | 0/9 | 0/9 | 0/27 | 9/9 | 0/9 | 12.93 tok/s |

The native token rate counts everything the server generated. Only the visible answer went into the strict scorer and the following turn's assistant history. The requests used the same system text and user turns as the Qwen Mac pilot, with Inkling's native chat template. A zero reasoning budget is a llama.cpp control, while minimum effort is an Inkling template setting. [Inkling model card](https://huggingface.co/thinkingmachines/Inkling-2-Mini) · [Qwen 4 Mac pilot](mac-multi-if.md)

## Per-turn timings

| Mode | Case | Turn | Prompt total | Prefix reused | Prefill, s | First visible, s | Generated | Decode, tok/s | Visible |
|---|---|---:|---:|---:|---:|---:|---:|---:|---|
| minimum effort | 1582:0:en | 1 | 109 | 0 | 1.926 | — | 256 | 13.73 | No |
| minimum effort | 1582:0:en | 2 | 131 | 105 | 0.762 | — | 256 | 14.27 | No |
| minimum effort | 1582:0:en | 3 | 166 | 127 | 1.142 | — | 256 | 13.78 | No |
| minimum effort | 2268:7:en | 1 | 98 | 0 | 1.596 | — | 256 | 14.48 | No |
| minimum effort | 2268:7:en | 2 | 125 | 94 | 0.964 | — | 256 | 14.66 | No |
| minimum effort | 2268:7:en | 3 | 152 | 121 | 0.931 | — | 256 | 12.86 | No |
| minimum effort | 3204:2:en | 1 | 104 | 0 | 1.782 | — | 256 | 12.77 | No |
| minimum effort | 3204:2:en | 2 | 129 | 100 | 1.173 | — | 256 | 14.10 | No |
| minimum effort | 3204:2:en | 3 | 151 | 125 | 0.943 | — | 256 | 12.95 | No |
| zero reasoning budget | 1582:0:en | 1 | 109 | 0 | 1.790 | — | 256 | 13.56 | No |
| zero reasoning budget | 1582:0:en | 2 | 131 | 105 | 0.847 | — | 256 | 12.92 | No |
| zero reasoning budget | 1582:0:en | 3 | 166 | 127 | 1.279 | — | 256 | 13.04 | No |
| zero reasoning budget | 2268:7:en | 1 | 98 | 0 | 1.768 | — | 256 | 12.75 | No |
| zero reasoning budget | 2268:7:en | 2 | 125 | 94 | 1.047 | — | 256 | 12.93 | No |
| zero reasoning budget | 2268:7:en | 3 | 152 | 121 | 1.046 | — | 256 | 12.72 | No |
| zero reasoning budget | 3204:2:en | 1 | 104 | 0 | 1.667 | — | 256 | 13.68 | No |
| zero reasoning budget | 3204:2:en | 2 | 129 | 100 | 1.035 | — | 256 | 13.31 | No |
| zero reasoning budget | 3204:2:en | 3 | 151 | 125 | 0.870 | — | 256 | 12.58 | No |

The 32 GiB Apple M1 Pro ran macOS 27.2.1 using llama.cpp 1.1.1 build 12977. It loaded a single published GSQ-RCO Q2_K_XL GGUF (9.79 GB, 3.00 average bits per weight) after verifying size and SHA-256. The same file served both runs. The benchmark used Metal with a 2,048-token context, greedy sampling, and no draft or vision projector. llama.cpp turned off Flash Attention at startup. [Verified model file](https://huggingface.co/ISTA-DASLab/Inkling-2-Mini-GSQ-RCO-GGUF/blob/f0da1097633dd7c2f5733e4077cff861be122245/Inkling-2-Mini-GSQ-RCO-Q2_K_XL.gguf)

Each conversation started with no cached prefix. Follow-ups preserved the actual visible transcript and reused 672 prefix tokens at minimum effort and 672 with a zero budget. The two server startups took 1.73 s and 1.66 s, respectively, measured from model loading to server readiness. Thermal state sampled around each turn was nominal for minimum effort and nominal for zero budget.

An initial minimum-effort capture was overwritten when the zero-budget test started. Its original terminal summary was nine completed requests and zero strict passes. The minimum-effort rows shown here came from an independent repeat with the same settings.

This pilot uses a smaller mixed-precision Inkling file and a different model and tokenizer from the Mac Qwen UD-IQ4_XS run. The fixed prompts and output budget are shared. [Pinned scorer adapter](multi_if_phone.py)

[Raw public prompts, visible replies, timings and check results](mac-inkling-multi-if-results.json)
