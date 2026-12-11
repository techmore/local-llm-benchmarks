# Inkling Studio

One SwiftUI app, built for the iPhone 14 Pro and for the Mac, around Inkling 2 Mini running on the device itself (Tsunderee's Bonsai QAT v2 Mobile IQ2_XXS GGUF, 7.66 GB). It grew out of the iPhone benchmark app in [`../iphone-inkling-bench-app`](../iphone-inkling-bench-app), whose sources are kept in `Legacy/` for reference.

| Screen | What it does |
|---|---|
| **Chat** | Streams replies from the local engine. A Thinking control (Off, Minimal, Low, Medium, High) sets Inkling's effort level, and each level has a thinking-token budget. When the budget runs out the app closes thinking and asks for the answer. Thinking streams live in a fold-out you can show or hide. Follow-up messages continue the engine's context, so only the new message is read. Each reply carries its reading and writing speed. |
| **Benchmarks** | Speed (the fixed refrigerator prompt, 48 greedy tokens, thinking skipped), GSM8K (the fixed 30-question sample, seed 20261208, scored on the `####` line), Multi-IF (the pinned 9-turn slice, scored by an in-app rule checker), and Prompt set (prompts written by Inkling on the Mac). Runs show a live card with progress, elapsed time and an ETA. A history board colours every run against the best earlier run with the same settings. |
| **Projects** | Projects and tasks (to do, in progress, done; priority; due date). "Suggest next steps with Inkling" asks the local model for new tasks. Nothing is added until you choose one. |
| **Performance** | Compares iPhone and Mac receipts: best result per test and device, writing speed over time, the speed gap, and every speed configuration. Published results from this repo are included so new runs have something to beat. On the Mac, "Sync with iPhone" exchanges receipts with the phone over CoreDevice. |
| **Settings** | Engine choice, cache size and locking, readers, batch, context, reply cap, temperature, and benchmark settings. Load and unload the engine here. |

## Engines

- **smol-metal** (default): `vendor/smol` is hyperionaidev/smol-metal at `60c3bbc`, patched to accept Bonsai's Q8_0 `token_embd` (MIT, `vendor/smol/LICENSE`). Dense weights stay on the GPU, and experts stream from storage into an owned cache. Phone defaults are a 2 GiB cache, unlocked (locking a 2 GB cache dropped the phone to 0.2 tok/s), 4 readers and batch 64. Mac defaults are a 2 GiB locked cache, 8 readers and batch 256.
- **llama.cpp**: the fallback, from the prebuilt b13083 xcframework. It runs on the CPU (memory-mapped) on the phone and on Metal on the Mac.
- **Mac server**: any OpenAI-style endpoint, for example `smol-server` on port 8098.

`Bridge/InkBridge.mm` puts both native engines behind one Objective-C class. It tokenizes with llama.cpp and parses Inkling's channels (`<|content_thinking|>`, `<|content_text|>`, `<|end_message|>`, `<|content_model_end_sampling|>`). It also applies the thinking budget, samples (greedy, or top-k 40 / top-p 0.95), stops on repetition loops, and keeps the context between turns. Prompts are written in Inkling's native template (`App/Engine.swift`, `InklingPrompt`). With thinking off, the app opens the answer channel itself so the model does not think.

## Inkling as a helper while building the app

`scripts/inkling_helper.py` asks Inkling 2 Mini, served on the Mac by `smol-server`, to:

- `review` a screen from a text description of what is on it (`helper-log/screens/`)
- `copy`: draft UI wording
- `prompts N`: write test prompts with expected answers
- `check`: grade the app's answers to those prompts

Every exchange is logged in `helper-log/*.jsonl`. What came of it is in [`helper-log/LOOP.md`](helper-log/LOOP.md).

## Build

```bash
./scripts/setup.sh          # copies llama.xcframework (b13083) into lib/; needs the path to an existing build
xcodegen generate
xcodebuild -project InklingStudio.xcodeproj -scheme InklingStudio-macOS -configuration Release build
xcodebuild -project InklingStudio.xcodeproj -scheme InklingStudio-iOS -configuration Release -sdk iphoneos -allowProvisioningUpdates build
```

The iOS target needs the Extended Virtual Addressing and Increased Memory Limit entitlements (`ExtendedAddress.entitlements`). Copy the GGUF into the app's documents. Finder file sharing works, or use:

```bash
xcrun devicectl device copy to --device <UDID> --domain-type appDataContainer --domain-identifier com.techmore.inklingstudio \
  --source ~/.inkling/mobile/Inkling-2-Mini-Bonsai-QAT-v2-Mobile-IQ2_XXS.gguf --destination Documents/Inkling-2-Mini-Bonsai-QAT-v2-Mobile-IQ2_XXS.gguf
```

On the Mac the app reads the model from `~/.inkling/mobile/`, and its data lives in `~/Library/Application Support/Inkling Studio/`.

Launch environment for unattended runs: `STUDIO_TAB=chat|bench|projects|performance|settings` opens a screen, and `STUDIO_AUTORUN=speed|gsm8k|multiIF|prompts` starts a suite.

## History board colours

Each run is compared with the best earlier run for the same test, device, engine settings and thinking level.

| Colour | Label | Rule |
|---|---|---|
| Yellow highlight | NEW BEST | More than 3% faster, or a higher score |
| Green | Baseline / matches best | First run, or within 3% (★ marks the run that currently holds the best) |
| Grey | Slightly below best | 3–10% slower |
| Red | Regression | More than 10% slower, or a lower score |
| Orange | Stopped | Cancelled or failed |
| Purple | Published | Imported from this repo's write-ups |

## Caveat on the Multi-IF score

The in-app checker applies the slice's instructions cumulatively. It uses Apple's NaturalLanguage framework to detect language, so it is close to, but not identical to, the IFEval scorer used in `mac-inkling-hillclimb-round2.md`. Treat its score as a regression signal, not a published number.
