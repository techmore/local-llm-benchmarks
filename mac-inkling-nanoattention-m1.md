# nanoattention 0.3.76 with Inkling 2 Mini on the M1 Pro

Published 2026-12-09. Raw trials: `mac-inkling-nanoattention-m1.jsonl`. Bisect script: `mac-inkling-nano-bisect.py`. Follows [mac-inkling-hillclimb.md](mac-inkling-hillclimb.md).

Checkpoint `mlx-community/Inkling-2-Mini-4bit` (17.3 GB, the mlx-lm export the README names), prebuilt `nano` 0.3.76 (SHA-256 checked against the release), greedy, one process per run, nothing else on the GPU. Every run logs `Missing checkpoint tensor: model.visual.backbone.embeddings.patch_embedding.weight` and continues.

## Finding the broken kernel

The tuned `inkling` preset (56 knobs) returns `NonFiniteLogits`. With every knob removed it runs at about 1 tok/s. Bisecting the preset on a 12-token prompt at 1,024 context isolated a single knob: **`bf16_linear_tile`**. With only that knob removed, the run succeeds.

## Result with `bf16_linear_tile` removed

| Context | Outcome | Prefill | Decode |
|---|---|---|---|
| 4,096 | Metal out of memory | — | — |
| 2,048 | Metal out of memory | — | — |
| 1,024 | 200 tokens (essay prompt, 31 prompt tokens) | 1.7 tok/s, first token after 18.3 s | 14.4 tok/s |
| 1,024 with `--draft incoai/Inkling-2-Mini-DFlash2` | `InvalidRewindDistance`, also with `dflash_dcut` off and/or `dflash_quant` removed | — | — |

`--no-think` did not suppress Inkling's thinking.

## Reading it

- On this Mac, nanoattention runs Inkling at about half of mlx-serve's 30.3 tok/s, with a 1,024-token context ceiling and an 18 s wait before the first token. mlx-serve stays the daily server.
- The author's open M1 reports (issues #4 and #9) concern the official bf16 checkpoint on an M1 Max. Their MLX 4-bit support was tested on synthetic fixtures only. The `bf16_linear_tile` result, the memory ceiling and the drafter error are new information for them.
- Not tried: the official 20.2 GB `thinkingmachines/Inkling-2-Mini` checkpoint (the author's tested path), and raising macOS's GPU wired-memory limit.
