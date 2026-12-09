# Inkling 2 Mini answer-channel pilot on iPhone 14 Pro

The phone returned 2/2 planned replies. 2/2 planned replies exactly matched the expected digit. The model ran through llama.cpp b13083 with CPU mmap on the A16.

| Fresh prompt | Expected | Returned | Submit to first label (s) | Prefill (s) | Turn (s) |
|---|---|---|---:|---:|---:|
| Reply with only the digit 7. | 7 | '7' | 23.758 | 23.754 | 24.734 |
| What is 2 plus 2? Reply with only the digit. | 4 | '4' | 23.130 | 23.129 | 23.835 |

Each prompt used zero thinking effort and an explicitly prefixed assistant text channel. Both used an eight-token cap and greedy decoding. The second required an exact first reply, EOS, and clean thermal and sampling checks. The second used a fresh context in the same process with the same loaded model.

First label is the elapsed time between prompt submission and the main-thread label update. The receipt also records first native text and elapsed time since app launch, which includes SHA verification and thermal preflight. The transfer finished in a prior app process. A sequential checksum pass can warm the file cache before native open. The earlier attempt stopped during transfer. Before this retry, the operator verified the Mac Qwen backup and the phone reported 53,396,959,232 available bytes. The receiver kept a 2 GiB reserve during transfer. Each answered turn observes up to 30 seconds of recovery.

After the full model checksum succeeded, the initial five-minute nominal preflight timed out before the model opened. A separate nominal run failed immediately on native model open; a diagnostic build reproduced `mmap failed: Cannot allocate memory`. The successful app requested Apple’s Extended Virtual Addressing entitlement. That is a virtual address-space change. File, CPU settings, prompts and 30-second thermal cutoff were matched. The longer preflight allowed up to 20 minutes for cooling. [Apple entitlement documentation](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.kernel.extended-virtual-addressing)

Model and context opened in 9.20 s.

The largest sampled Mach task physical footprint was 0.208 GiB. File-backed mappings also consume address space and their resident pages are accounted separately by the OS.

The highest sampled state was fair. Observed serious/critical duration bounds were 0.00–0.00 seconds.

The M1 Pro prerequisite check used the same GGUF, shared-library release, CPU/mmap settings and answer-channel prompt. Its greedy responses were exactly `7` and `4`. The earlier unrestricted M1 quality pilot used a different quant and prompt method.

The GGUF is 6,881,463,904 bytes. llama.cpp maps its weights from local flash and uses lazy reads for architecture-marked tensors. Atomic Chat reports a custom policy that keeps repeated-layer experts resident and overlaps prefetch on its iPhone 16 Pro. This A16 measurement uses the upstream CPU runtime.

[Sanitized receipt](iphone14-inkling-digits.json) · [Prior stopped iPhone transfer](iphone14-inkling-pilot.md) · [Unrestricted Mac Inkling pilot](mac-inkling-multi-if.md) · [Pinned Atomic GGUF](https://huggingface.co/AtomicChat/Inkling-2-Mini-GGUF/tree/412917a4dbf42232b5366e00e5913926e63f2973) · [Atomic’s Metal Inkling source](https://github.com/AtomicBot-ai/atomic-engine/blob/ed8099e725c63548945d98739e8854e25e6457e4/engine/metal/src/poly/inkling.cpp) · [Atomic’s iPhone 16 Pro test](https://www.reddit.com/r/LocalLLaMA/comments/1y5idff/we_ran_inkling_2_mini_26b_on_an_iphone_16_pro/)
