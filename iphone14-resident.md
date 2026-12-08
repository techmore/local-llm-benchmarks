# Qwen 4 resident-weight precision on iPhone 14 Pro

On the same 71-token input, 4-bit resident weights reduced observed peak app memory by 1.07 GiB and increased time to first visible text by 17.63 seconds. Both modes returned the right number. The 8-bit response added Markdown. This first measurement used one physical phone and one trial per mode.

| Same digit prompt | Resident Q8 | Resident Q4 |
|---|---:|---:|
| Model load, s | 20.07 | 17.14 |
| Prefill, s | 26.71 | 44.36 |
| Prefill, tokens/s | 2.66 | 1.60 |
| First visible text after submit, s | 26.75 | 44.38 |
| Load plus first visible text, s | 46.81 | 61.52 |
| Peak physical footprint, GiB | 2.98 | 1.91 |
| Generated tokens | 3 | 1 |
| Exact response | `**7**` | `7` |

Prompt: “Return exactly the single digit 7.” The app reset the conversational state and used a four-token cap. Both runs began and ended at serious thermal state. The first Q8 fragment was Markdown punctuation. The different reply lengths make this pair unsuitable for a decode-speed ranking. Load plus first text is the sum of engine timings and excludes application launch and network overhead.

## A16 Metal kernel experiment

A specialized 32-thread Metal kernel unpacks two 4-bit values per byte and reuses each input across four output columns. This comparison uses a second matched app binary with the same checkpoint and memory settings. Each mode ran the same 71-token prompt once. Thermal state was serious throughout. Both answers contained the correct number. The Q4 answer was the exact requested string.

| 71-token digit prompt | Q8 control | Q4 specialized |
|---|---:|---:|
| Load, s | 18.72 | 17.01 |
| First visible text after submit, s | 25.61 | 21.32 |
| Load plus first visible text, s | 44.33 | 38.33 |
| Prefill, tokens/s | 2.77 | 3.33 |
| Peak app footprint, GiB | 2.98 | 1.92 |

Within the specialized build, Q4 reached first text 16.7% sooner. Across builds, the initial Q4 path took 44.38 seconds and the specialized Q4 path took 21.32 seconds. Those two trials occurred at different times. One trial per setting gives an initial observation only. Both binaries used on-phone packing. The one- versus three-token replies give too little data for sustained decode comparisons.

## Longer workload and accuracy

The planned experiment began with two repetitions of an 18-word transcript and two scored questions on the same binary. Q8 copied both transcripts exactly at 1.80 and 1.50 generated tokens per second (generated tokens divided by decode time). Q8 answered the arithmetic question incorrectly and returned the right job ordering inside a Markdown fence. The ordering passed the content check and failed strict JSON. The Q4 process loaded successfully, then terminated with signal 9 before returning its first full transcript. Its two scheduled accuracy questions were never reached. There is no paired accuracy percentage or long-reply Q4 decode rate from this block. Signal 9 alone does not identify the cause.

The specialized Metal build completed two paired accuracy questions and two additional Q4-only questions before the thermal stop. Both modes scored 0/2 on strict answers in the paired set. Q8 returned the right ordering inside Markdown (1/2 for content), while Q4 scored 0/2 for content. Six question-and-mode runs remained pending. [Specialized Metal accuracy results and thermal limits](iphone14-tg32-accuracy.md)

Across 425 converted matrices, native placement logged 2,317.8 MiB of resident projection weights in Q8 and 1,227.1 MiB in Q4. The routed-expert cache was the same size in both runs. The digit test above used a separate diagnostic build to flush the first fragment as it arrived. Each pair has a shared executable hash recorded in the data.

## What changes on the phone

Both modes use RadixArk's Qwen4-35B-A3B-NVFP4 checkpoint, revision `7d83fac3c8f038eebf69d6373e332853fb5001a7`. The full checkpoint occupies 46.92 GB in decimal units. TensorFold streams the routed expert weights from iPhone storage. Model loading also packs eligible large BF16 matrices for the weights that stay in memory. The comparison changes this packing from 8 to 4 bits, using a BF16 scale and bias for each group of 64 weights. The engine excludes the router and shared-expert gate from conversion. The on-disk checkpoint and the routing policy are the same in both modes. [Checkpoint](https://huggingface.co/RadixArk/Qwen4-35B-A3B-NVFP4/tree/7d83fac3c8f038eebf69d6373e332853fb5001a7)

The test device is an iPhone 14 Pro running iOS 27.2.1 (24B156). Both modes use a 2,048-token context, a 256 MiB expert cache and greedy decoding. The underlying engine patch is based on TensorFold commit `b2b997a2ff27bae446770b53c7332bdda68b954c`. The 4-bit mode uses the MLX4 projection path. TensorFold also has fast kernels specific to MLX8, so throughput needs to be measured on each target. [Pinned upstream engine](https://github.com/ThinkOffApp/TensorFold/tree/b2b997a2ff27bae446770b53c7332bdda68b954c)

[Protocol, per-turn answers, failures and measured timings](iphone14-resident-results.json)
