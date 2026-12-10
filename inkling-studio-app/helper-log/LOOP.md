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

## Inkling as the developer (worker loop)

`scripts/inkling_worker.py` hands Inkling one small task at a time: a brief, the lines it needs to see, and the files it may edit. Inkling answers with SEARCH/REPLACE blocks. The script applies them, builds the macOS target, and sends any compile errors back (up to 4 tries). If the build still fails, it reverts the change. Every task is logged to `worker.jsonl`. Settings: smol-metal server, effort low, temperature 0.

| Task | What | Result | Tries | Tokens | Time | Lines Inkling added |
|---|---|---|---|---|---|---|
| A1a | New `ModelProfile.swift` (ChatFormat, profiles, `byID`) | pass | 1 | 1,938 | 7.1 min | 25 |
| A6 | `model` on Receipt and in `comparisonKey` | pass | 1 | 1,216 | 12.7 min | 2 |
| A1b | `modelID` and `profile` on EngineSettings | pass | 1 | 1,024 | 8.2 min | 5 |
| A5 | Server request: `reasoning_effort` for Inkling, `chat_template_kwargs.enable_thinking` for the others | pass | 2 | 2,913 | 15.7 min | 6 |
| A1c | `gguf` format, Codable, load profiles from `models.json` | **partial**: built, but skipped the loader | 1 | 2,392 | 5.2 min | 2 |
| A1d | The loader alone (`fallback`, `all = load()`, `load()`) at effort low | fail: empty edits | 4 | 7,317 | 8.6 min | 0 |
| A1d | Same task at effort **none** | pass | 1 | 1,381 | 1.4 min | 9 |
| A3a | `chatFormat` on InkConfig | pass | 1 | 542 | 13 s | 1 |
| A3b–A3e (1st run) | ChatML tokens, channels, stop, renderer | fail: the server read Inkling's tags in the code as control tokens | 4 each | — | — | 0 |
| A3b | ChatML token ids in the bridge | pass (tags escaped) | 1 | 1,220 | 23 s | 10 |
| A3c | Starting channel from the prompt's `<think>` | pass, but skipped the second part (clean stop on `<|im_end|>`) | 1 | 1,475 | 21 s | 7 |
| A3c2 | The clean stop alone | pass | 1 | 746 | 12 s | 5 |
| A3d | `</think>` → answer; budget close and pending close per format | pass | 1 | 1,740 | 32 s | 3 |
| A3e | `ChatMLPrompt` renderer and choosing it per profile | pass after re-anchoring | 1 | 1,614 | 35 s | 21 |
| A4a | `macPath` and `defaultPath` on profiles | pass | 1 | 1,255 | 28 s | 11 |
| A4b | `EngineSettings.select(_:)` moves to an engine that can run the model | pass | 1 | 644 | 13 s | 6 |
| A4c | Model picker in Settings; engine list limited to the model's engines | pass | 1 | 724 | 13 s | 5 |
| A4d | Model id on new receipts | pass | 1 | 464 | 9 s | 1 |
| B7a | `STUDIO_MODEL` launch override | pass | 1 | 624 | 11 s | 4 |

| D1a | `deferTau` / `missDefer` on EngineSettings (phone default 0.05) | pass | 1 | 523 | 16 s | 3 |
| D1b | Defer in the smol config key | pass | 1 | 671 | 17 s | 1 |
| D2 | Set `INK_DEFER` before smol-metal loads | pass | 1 | 659 | 14 s | 2 |
| D3 | "Uncached experts" picker: exact, 5%, 12% | pass | 1 | 988 | 23 s | 7 |

| E1 | Message box names the selected model | pass | 1 | 406 | 12 s | 1 |
| E2 | Performance note: deferred modes count | pass | 1 | 642 | 16 s | 1 |
| C13 | Multi-IF receipts name the fixture (`multi.json`, 9 turns, sha dad86991) | pass | 1 | 394 | 9 s | 1 |
| C14 | "Comparable GSM8K preset" button (30 · low · 4096) | pass | 1 | 702 | 15 s | 3 |

