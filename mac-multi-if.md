# Multi-IF on the M1 Pro

The Mac completed all nine turns in the fixed English-labelled pilot. It passed every instruction on **6/9 turns** and passed **23/27 individual checks**. Three replies in the last conversation reached the 256-token cap. The upstream scorer checked the partial replies as returned.

Median time to first visible text was **0.430 s**, with 0.636 s for the first turns and 0.412 s for continuations. Median native decode was **25.76 tok/s**. Model loading to server readiness took 29.58 s. Thermal state sampled before and after every turn was nominal.

| Case | Turn | Checks passed | Prompt total | Prefix reused | Prompt evaluated | Prefill, s | First text, s | Generated | Decode, tok/s | Stop |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1582:0:en | 1 | 3/3 | 116 | 0 | 116 | 0.729 | 0.731 | 57 | 25.44 | End of sequence |
| 1582:0:en | 2 | 4/4 | 198 | 172 | 26 | 0.354 | 0.355 | 43 | 26.44 | End of sequence |
| 1582:0:en | 3 | 4/5 | 279 | 240 | 39 | 0.432 | 0.433 | 57 | 25.81 | End of sequence |
| 2268:7:en | 1 | 1/1 | 107 | 0 | 107 | 0.635 | 0.636 | 146 | 25.76 | End of sequence |
| 2268:7:en | 2 | 2/2 | 283 | 252 | 31 | 0.424 | 0.425 | 154 | 25.80 | End of sequence |
| 2268:7:en | 3 | 3/3 | 467 | 436 | 31 | 0.428 | 0.430 | 154 | 26.21 | End of sequence |
| 3204:2:en | 1 | 2/2 | 110 | 0 | 110 | 0.609 | 0.609 | 256 | 25.75 | 256-token cap |
| 3204:2:en | 2 | 2/3 | 395 | 365 | 30 | 0.399 | 0.400 | 256 | 24.94 | 256-token cap |
| 3204:2:en | 3 | 2/4 | 677 | 650 | 27 | 0.352 | 0.353 | 256 | 25.72 | 256-token cap |

The single server slot started each conversation with zero cached tokens. Follow-up requests sent the re-rendered transcript containing the Mac's own preceding replies. llama.cpp reused 2,115 prefix tokens across the six follow-ups while evaluating 517 new prompt tokens across all nine requests. The native prefix and newly evaluated counts sum to the independently tokenized prompt length on every turn. Time to first text begins when the streamed localhost completion is submitted, after template rendering and token counting.

Hardware was an Apple M1 Pro with 32 GiB unified memory on macOS 27.2.1 (26B131). The engine was llama.cpp 1.1.1 build 12977 with Metal, using Unsloth UD-IQ4_XS with lazy mmap and CPU per-layer token embeddings. TensorFold on the iPhone uses RadixArk NVFP4 with Q8 resident weights and a different runtime. This comparison cannot isolate a hardware or precision effect. [Pinned Mac checkpoint](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/252c8a4e6592fd0e6e9a603f0230eb55eddcbe5c/UD-IQ4_XS)

The Mac used the iPhone system message and the no-thinking render procedure from the six-fixture reference, a 2,048-token context, greedy sampling, and the same three dataset conversations selected for the phone. The scorer adapter verified the pinned source hashes and seeded its language detector. These nine turns are a pilot sample. [Phone-template reference](mac-phone-fixtures.md) · [Scorer adapter](multi_if_phone.py) · [Official scorer](https://github.com/facebookresearch/Multi-IF/tree/1cdb53ed18499ad729e0766e5d3099dd5344406f)

[Raw prompts, replies, timing and check results](mac-multi-if-results.json)
