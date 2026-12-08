# Nine-turn Multi-IF with paced Q8 prefix reuse

The iPhone completed **1 of nine planned prompts**. The first reply matched the historical Qwen control text exactly and passed all three official instruction checks. The other eight prompts were unrun. The fixed pilot contains 27 planned checks.

The receipt covered 269.4 s including initial nominal preflight. Between-stage cooldowns totaled 121.4 s. The app observed five nominal seconds at the end of that wait. Its thermal sampler had a 2.437 s gap earlier in the stage, above the two-second uncertainty limit. All sampled readings were nominal or fair. With an uncertain stage, the fixture stopped before turn two. The cache had zero restores.

| Public key | Turn | Result | Checks | Native prefill (s) | Generated tokens | Prefix hits | Pacing wait (s) |
| --- | ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 1582:0:en | 1 | Pass | 3/3 | 42.24 | 173 | 0 | 121.4 |
| 1582:0:en | 2 | Unrun | — | — | — | — | — |
| 1582:0:en | 3 | Unrun | — | — | — | — | — |
| 2268:7:en | 1 | Unrun | — | — | — | — | — |
| 2268:7:en | 2 | Unrun | — | — | — | — | — |
| 2268:7:en | 3 | Unrun | — | — | — | — | — |
| 3204:2:en | 1 | Unrun | — | — | — | — | — |
| 3204:2:en | 2 | Unrun | — | — | — | — | — |
| 3204:2:en | 3 | Unrun | — | — | — | — | — |

Each conversation retained its own replies and reset before the next conversation. All trials used the same 256-token greedy cap, 2,048-token context, 256 MiB expert cache, Q8 resident projections, NVFP4 streamed experts and 16-row prefill. Before each new stage, the fixture required five continuously sampled nominal seconds. Recovery belonged to the preceding stage. The fixture also stops on a cumulative lower bound above 30 seconds at serious or critical, or a 180 s pacing timeout. The final stage retained at least 30 s of recovery unless the thermal cutoff intervened. The official grader scores only eligible complete replies. [Unpaced prefix pilot](iphone14-multi-if-prefix.md) · [Input and grading reference](iphone14-multi-if.md)

[Full measurements](iphone14-multi-if-prefix-paced.json) · [Replayable scorer input](iphone14-multi-if-prefix-paced-replies.jsonl)