| F1 | Switching model starts on that model's first engine (bug: Inkling stayed on llama.cpp after Nanbeige) | pass | 1 | 653 | 35 s | 2 |

The phone Speed check of defer 0.05 ran on llama.cpp instead of smol-metal: after the Nanbeige test, choosing Inkling kept llama.cpp. That was my bug in the A4b brief, which Inkling wrote as specified. F1 fixes it. The phone was never in trouble: the run finished, and there was no crash or jetsam report.

| G1 | Status bar and Settings name the model and the engine that loaded | pass | 1 | 431 | 19 s | 1 |
| G2 | Benchmark cards say "<model> on <engine>" | partial: changed only the Speed line | 1 | 551 | 24 s | 2 |
| G2b | The other three cards | pass | 1 | 872 | 33 s | 3 |
| G3 | Receipt rows start with "<model> on <engine>" | pass | 1 | 610 | 22 s | 1 |

Phone Speed check of the 1b0e475 build (in-app Speed, 48 tokens, Inkling 2 Mini):

| Engine | Setting | Write | Max heat |
|---|---|---|---|
| smol-metal | exact (12-09 19:58) | 2.79 tok/s | 2 (serious) |
| smol-metal | **defer 0.05** (12-10 03:29) | **2.87 tok/s** | **0 (nominal)** |
| llama.cpp | 4 threads (12-10 02:21, the accidental run) | 3.16 tok/s | 1 (fair) |

The receipt names smol-metal, so the engine fix works. A 48-token run is too short to show the sustained gain the parent session measured (2.99 vs 1.48 tok/s over 232 tokens), but the heat difference already shows.

| H1 | `STUDIO_ENGINE` launch override | pass | 1 | 668 | 28 s | 4 |
| H2–H3 | `STUDIO_SPEED_TOKENS` and seconds at serious heat in the Speed note | pass | 1 each | 1,791 | 66 s | 18 |

Fair engine comparison on the phone (same refrigerator prompt, temperature 0, cool start, 256-token cap; both answers begin with the same text):

| Engine | Tokens | Write | Read | Peak heat | Time at serious or worse |
|---|---|---|---|---|---|
| llama.cpp, CPU only, mmap, 4 threads, batch 32 | 231 | 2.08 tok/s | 1.9 tok/s | fair | 0 s |
| smol-metal, defer 0.05, 2 GiB cache unlocked, 4 readers, batch 64 | 233 | **2.38 tok/s** | **6.0 tok/s** | fair | 0 s |

The 3.16 tok/s llama.cpp result at 48 tokens didn't hold over a long answer. Its first tokens are fast, then it settles near the old ~2 tok/s. The app's llama.cpp on the phone runs CPU only (`n_gpu_layers = 0`, KV and op offload off), mmaps the file with no mlock or dense pinning, and uses 4 threads and batch 32.

| I1–I6 | Engine-vs-other time split, cache hit rate in the Speed note, `STUDIO_CTX` | pass | 1 each | 3,898 | 2.8 min | 18 |
| J1 | New "Response time" benchmark kind, labels, placeholder | pass | 1 | 1,767 | 64 s | 6 |
| J2 | Response-time runner: 3 chat answers + 1 hard task, median/worst, PASS/FAIL vs device targets | pass | 1 | 2,557 | 88 s | 40 |
| J3 | PASS/FAIL badge on the receipt row | fail ×4: see below | 4 | 5,232 | 89 s | 0 |

**J3:** I fixed this one by hand, and the fault was mine twice over:
- My brief used `.foregroundStyle(pass ? .green : .red)`, which Swift can't type-check.
- My brief said "right after the `Text(r.verdict.label)` line" without saying the modifier chain continues on the next lines. Inkling put the block in the middle of the chain.
- The worker read only xcodebuild's stdout, and this error is printed on stderr. So Inkling was sent an empty error four times. The worker now reads both.

