# Qwen 4 iPhone conversation quality

Use Meta’s **Multi-IF** as the standard multi-turn instruction-following benchmark. Its 4,501 three-turn conversations span eight languages. Score each real reply with the upstream strict checker. Also retain the answer text for a blinded relevance and factuality review: a response can obey every formatting constraint and still be unhelpful. [Paper](https://arxiv.org/abs/2410.15553) · [Official scorer](https://github.com/facebookresearch/Multi-IF/tree/1cdb53ed18499ad729e0766e5d3099dd5344406f)

## Fixed on-device pilot

Select three distinct keys from the 909 English-tagged rows, ordered by SHA-256 of `a16-qwen4-v1/` followed by the published key. The keys, fixed before scoring any iPhone replies, are `1582:0:en`, `2268:7:en`, and `3204:2:en`. Some English instructions ask for output in another language. Preserve those requirements. This nine-turn pilot tests our device configurations; it covers a small slice of the benchmark.

Start each conversation with fresh history and keep all three turns and the model's actual previous replies in order. Keep Qwen 4, app build, template, context (2,048), output cap (256 per turn), and greedy decoding fixed between Q8 and a candidate. Reset conversation state at a conversation boundary in the same app process. Record overflows, cap hits, background interruptions or thermal stops, and any time spent waiting. Keep the original prompts unchanged. Score visible final text exactly as the app delivered it, including Markdown.

Publish turns completed / nine, all-instructions-passed turns / completed, and all-instructions-passed turns / nine. Also record strict instruction checks by turn, time to first visible text, actual prefill seconds and tokens, and thermal state. Retain failures. Use more unseen conversations before selecting a production configuration on quality. Keep the three-turn phone stability smoke separate from this benchmark. For an additional single-turn constraint check use [Google IFEval](https://github.com/google-research/google-research/tree/master/instruction_following_eval); for directly scored math use the [existing GSM8K sample](mac-gsm8k.md).

## Three-stage thermal gate for the next iPhone iterations

Run at most three consecutive chat turns per configuration in one foreground app process. A stage is one user submission and its reply, including any preparation for that reply and the thermal recovery required before another turn could start. Check recovery after stage three as well. Keep the case, surface, charging state, output budget and starting thermal class matched across configurations. Log any intervention.

Use the iOS serious and critical thermal classes as the observable warning signal. Record the observations, their timing and any sampling gaps. Record reply latency separately from time in those classes. If a stage exceeds 30 seconds in serious or critical state, retain the partial run, end the trial and return to optimization. A shorter excursion keeps the configuration at the three-stage limit. Resume longer quality pilots only after three back-to-back replies complete with history intact, no observed serious or critical state and no thermal hold. An interrupted run or missing thermal coverage cannot pass.

The published nine-turn resident-Q8 run is the historical quality reference. Stage two ended at serious. Its cooling and bookkeeping gap before stage three was 103.8 seconds, with multiple consecutive serious readings spanning over 90 seconds. It would already have crossed the new threshold in the first three-turn conversation. The operator changed the physical cooling setup around turn five. [Baseline report](iphone14-multi-if.md) · [Thermal trace](iphone14-multi-if.json)

## Four-turn follow-on

The on-demand Q8 control completed the three-stage gate. Extend a configuration by one stage only after every stage at its previous length cleared the gate. Run the four-turn control and eligible prefix-priming candidate through the foreground phone API with one continuous, initially empty test conversation per arm. Keep the first three prompts, their order and all generation settings fixed. [Measured three-turn control](iphone14-gated-baseline.md)

1. `Repeat exactly: The purple boat crossed the quiet lake.`
2. `What color was the boat? Reply with exactly two words: the color followed by boat.`
3. `Reply with only the digit 7.`
4. `Tell a 40 to 60 word story about the boat from our conversation. Include its color and the lake. Return only the story.`

Retain the full fourth reply, count words by splitting on whitespace and check the inclusive range of 40–60. Record three further checks for the whole words `purple`, `boat` and `lake`, ignoring case. Report each of these four checks alongside the transcript so readers can also judge whether the response consists solely of a story.

Continue thermal observation for 30 seconds after the fourth reply. Apply the same per-stage cutoff, sampling coverage and recovery rules through that interval. Retain partial results if a stage stops. Report this as a distinct four-turn workload alongside the shorter smoke and the independently scored nine-turn Multi-IF pilot. Any further extension adds one stage and requires clearance at the current length.

## Reproduce the pilot

Download the [pinned CSV](https://huggingface.co/datasets/facebook/Multi-IF/resolve/0ab97ce0b45c7f57772e8ba2ac1616f4b00bd3aa/multiIF_20241018.csv) as `multiIF.csv`, together with `metrics.py` and `ifeval.py` from the scorer revision above into the same directory. Use a Python environment with nltk, numpy, pandas, scipy, emoji, pythainlp and langdetect. The adapter verifies SHA-256 for all three files. Run:

```sh
python multi_if_phone.py ./sources > conversations.jsonl
PYTHAINLP_DATA="$PWD/sources/thai-data" python multi_if_phone.py ./sources --replies iphone-replies.jsonl
```

Supply one JSON object per recorded turn with `key`, integer `turn`, the unedited `reply` string, and boolean `completed`. Missing turns count toward the planned denominator. A generation that reached a cap can still return a final reply; publish the cap flag alongside that generation. The adapter uses upstream strict checks with a fixed language-detection seed. Synthetic replies exercised all nine scoring paths as a harness check. The first physical run completed all nine prompts. [iPhone 14 Pro results and transcript](iphone14-multi-if.md)

## Sustained use and charging

Run the fixed Q8 baseline with its existing between-turn cooling rule. Record the four iOS thermal states throughout generation. When pairing allows it, also sample battery percentage, external power connection, and active charging once a minute. Report any gap or late start in power sampling. A connected charger can temporarily supply power while charging is paused. Apple describes temperature-dependent charging limits for both wired and wireless chargers. [Apple’s charging guidance](https://support.apple.com/en-us/118431)

For a future thermal adaptation trial, use the same prompts, model, precision and answer budget. Treat plugged-in and unplugged sessions as separate conditions and match starting thermal state. Count completed and strictly correct replies per wall-clock minute, including cooling pauses, alongside per-turn latency and time at serious or critical state. Record charging method if known. Battery percentage and the system thermal categories cannot establish input wattage, internal temperature or energy per token.

The first candidate to evaluate is pacing: reduce optional background preparation when warm, let queued turns wait at serious thermal state, and expose a cooling status that preserves chat history. Test whether this improves sustained correct replies and thermal behavior at Q8 before considering a lower-precision model. The candidate needs a real plugged-in trial. Keep the pilot’s Q8 settings fixed throughout a conversation.

## Four-turn GPU filler comparison

On the iPhone 14 Pro, the production performance profile sets `TF_QWEN4_GPU_WARM=1`. This mode submits small compute workloads during gaps between normal GPU operations. The `coolpack4` candidate sets it to zero for one isolated four-turn job. It uses the same Mac-prepacked resident Q8 matrices, NVFP4 experts, prompts, generation settings, nominal-start check and post-answer recovery observation as `prepack4`. Confirm the native load event reports both prepacking and mode zero. Record ready-to-first-text latency, native decode speed, answer hashes and per-stage thermal class. Compare the four-turn outcome with both the prepacked run and the original on-demand Q8 control. One observation per configuration is preliminary.


## Independent snapshot follow-up

The paired prefix test stopped on control stage three after the reply was saved. A separate candidate-only run will wait for a nominal start and use the same four prompts, ten-token cap, native settings, thermal cutoff and final recovery observation. It runs in a new process and retains its own receipt. Compare only the stages that the iPhone completed in both runs. Verify the restore counts and sampled token IDs for the overlapping stages. The fourth stage has no matched iPhone control timing from this comparison. This short prefix test is separate from the 256-token Multi-IF quality pilot and the longer story workload.


## Prefix reuse with speculative expert routing disabled during multirow prefill

The proposed eight-row prefill test was superseded before any iPhone launch. It remains unrun.

Compare one new physical iPhone 14 Pro run with the previous four-stage prefix-only run. Both use a 16-row prefill chunk. Disable speculative next-layer expert routing only during multirow prefill in the new run. Keep routing for single-row decoding at the reference setting. Keep the 48-position Q8 system-prefix snapshot, original NVFP4 experts, on-demand weights with prepacking off, 2,048-token context, 256 MiB expert cache, greedy decoding and ten-token output cap fixed. Wait for iOS to report nominal before opening the model. Record preflight time, starting thermal state, battery level and charging state.

Use the same four prompts in order: repeat the sentence, continue the conversation to recall the color, then start a fresh chat for the digit and another for the Vietnamese greeting. Compare all sampled token IDs for each returned reply to the corresponding prior physical reply, including the fourth-stage IDs `[55, 258, 176277, 0, 59720, 233, 248046]`. Record prefill seconds, forwarded and generated token counts, and prefix restore counts. Compare each stage separately, with a denominator of four planned stages.

Observe each stage through recovery and retain 30 seconds of observation after the fourth reply. A stage exceeding 30 seconds in serious or critical thermal state ends the run. Report a reply that finished before a recovery cutoff separately from whether its thermal stage passed. Retain unmeasured stages and incomplete thermal coverage. One observation per arm and stage permits a descriptive comparison only. [Prior physical prefix-only receipt](iphone14-system-prefix-followup.json)

## Thermal pacing with Q8 prefix reuse

Run one four-stage trial on the iPhone 14 Pro using the historical prefix-only configuration. Keep the 48-position prefix snapshot, default speculative expert routing, 16-row prefill chunks, resident Q8, prepacking off, original system prompt, greedy sampling and ten-token output cap. Repeat the original four prompts in the same order, with fresh conversations on stages 3 and 4. Require five continuous seconds of observed nominal state before the initial model load and before each subsequent submission. Keep the preceding stage’s thermal gate active while waiting after turns 1–3. Allow up to 600 seconds for the initial nominal preflight. Stop when cumulative observed serious or critical time in a stage exceeds 30 seconds or a between-turn pacing wait reaches 180 seconds. Restart the five-second nominal window after a non-nominal reading or a sampling gap over two seconds. The last stage has a minimum 30-second recovery observation.

Measure native prefill and elapsed time from the stage becoming ready through first visible text and saved reply, including any deliberate pacing waits. Record deliberate wait and final recovery separately. For total session time, use explicit start and end markers and state whether initial nominal preflight is included. Compare all returned token IDs and prefix restore counts with the corresponding prior prefix-only stage. Report thermal verdicts, valid sample coverage and any stopped or unmeasured stages out of four. Stage four includes 30 seconds of post-reply observation. The existing 30-second serious-or-critical cutoff applies throughout the trial. Four clean thermal stages, exact equality of all four sampled-token vectors and cumulative restore counts of 0/0/1/2 are prerequisites for considering a separate nine-turn trial. [Historical prefix-only stages](iphone14-system-prefix-followup.json)
