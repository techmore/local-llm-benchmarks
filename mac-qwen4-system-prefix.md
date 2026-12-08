# Reusing the Qwen 4 system prefix on M1 Pro

One loaded Qwen 4 Metal engine returned the same complete greedy token sequence for all four requests with and without prefix reuse. Two fresh chats restored 48 prompt positions each from a 63.1 MiB device snapshot. Their prefill took 1.50 and 1.34 seconds. The corresponding uncached measurements were 4.74 and 4.13 seconds. Each table cell is one observation, with the control block executed first.

| Input | Control rows → snapshot rows | Control prefill | Snapshot prefill | Output tokens |
|---|---:|---:|---:|---:|
| Repeat the sentence, first conversation | 74 → 74 | 5.42 s | 4.52 s | 8 |
| Recall the boat’s color in the same conversation | 30 → 30 | 1.88 s | 1.91 s | 2 |
| Return one digit, fresh conversation | 71 → 23 | 4.74 s | 1.50 s | 1 |
| Greet someone in Vietnamese, fresh conversation | 68 → 20 | 4.13 s | 1.34 s | 6 |

The test used a 32 GiB M1 Pro on macOS 27.2.1. It ran the 46.92 GB iPhone checkpoint with resident Q8 projections, flash-streamed NVFP4 experts, a requested 256 MiB expert cache, a 2,048-token context, temperature zero and a ten-token output cap. Both blocks shared the loaded weights and expert cache. The binary compared every sampled token ID, including EOS where sampled. The whole process took 49.59 seconds, reached 3.07 GiB peak footprint and reported zero process swaps. Model-open time, stage-specific peak memory, first-visible text, swap occupancy and OS file-cache state were unmeasured here. [Pinned model files](https://huggingface.co/RadixArk/Qwen4-35B-A3B-NVFP4/tree/7d83fac3c8f038eebf69d6373e332853fb5001a7) · [Measurements, prompts and build hashes](mac-qwen4-system-prefix.json)

## What is reusable

The opt-in engine setting `TF_QWEN4_SYSTEM_PREFIX=1` renders a synthetic user opening to identify fixed system and template tokens. The original iPhone prompt had 56 such tokens out of 74. The implementation retains 48 so the normal 16-row prefill batches keep their original shapes. It captures attention keys, values and index state together with recurrent convolution, Gated DeltaNet and per-layer embedding state. The first full generation still evaluates the prefix and pays capture cost. A later fresh conversation with matching token IDs can restore it. An ordinary follow-up keeps its own conversation state. Closing the loaded model also closes the snapshot. The cache accepts one entry capped at 64 MiB and falls back to full prefill on a token mismatch or allocation refusal. [Experimental patch and native parity checker](tensorfold-system-prefix.patch) · [Upstream snapshot implementation](https://github.com/ThinkOffApp/TensorFold/blob/b2b997a2ff27bae446770b53c7332bdda68b954c/zig/src/families/qwen4/snapshot.zig)

## Test on the A16

Start each arm from nominal thermal state with the same verified weights, power conditions, system prompt and expert cache. Keep the model loaded through a first conversation, one follow-up, and at least two explicit new conversations. Measure launch and first-use capture separately from reset-to-first-visible-text on each later conversation. Record native prompt rows, snapshot bytes, process peak footprint, thermal intervals through final recovery and full greedy IDs. Repeat in alternating order, including natural cache misses. The current M1 run provides two cache-hit examples. It does not establish A16 speed, memory headroom or thermal suitability. The iPhone production setting remains unchanged.
