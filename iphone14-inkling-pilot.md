# Inkling 2 Mini on iPhone 14 Pro — storage preflight

**The phone ran zero prompts.** The signed fixture stopped during model transfer, before llama.cpp opened the GGUF. Time to first visible text, generation speed, accuracy, runtime memory and thermal behavior remain unmeasured on this iPhone.

The Mac downloaded and verified the 6,881,463,904-byte AtomicChat AD-IQ1_S GGUF. A single CoreDevice copy dropped its socket after 1,179,968,528 bytes. A resumable build verified 17 complete 64 MiB blocks from that prefix and continued. At the final checkpoint the phone had verified 50 of 103 blocks (3,355,443,200 bytes), with two more blocks in staging. The fixture reported a chunk append failure and the operator reported full storage. No further transfer was attempted.

After the receipts were copied back to the Mac, the temporary benchmark app was removed. Its eight verified benchmark files occupied 4,589,308,921 bytes, including a duplicate LFM3 model. The production TensorFold app was still installed afterward. The cleanup probe queried `TotalDataAvailable` and returned no reading. Later tests obtained free capacity using `AmountDataAvailable`; the exact capacity change across this earlier removal remains unmeasured.

## What the Mac verified

The M1 Pro loaded the same GGUF using the matching llama.cpp b13083 macOS framework. With zero GPU layers, CPU mmap, two threads and an eight-token cap, greedy generation returned exactly `7` for the digit prompt and `4` for the addition prompt. Each was followed by the end-message token. Both prompts explicitly prefilled the assistant's text-channel marker at zero thinking effort. This tests an answer-only channel and does not establish general instruction following. The earlier Mac Multi-IF run used a different quant and ordinary chat generation. [Mac Multi-IF pilot](mac-inkling-multi-if.md)

Atomic Chat reports 3.0 tokens/s and 3.1 seconds to first token for its first prompt on an iPhone 16 Pro. Its implementation keeps frequently reused experts resident and overlaps expert prefetch with compute. Our proposed A16 fixture uses upstream CPU mmap. The grant-ai EXL3 release describes an M-series Metal runtime. Neither external result supplies a measurement for this A16. [Atomic iPhone 16 Pro test](https://www.reddit.com/r/LocalLLaMA/comments/1y5idff/we_ran_inkling_2_mini_26b_on_an_iphone_16_pro/) · [Atomic Metal Inkling source](https://github.com/AtomicBot-ai/atomic-engine/blob/ed8099e725c63548945d98739e8854e25e6457e4/engine/metal/src/poly/inkling.cpp) · [EXL3 requirements](https://huggingface.co/grant-ai/Inkling-2-Mini-EXL3)

[Sanitized transfer and Mac prerequisites](iphone14-inkling-pilot.json) · [Pinned Atomic GGUF](https://huggingface.co/AtomicChat/Inkling-2-Mini-GGUF/tree/412917a4dbf42232b5366e00e5913926e63f2973)
