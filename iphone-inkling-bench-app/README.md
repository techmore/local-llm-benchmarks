# iPhone Inkling benchmark app ("Model Bench")

The test app used for every Inkling run on the iPhone 14 Pro in `mac-inkling-hillclimb-round2.md`. It runs llama.cpp b13083 (the prebuilt iOS xcframework, CPU only, model memory-mapped) on Tsunderee's Bonsai QAT v2 Mobile IQ2_XXS GGUF, and writes a JSON-lines receipt per run into the app's Documents folder.

Build: `xcodegen generate`, then `xcodebuild -project InklingProbe.xcodeproj -scheme InklingProbe -configuration Release -sdk iphoneos`, with `lib/build-apple/llama.xcframework` from llama.cpp b13083. It needs the Extended Virtual Addressing entitlement. Copy the GGUF over with `stage-chunks.py`, which sends 64 MiB blocks with SHA-256 checks and resumes where it stopped.

## Modes (launch environment)

| Variable | Effect |
|---|---|
| `INKLING_PROBE=1` | Required to run anything |
| `INKLING_EXTENDED=1` | Two-prompt smoke test ("7", "4") |
| `INKLING_MULTI=1` | The 9-turn Multi-IF subset in `Resources/multi.json` |
| `INKLING_SPEED=1` | One fixed prompt, answer prefilled, `INKLING_TOKENS` tokens |
| `INKLING_THREADS`, `INKLING_BATCH` | CPU threads (default 2) and prompt batch (default 8) |
| `INKLING_PIN` | Lock the 1.21 GB of dense weights in memory (default on; `0` turns it off) |
| `INKLING_CACHE_MB` | mlock-based expert LRU (measured slower; kept for reference) |
| `INKLING_THINK_BUDGET` | Thinking tokens allowed before the app closes thinking and opens the answer |
| `INKLING_MAX_TOKENS` | Multi-IF token cap (default 256) |
| `INKLING_ANSWER_PREFILL=1` | Skip thinking by opening the answer channel |
| `INKLING_TAG` | Suffix for the receipt file name, so runs don't overwrite each other |

`abrun.sh` runs a four-arm A/B comparison of weight locking from the Mac over CoreDevice.

## On screen

- **Status line** (grey, at the top, updated each second): the current stage, its elapsed time, thermal state, free memory and Multi-IF task number. It also shows reading progress with speed and time left, or writing progress with speed, thinking tokens and the time left to the token cap.
- **Results board** (bottom half): a tally for the session (done, stopped, new best, regression), then one row per finished task with tokens, seconds and tok/s for prompt reading and writing. Each row is coloured against the best saved result for the same task and settings (threads, batch, locking, cache, thinking budget):
  - yellow highlight, NEW BEST: more than 3% faster
  - green: within 3%, or the first result for those settings
  - grey: 3–10% slower
  - red: more than 10% slower
  - orange: stopped

  Best results persist in `Documents/bonsai-history.json`. `history-seed.json` holds the measured bests from 2026-12-09.
- **Answer text** in the middle.

## Files

- `Sources/Pin.h`: dense-weight locking and the experimental expert LRU (a second shared mapping, mlock, the `ffn_moe_topk` graph callback), plus storage-read counters.
- `Sources/Speed.inc`, `Sources/MultiIF.inc`, `Sources/main.mm`: the modes, the receipts and the screen.
- `Resources/bonsai-layout.json`: byte ranges of the dense tensors and per-layer expert slices in the GGUF, generated on the Mac (see `inkling-expert-cache-replay.py` and `gguf-tensor-sizes.py`).
