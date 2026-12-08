# Qwen 4 prefix reuse on the iPhone Multi-IF pilot

The iPhone completed **0 of nine planned prompts**. Generation stopped during the first reply after 104 generated tokens. No reply was eligible for the official scorer, so strict accuracy and all 27 planned checks remain unmeasured.

| Conversation | Turn | Result | Checks passed | Fresh / generated tokens | First text (s) | Prefill (s) | Cumulative prefix hits | Thermal verdict |
| --- | ---: | --- | ---: | ---: | ---: | ---: | ---: | --- |
| 1582:0:en | 1 | Incomplete | — | 116 / 104 | 41.94 | 41.93 | 0 | rework |
| 1582:0:en | 2 | Unrun | — | — | — | — | — | — |
| 1582:0:en | 3 | Unrun | — | — | — | — | — | — |
| 2268:7:en | 1 | Unrun | — | — | — | — | — | — |
| 2268:7:en | 2 | Unrun | — | — | — | — | — | — |
| 2268:7:en | 3 | Unrun | — | — | — | — | — | — |
| 3204:2:en | 1 | Unrun | — | — | — | — | — | — |
| 3204:2:en | 2 | Unrun | — | — | — | — | — | — |
| 3204:2:en | 3 | Unrun | — | — | — | — | — | — |

## Thermal and runtime conditions

The single foreground process started from iOS nominal after 43.5 s of preflight. Model load took 18.08 s. The receipt ended 110.2 s after nominal entry. Per-turn timings exclude model load. The starting battery reading was 70% (charging), with low-power mode off.

The last measured stage reached serious heat. The gate estimated 30.23–30.28 s at serious or critical. The stage stops when the observed lower bound exceeds 30 s. The public record includes the interrupted reply’s token counts and timings.

## Comparison with resident Q8

The historical control completed nine prompts, scored 3/9 strict and passed 20/27 checks. Its thermal gate waited between turns and allowed an ongoing reply to finish. This rerun also monitors heat during generation, so completion and wall time depend on different stop conditions. No reply finished, so full sampled-token and text parity remain unmeasured. The run ended before either conversation reset and recorded zero prefix restores. [Historical control](iphone14-multi-if.md)

Both runs use RadixArk Qwen4-35B-A3B-NVFP4, resident Q8 projections, a 2,048-token context, 256 MiB of expert cache, greedy decoding and a cap of 256 output tokens per reply. Three fixed three-turn conversations retain their own previous replies. The fixture resets before prompts four and seven if reached. This run enables exact system-prefix reuse across those resets while keeping ordinary speculative expert reads enabled.

The pinned adapter verifies the dataset and official scorer hashes and seeds language detection with zero. Each completed response is scored verbatim. A strict pass requires all constraints for that prompt to pass. Replies at the cap remain eligible, and missing replies remain unscored. [Registered procedure](iphone-quality.md) · [Pinned scorer](https://github.com/facebookresearch/Multi-IF/tree/1cdb53ed18499ad729e0766e5d3099dd5344406f)

[Full native measurements and transcript](iphone14-multi-if-prefix.json) · [Replayable grader input](iphone14-multi-if-prefix-replies.jsonl)
