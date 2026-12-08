# Multi-IF on the iPhone 14 Pro

The resident-Q8 baseline satisfied every official instruction on **3 of 9 completed prompts**. It passed **20 of 27 individual checks** across the completed prompts. Three prespecified three-turn conversations supplied nine planned prompts and 27 checks. This English-tagged pilot includes requested Vietnamese output. The score measures compliance with verifiable instructions. Relevance and factual accuracy require separate evaluation.

| Turn position | Completed / planned prompts | Strict prompt passes / completed | Individual checks passed / scored | Replies at cap |
| --- | ---: | ---: | ---: | ---: |
| 1 | 3/3 | 2/3 | 5/6 | 2 |
| 2 | 3/3 | 0/3 | 6/9 | 2 |
| 3 | 3/3 | 1/3 | 9/12 | 1 |
| All | 9/9 | 3/9 | 20/27 | 5 |

## Per reply

| Public key | Turn | Strict prompt | Checks passed | Generated tokens | Stop | First fragment (s) | Prefill (s) |
| --- | ---: | --- | ---: | ---: | --- | ---: | ---: |
| 1582:0:en | 1 | Pass | 3/3 | 173 | eos | 41.99 | 41.98 |
| 1582:0:en | 2 | Fail | 3/4 | 148 | eos | 9.38 | 9.38 |
| 1582:0:en | 3 | Fail | 4/5 | 142 | eos | 15.31 | 15.30 |
| 2268:7:en | 1 | Fail | 0/1 | 256 | length | 38.98 | 38.97 |
| 2268:7:en | 2 | Fail | 1/2 | 256 | length | 12.55 | 12.52 |
| 2268:7:en | 3 | Pass | 3/3 | 226 | eos | 11.66 | 11.66 |
| 3204:2:en | 1 | Pass | 2/2 | 256 | length | 39.19 | 39.18 |
| 3204:2:en | 2 | Fail | 2/3 | 256 | length | 11.44 | 11.44 |
| 3204:2:en | 3 | Fail | 2/4 | 256 | length | 10.60 | 10.60 |

A strict prompt pass requires every individual check on that turn to pass. Checks repeat across conversation turns when required by the published task. The official third prompt for `2268:7:en` lists the title check twice; both are retained. The driver labels a successful reply with exactly 256 generated tokens as a length stop and a shorter successful reply as EOS; an EOS at the exact budget boundary cannot be distinguished. Every completed reply is scored unedited, even if it ends mid-sentence. A device/runtime failure is marked incomplete and excluded from completed-turn accuracy. The fixed planned denominator remains nine. The aggregate decode value on the dashboard is the median of per-turn generated tokens divided by native decode seconds (1.83 tok/s).

## Device and scoring procedure

One foreground TensorFold session on the physical A16 ran the standard phone system message with thinking disabled, greedy decoding, a 2,048-token context and a 256 MiB expert cache. The target checkpoint was RadixArk Qwen4-35B-A3B-NVFP4 at `7d83fac3c8f038eebf69d6373e332853fb5001a7`. The app used resident Q8 projections and NVFP4 expert weights, with prefix priming and model prepacking disabled. Each conversation began with fresh state. Later turns retained the model's previous replies. Device-reported first fragment and prefill times exclude thermal gating and the 17.77 s model load.

The app checked thermal state before loading and between turns, waiting in five-second increments while iOS reported serious or critical. The raw data retain temperature-state samples, each turn's start/end state and elapsed gaps before inference. Those gaps include reset and bookkeeping time. The raw record also pins the signed app binary, engine archive, checkpoint receipt, chat template and selected prompts by SHA-256.

## Sustained session

The phone generated 1,969 tokens across the nine replies, with 191.0 s of native prefill and 1,070.1 s of native decode. From the first recorded app event through the terminal ledger event, 26.23 minutes elapsed, including model load, inference, inter-turn thermal waits and resets. The session completed 9/9 planned prompts (100.0%); 9 completed prompts over that wall time gives **0.343 completed prompts/min**. The numerator for useful throughput is 3 strict prompt passes, giving **0.114 fully compliant prompts/min**.

## Charging and thermal observations

The operator reported removing the case and resting the iPhone on an aluminum block around turn 5. The exact time was unrecorded. Turns 2 and 4 ended at serious thermal state. From the fifth submission through the end, the app sampled 23 nominal and 28 fair readings, with zero serious or critical readings. The run establishes nine-turn completion under changing cooling conditions. It cannot isolate the effect of the block, case removal or software on sustained speed.

The Mac collected 25 valid battery readings during the device run, starting 136.5 seconds after the first device timestamp. The reported battery level changed from 34% to 9%. The first reading was unplugged and not charging. The sampled plug and charge states remained constant. Charging state before the first valid reading is unknown. These samples cannot establish power draw or a charging effect on speed.

The maximum recorded iOS thermal class was **serious**. The elapsed gap from a serious/critical turn completion until the next permitted submit summed to 295.0 seconds across completed turn boundaries. This is an approximation to cooling wait and includes bookkeeping and conversation resets. Turn-level process footprint peaked at 2.99 GiB, with 2.99 GiB on the first observed turn and 2.99 GiB on the last. Absolute watts and device temperature were unmeasured.

The adapter verified the SHA-256 of Meta's CSV and both official scorer files and seeded language detection with zero. It graded the unmodified replies using `gen_acc_strict`. [Registered protocol and reproduction steps](iphone-quality.md) · [Official scorer revision](https://github.com/facebookresearch/Multi-IF/tree/1cdb53ed18499ad729e0766e5d3099dd5344406f)

The independent M1 Pro run on the same selected conversations recorded 6/9 strict prompts and 23/27 individual checks. Its Unsloth GGUF and llama.cpp runtime differ from the phone. The comparison describes these two configurations. [M1 Pro reference](mac-multi-if.md)

[Full transcript, checks and native measurements](iphone14-multi-if.json) · [Replayable scorer input](iphone14-multi-if-replies.jsonl)
