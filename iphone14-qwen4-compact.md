# iPhone 14 Pro · Compact Qwen4 vs NVFP4

One on-device run of the first public English Multi-IF prompt, `1582:0:en/1`, compared with the same prompt from the saved NVFP4 pilot.

| Metric | NVFP4 experts · resident Q8 | Q2_K experts · Q6 skeleton · IQ4_NL PLE |
| --- | ---: | ---: |
| Weight files (GB) | 46.92 | 25.24 |
| Load (s) | 17.77 | 6.24 |
| Prompt tokens | 116 | 116 |
| First visible text after submission (s) | 41.99 | 39.09 |
| Prefill (s) | 41.98 | 39.09 |
| Prefill (tok/s) | 2.76 | 2.97 |
| Decode (tok/s) | 2.08 | 2.17 |
| Generated tokens | 173 | 131 |
| Submission to end of generation (s) | 125.28 | 99.42 |
| Peak process footprint (GiB) | 2.99 | 2.74 |
| Visible reply completed | Yes | Yes |
| Terminal outcome | eos | eos |
| Strict instruction checks | 3/3 | 3/3 |
| OS thermal state from load/submit to reply | nominal → fair | nominal → nominal |
| Peak sampled OS thermal state during response | fair | nominal |
| Peak OS thermal state through recovery | Unmeasured for the matched turn | nominal |
| Serious or critical heat through recovery | Unmeasured for the matched turn | 0.00–0.00 s |

Candidate thermal gate: `clean`. Largest thermal sampling gap: 0.52 s. iOS thermal categories come from `ProcessInfo` and do not give a temperature in degrees.

The controls used the same public prompt and system instruction, greedy sampling, thinking off, 2,048 context tokens and a 256-token cap. The checkpoint, runtime, and prefill implementation changed together. This sample describes the two complete configurations under their recorded conditions. Quantization’s individual effect and sustained performance remain unmeasured.

Candidate load includes tokenizer setup and engine initialization. Baseline load uses its native session timer. Candidate decode counts the terminal token if sampled. The recorded decode values use each runtime’s own token counters. Only completed visible replies are scored.

Dataset revision `0ab97ce0b45c7f57772e8ba2ac1616f4b00bd3aa`. Scorer revision `1cdb53ed18499ad729e0766e5d3099dd5344406f`. Candidate weights `814bb697ede4b6a3e28d9c6780bf4c88b86b9e21` and smol-metal `c35f44135becd4dd670f19c254f9e99364ab6e87`.

[Saved NVFP4 baseline](iphone14-multi-if.md) · [Numeric data](iphone14-qwen4-compact.json) · [Device receipt](iphone14-qwen4-compact-receipt.jsonl)
