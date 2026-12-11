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

## Follow-up the same day

- **Memory:** the preset's `batch` and `expert_tile_rows` are 4096. Setting both to 512 (with `bf16_linear_tile` removed) runs at **4,096 context**: 14.0 tok/s decode, 1.5 tok/s prefill, 20.6 s to first token for 31 prompt tokens. Knobs file: `mac-inkling-nanoattention-m1-knobs.json`.
- **Narrowing `bf16_linear_tile`:** it gates about eight matmul kernels. Keeping it on and removing any one of `bf16_verify_mma`, `bf16_decode_splitk`, `bf16_decode_wide`, `bf16_prefill_tile`, `bf16_prefill_matrix` or `bf16_matrix_small` still gives `NonFiniteLogits`. The fault is in a path those do not cover, most likely the generic `mk_bf16_linear_4xT` tile kernels in `src/mega/inkling_ops.metal`. Finding it needs a source build.
- **Leads upstream:** PR #11 (M1 Max optimizations) replaces `simdgroup_barrier(mem_threadgroup)` with `threadgroup_barrier` after finding nondeterministic logit corruption on Apple7 GPUs, but only in Qwen 4 kernels. Issue #4 reports the same roughly 2 tok/s Inkling prefill on an M1 Max.

## Reading it

- On this Mac, nanoattention runs Inkling at about half of mlx-serve's 30.3 tok/s, with a 1,024-token context ceiling and an 18 s wait before the first token. mlx-serve stays the daily server.
- The author's open M1 reports (issues #4 and #9) concern the official bf16 checkpoint on an M1 Max. Their MLX 4-bit support was tested on synthetic fixtures only. The `bf16_linear_tile` result, the memory ceiling and the drafter error are new information for them.
- Not tried: the official 20.2 GB `thinkingmachines/Inkling-2-Mini` checkpoint (the author's tested path), and raising macOS's GPU wired-memory limit.