**Why the app was slower than the probe (phone, smol-metal, defer 0.05, 256-token cap, same refrigerator prompt):**

| Context | Write | Engine time / writing time | Cache hits | Peak heat |
|---|---|---|---|---|
| 4096 | 2.87 tok/s | 81.0 / 81.3 s | 91% | nominal |
| 1024 | 2.46 tok/s | 94.3 / 94.6 s | 91% | nominal |

App overhead is 0.2–0.3 s per answer: sampling (argmax at temperature 0), parsing, callbacks and UI together. The engine is 99.7% of writing time, the hit rate matches the probe's 91%, and `INK_EMB_PRELOAD` already defaults to 16,384 inside the engine. A smaller context didn't help. Back-to-back runs with the same settings range from 2.38 to 2.87 tok/s, so the gap to the probe's 2.99 is run-to-run variance (storage and background state), not the app.

**Response time on the Mac (shared GPU, smol-metal):** PASS 4/4.
- First words: median 1.3 s, worst 1.9 s (target 3 s).
- Chat (193-token answer): median 22.5 s, worst 22.6 s (target 30 s).
- Hard task (GSM8K q1, thinking low, 298 tokens): 37 s (target 120 s).

| K1–K4 | `INK_CACHE_PRIOR` 0.05 phone default, config key, toggle | pass | 1 each | 2,699 | 67 s | 6 |
| L1–L2 | Mac smol cache default 6 GiB, plus a one-time move of saved Mac settings | pass | 1 each | 1,104 | 24 s | 6 |
| M1 | Response time hard task: 2048-token cap (the time target decides) | pass | 1 | 659 | 13 s | 2 |

**Response time, phone** (smol, defer 0.05 + prior 0.05, 2 GiB; 12-10 04:30): **FAIL 2/4**.

| Check | Result | Target | Verdict |
|---|---|---|---|
| First words | median 4.8 s, worst 6.9 s | 8 s | pass |
| Chat answer (116–176 tokens, 2.96–3.59 tok/s) | median 56.9 s, worst 64.3 s | 90 s | pass |
| Hard task | hit the 512-token cap after 198.8 s with no answer | 5 min | fail |
| Heat | reached serious during the 6-minute run | none in 5 min | fail |

The hard-task cap was the test's fault: it used the phone's short GSM8K cap. M1 raises it to 2048 tokens, so the 5-minute target decides. With the prior on, temperature-0 answers vary in length between runs (116–176 tokens), because routing now depends on what is in the cache.

**Response time, Mac** (smol, 6 GiB locked): **PASS 4/4**.
- First words: median 0.7 s, worst 2.3 s.
- Chat: median 10.4 s, worst 14.0 s, 16.5–20 tok/s.
- Hard task: 17 s.
- With 2 GiB earlier the chat median was 22.5 s, so 6 GiB is about twice as fast.

| N1–N3 | Response-time heat gate on the phone (wait for nominal, check every 30 s, up to 10 min), plus `startThermal` and `coolWaitS` on the receipt | pass | 1 each | 1,928 | 37 s | 19 |

| O1 | `STUDIO_IO` launch override | pass | 1 | 629 | 12 s | 2 |
| P1 | TurnStats decodes chats saved before its newer fields | pass | 1 | 1,231 | 27 s | 18 |
| P2 | A file that fails to decode is kept as `<name>.unreadable-<time>`, never overwritten | pass | 1 | 863 | 19 s | 6 |

**Data loss, my fault (brief I3):** I3 added three non-optional fields to `TurnStats`. Swift's generated decoder then rejected every chat saved before them. `Store.load` swallowed the error and returned nil, and the app saved an empty list over `conversations.json`. That happened on the Mac at the 12-09 23:37 launch and on the phone at the 12-10 07:59 launch. The saved chats are gone on both devices; they were mostly test chats from this work. P1 and P2 fix the cause and stop any future decode failure from overwriting data.

