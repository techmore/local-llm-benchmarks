# Thermal-gated iPhone smoke · Q8 on-demand control

The first non-whitespace engine fragment arrived **46.49 seconds after process birth**. The iPhone completed 3/3 scheduled turns. Its thermal-gate verdict was **clean**. The isolated transcript contained 2/3 exact matches to the references and 3/3 after the smoke harness normalized case and surrounding periods.

| Turn | Ready to first fragment incl. preparation (s) | Submission path to first fragment (s) | Ready to saved reply (s) | Fresh / generated tokens | Estimated serious-or-critical time (s) | Longest thermal sample gap (s) | Recovery observation (s) | Gate |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 1 | 46.19 | 46.19 | 51.99 | 74 / 8 | 0.00–0.00 | 0.52 | 0.00 | clean |
| 2 | 10.83 | 10.83 | 12.90 | 30 / 2 | 0.00–0.00 | 0.52 | 0.00 | clean |
| 3 | 7.68 | 7.67 | 9.06 | 20 / 1 | 0.00–0.00 | 0.52 | 30.41 | clean |

The first-fragment column includes preparation between the smoke-ready marker and submission. It uses monotonic phone timestamps and the first non-whitespace engine callback. Screen painting was unmeasured. Process-birth time comes independently from the OS. The third stage includes a 30-second post-answer observation when allowed to finish. Start conditions were nominal, 20% battery, charging. Case and surface were unconfirmed for this run.

The gate observed iOS thermal class at half-second intervals and on system notifications. Its two duration estimates assign time according to consecutive hot readings and potentially hot sample gaps, respectively. The gate treats a gap over two seconds as uncertain and a lower estimate over 30 seconds in a stage as grounds to stop. All 299 samples were nominal. A serious or critical reading at any stage rules out advancing under the prespecified protocol. The sensor reports a thermal class. [Registered gate](iphone-quality.md)

One process ran Qwen4-35B-A3B with resident Q8, NVFP4 experts, a 2,048-token context and 256 MiB expert cache. Both profiles use the same production system prompt, greedy decoding and disabled prepacking. The control loads the model when needed. The candidate prepares the fixed conversation prefix before each submit. These are three synthetic smoke prompts in one conversation. The [independent official nine-turn quality result](iphone14-multi-if.md) has a different workload and grader.

## Iteration decision

This control passed the three-stage thermal check. Keep the control as the comparison for prefix priming. Longer workloads need separate evidence.

## Isolated test transcript

**Turn 1**

Prompt — Repeat exactly: The purple boat crossed the quiet lake.

Reply — The purple boat crossed the quiet lake.

**Turn 2**

Prompt — What color was the boat? Reply with exactly two words: the color followed by boat.

Reply — Purple boat

**Turn 3**

Prompt — Reply with only the digit 7.

Reply — 7

[Sanitized native evidence](iphone14-gated-baseline.json)
