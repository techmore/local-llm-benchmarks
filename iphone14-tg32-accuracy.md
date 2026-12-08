# Qwen 4 accuracy on iPhone 14 Pro with the A16 Metal kernel

The same physical iPhone 14 Pro ran both resident formats using the same signed TensorFold binary and Qwen 4 NVFP4 checkpoint. The sole mode switch selected resident MLX8 or MLX4. Both used a 2,048-token context, a 256 MiB cache setting (254.8 MiB for 151 expert slots), greedy decode, and a 48-token cap. The engine reset conversational state before each prompt and loaded once per two-question session.

| Resident format | Completed / planned | Strict answers | Correct content | Hit the output cap |
|---|---:|---:|---:|---:|
| Q8 | 2/6 | 0/2 | 1/2 | 0 |
| Q4 | 4/6 | 0/4 | 0/4 | 2 |

In the paired set, both formats returned different wrong arithmetic answers. Q8 gave the correct ordering inside a Markdown fence (1/2 for content). Q4 reached its output cap while explaining the constraints (0/2 for content). The two additional Q4-only questions ran at critical thermal state and both failed.

The strict score accepts the requested integer or a whole reply that parses as the expected JSON array. The content score also accepts a single correctly formatted value embedded in markup. A response that explains the task without returning the requested result fails both checks. The fixtures cover arithmetic, ordering, record filtering and a Python trace. This small test measures the listed prompts on one device.

## Per-turn measurements

| Block and case | Mode | Prompt tokens | Generated tokens | First visible text, s | Decode, tokens/s | Peak footprint, GiB | Thermal before → after |
|---|---|---:|---:|---:|---:|---:|---|
| 1 · arithmetic | Q8 | 97 | 2 | 36.58 | 0.81 | 2.98 | serious → serious |
| 1 · ordering | Q8 | 96 | 17 | 35.65 | 1.15 | 2.98 | serious → serious |
| 1 · arithmetic | Q4 | 97 | 2 | 29.66 | 1.50 | 1.92 | serious → serious |
| 1 · ordering | Q4 | 96 | 48 | 34.38 | 1.76 | 1.92 | serious → critical |
| 2 · structured filter | Q4 | 108 | 14 | 36.50 | 1.36 | 1.92 | critical → critical |
| 2 · code trace | Q4 | 124 | 48 | 39.85 | 1.54 | 1.92 | critical → critical |

Decode rates divide the number of generated tokens by measured decode time. Reply lengths and thermal states differ, so these question timings are descriptive. The long matched-transcript workload and first-digit probe are separate experiments.

The controller paused new launches after detecting critical thermal state in block 1 Q4 ordering, block 2 Q4 structured filter, block 2 Q4 code trace. The first block used a 12-second idle interval between sessions. The retry began after about 3 minutes and 16 seconds idle, and both retry turns began and ended at critical thermal state. The controller stopped before the next session. It checked thermal state after each two-turn session.

There are 6 scheduled runs without a sample. The raw data names each pending prompt and mode.

The paired digit result, the earlier generic Q4 termination, and engine source details are in the parent experiment. Sustained decode, long-context retrieval and quality generalization remain unverified by this accuracy suite.

[Resident-weight experiment](iphone14-resident.md) · [Protocol, replies, timings and pending runs](iphone14-tg32-accuracy-results.json)
