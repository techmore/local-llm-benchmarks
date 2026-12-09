# Inkling 2 Mini as a helper while building Inkling Studio (2026-12-09)

The helper is Inkling 2 Mini (Bonsai IQ2_XXS), served on the M1 Pro by `smol-server` (smol-metal, 2 GiB expert cache) and called through `scripts/inkling_helper.py` with effort low. Each request and reply is in this folder: `review.jsonl`, `prompts.jsonl`, `check.jsonl`. The screen descriptions it read are in `screens/`.

The server was shared with another session during this work, so the helper's speeds, and the in-app Mac speeds measured at the same time, are lower than the uncontended 18 tok/s.

## Screen reviews: what was changed

| Screen | Inkling's point | Result |
|---|---|---|
| Chat | The title was cut mid-word ("…one thing to") | **Applied**: titles are cut at a word boundary, with "…" |
| Chat | "Thinking 40 tok (40 thinking)" is redundant, and units are inconsistent | **Applied**: "Thinking · 40 tokens · 15.2 tok/s · at most 4 min left"; full "tokens" everywhere; one decimal for tok/s |
| Chat | Suggestion buttons were long sentences | **Applied**: a short bold title with the full prompt underneath |
| Chat | The note "up to 512 tok" was unclear | **Applied**: "thinks for up to 512 tokens" / "answers straight away" |
| Chat | Rename "Thinking" to "Reasoning effort" | Not applied: "Thinking" matches the model's own term and the rest of the app |
| Benchmarks | "cool" on the right is unlabeled | **Applied**: "Heat: cool" |
| Benchmarks | Settings strings were cryptic ("cache2048 locked io8 ub256") | **Applied**: "2 GiB cache locked · 8 readers · batch 256"; "up to 4096 tokens each" |
| Benchmarks | A regression row doesn't say what is compared | **Applied**: "write 6.34 tok/s vs best 9.07 (−30%)" |
| Benchmarks | Delete is hidden behind right-click | **Applied**: a hint under the legend |
| Benchmarks | Replace "answer channel open" with "thinking enabled" | **Rejected: wrong.** Opening the answer channel *skips* thinking. Now reads "thinking skipped" |
| Projects | The New project alert accepts an empty name | **Applied**: Create is disabled until there is a name, and the alert explains what comes next |
| Projects | "1 of 4 done" is ambiguous | **Applied**: "1 of 4 tasks done (25%)" |
| Projects | Empty status sections vanish | **Applied**: "Nothing in progress." and similar placeholders |
| Projects | The "+" on suggestions is unclear | **Applied**: "Add as task" |
| Projects | Archive is only a gesture | Partly: added an "Archive project" menu item and clearer footer text |
| Performance | The lossy 9 tok/s phone result was shown as the phone's best | **Applied** (found while testing, confirmed by the review): best cells use exact modes only; lossy is an orange note "left out of comparisons" |
| Performance | The chart needs a "higher is faster" cue; cells need "your run" vs "published" | **Applied** |
| Performance | The chart has no legend; the published switch has no state | Not applied: both are already on screen (the description it read was terse) |

Roughly 4 in 5 of its suggestions were usable as written. One was factually wrong about the app (the answer-channel wording), and two asked for things the screen already had.

## Test prompts and answer checking

1. `inkling_helper.py prompts 8` wrote 8 prompts with expected answers (`prompts-round1.jsonl`). The expected answers were correct, for example 17×23+4 = 395.
2. The app ran them on its own smol-metal engine (Benchmarks › Prompt set). Answers are in `answers-round1-mac.jsonl`.
3. `inkling_helper.py check` graded them: **5/8**. Its three FAILs were all correct calls:
   - `395395`: **a real bug in the app.** After the answer's `<|end_message|>`, the model opened a second answer message, and the parser kept both. Fixed in `Bridge/InkBridge.mm`: an end tag after answer text now closes the turn with `<|content_model_end_sampling|>`. smol-server's forced-text mode stops at the same point.
   - "Japanese yen" when asked for one word, and an 11-word slogan when asked for 8: limits of the model, not of the app.
4. Round 2 after the fix (`answers-round2-mac.jsonl`): `395`. 6/8; the two remaining misses are the model's.

## Project suggestions

On the "Inkling on iPhone" project, "Suggest next steps with Inkling" (in-app, thinking off) returned 4 tasks. Three restated tasks that were already open. One was new: "Profile event-chained GPU pipeline latency". The prompt asks for tasks "not already listed"; at thinking off this small model mostly ignores that. Suggestions are never added without a click.