**Phone Response time with io=2 (12-10 07:59 local):** no result. The app launched, then wasn't running 45 minutes later, and the phone was locked. There's no InklingStudio crash or jetsam report after the launch (the last jetsam report is 07:57, before it). It needs a rerun with the phone unlocked.

C15 needed no code: nothing in `App/` or `Bridge/` sets or offers `INK_GPU_ROUTE`.

End-to-end check on the Mac (Nanbeige 4.3 3B Q4_K_M, llama.cpp, launched with `STUDIO_MODEL=nanbeige-4.3-3b STUDIO_CHAT=...`): "What is 17*23+4?"
- Thinking off: answered "405" (wrong) in 0.8 s; the turn stopped cleanly.
- Thinking low: 32 thinking tokens shown separately, answered "395" (right), clean stop.

Same check on the iPhone 14 Pro (llama.cpp, 4 threads, 1.0 GB in use, heat cool; screenshot `screenshots/iphone-nanbeige-chat.png`):
- Thinking off: "425" (wrong), clean stop; reading the 52-token prompt took 7.6 s.
- Thinking low: 39 thinking tokens, "395" (right), clean stop. Read at 7.4 tok/s, wrote at 7.1 tok/s.
- Still to fix: the message box still says "Message Inkling" when Nanbeige is selected.

What I had to fix after review:
- **A6:** Inkling's code comment named a model that doesn't exist ("inkling-3-large"). I rewrote the comment; the code itself was right.
- **A5:** on its first try, Inkling ignored the reply format. The script re-asked automatically, with no help from me.

The models list (`Resources/models.json`) is data I wrote, not code: file names and SHA-256 hashes for Inkling and Nanbeige 4.3 3B Q4_K_M. LFM3 1.7B was dropped after Nanbeige beat it on the Mac (GSM8K 27/30 vs 25/30). Nanbeige defaults to thinking off, so a benchmark run never stops at the 4,096-token thinking cap. Qwen 4 is left out until there is a GGUF for it.

- **A1c:** the worker marks a task passed when it builds. That isn't enough: Inkling did 2 of the 4 parts and it still counted as a pass. I now read every diff before keeping it.
- **A1d:** this one was not Inkling's fault. The shared smol-server's loop detector (`tools/smol_server.mm:1442`) ends the reply when the same 20-token run appears 3 times in the last 1,024 generated tokens, and it counts the thinking. Inkling quoted the code it had to replace twice while thinking, so copying it into the SEARCH block ended the reply partway through a line (finish `stop`, about 60 answer tokens). With thinking off (`"effort": "none"` on the task) it passed on the first try in 84 s. The server belongs to another session, so I left it alone; the fix there would be to count only answer tokens.

- **A3 first run:** the code being edited contains Inkling's own chat tags as text (`<|end_message|>`, `<|message_system|>`). The server tokenizes them as real control tokens, both in the prompt and in Inkling's reply: `"<|message_system|>"` came back as `" system"`, and a reply that wrote `<|end_message|>` ended right there. The worker now sends `<|` and `|>` as `⟨|` and `|⟩` and turns them back on the way in. After that change, every task passed on the first try.
- **A3e** hit the loop cut again even with thinking off: its SEARCH anchor (`continuation()`) appeared once in SEARCH, once kept in REPLACE, and again in the new enum it was writing. Anchoring on a different, single line fixed it.
- **Partial edits:** twice now (A1c, A3c), Inkling did the first part of a two-part brief and the build passed. One edit per task, or reading every diff, is needed.

What I've learned so far:
- Tasks that change 2–25 lines, with an exact brief, pass on the first try.
- Time is mostly prefill and thinking on a shared GPU: 7–16 minutes per task at effort low, 9–35 seconds at none.
- For edits where the brief already spells out the code, use effort none: it is faster, and it avoids the loop-detector cut.
- Raw replies are now saved in `helper-log/raw/`, and lines added are counted against the file as it was before the task.
