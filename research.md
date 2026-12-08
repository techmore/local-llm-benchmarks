# Qwen 4 research and experiment register

The targets are Qwen4-35B-A3B on a 6 GB iPhone 14 Pro (A16) and a 32 GB M1 Pro. The Mac can supply checkpoint files, display a phone conversation and collect measurements. In that mode the iPhone generates each reply. The Mac also has its own separately benchmarked inference engine.

## Measurements to build on

| Device | Observed | How to use it |
| --- | --- | --- |
| A16 | One matched 71-token prompt reached first text in 25.61 s with resident Q8 and 21.32 s with the specialized Q4 Metal path. Q4 produced one output token. | Repeat with substantive answers. Record load, prompt processing, first visible text, decode, thermal state, memory and correctness individually. [Phone results](iphone14-resident.md) |
| M1 Pro | The UD-IQ4_XS Metal baseline reached roughly 29 generated tok/s on short requests and 27.2 tok/s over a sustained session. Retrieval passed with 7,790 prompt tokens. | Keep the serving flags, exact prompt and token counts fixed when evaluating smaller weight formats or a different KV cache. [Baseline](README.md) · [Sustained run](sustained-mac.md) · [Capability tests](mac-capabilities.md) |
| Both | Device-specific results and failures are published separately. | Use paired controls and candidates, save raw samples, run six or more valid repeats before adopting a speed change, and check quality on held-out inputs. [Pinned 0xSero method](AGENTS.md) |

## Checkpoints, runtimes and claims

| Source | What it contributes | Test on our hardware |
| --- | --- | --- |
| [Unsloth GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF) and [llama.cpp](https://github.com/ggml-org/llama.cpp) | Our reproducible M1 control, UD-IQ4_XS. The second shard contains the lookup table. The phone fork reads TensorFold's pinned checkpoint format. | Hold the tokenized prompt, output length, reasoning setting and context limit fixed. Compare text quality and peak memory alongside TTFT. Document any change of n-gram precision. |
| [ISTA-DASLab GSQ-RCO](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF) | A precision budget per tensor. IQ3_XXS has a 15.54 GB core and a separate 40.96 GB BF16 or 21.76 GB Q8 n-gram table. Updated MTP weights are optional for speculative generation. | On Mac compare IQ3_XXS with the existing Unsloth control. Match or explicitly vary the n-gram precision. On A16 start with one tensor family restored to Q8 if Q4 regresses on held-out tasks. Keep streamed NVFP4 experts fixed in that test. |
| [lxe Q4x](https://huggingface.co/lxe/Qwen4-35B-A3B-q4x) and [engine](https://github.com/lxe/q4x) | CUDA engine for two RTX 3090s publishes KL divergence and next-token agreement. | Generate reference logits for a fixed token corpus, then score each A16 packing recipe on the same prefixes. Include prose, code and multi-turn text. Check task answers as a separate outcome. |
| [Hexagon HMX GGUF](https://huggingface.co/th0rgal/Qwen4-35B-A3B-Hexagon-HMX-GGUF) | On Snapdragon, changing 72 routed tensors allowed more operations to run on the accelerator. The reported 512-token result measures prefill. | Instrument Metal dispatch and CPU fallback by projection shape on A16. Time the most frequent shapes first. Compare output to the reference kernel before testing the full prompt. |
| [RTX 3060 field report](https://aishow.dev/p/1m-context-on-one-rtx-3060) | Reports 33 decode and 130 prefill tok/s at a 1,048,576-token **configured window**. The 524K and 262K runs also change CPU expert placement and microbatch. | Begin on M1 with a known prompt token count and three retrieval depths. Change one of actual length, KV precision, or placement per comparison. Record generated tokens, swap, wall time, and answers. A16 needs flash streaming because its entire physical memory is smaller than the core file. |
| [Pratik Gx M5 Pro benchmark, pinned raw data](https://huggingface.co/datasets/pratikgx/qwen4-35b-a3b-m5-pro-mac-mini-bench/tree/48a1e1941864b1e9f4417964f0ffd0deb339943b) | 64 GB Mac mini, group-64 MLX text weights, 256 generated tokens per run. At actual lengths 512 and 32,768 the raw medians give 69.8 and 61.8 decode tok/s, with 0.32 and 17.26 s TTFT. The reported ~2 s model load followed a smoke test. | [Measured on M1 Pro at 512 and 4,096 input tokens, with 256 output tokens](mac-context-sweep.md). The raw samples include separate warmups. On A16 use a shorter ladder inside its 2,048-token budget. Score retrieval by depth and keep strict formatting separate from semantic correctness. |

### Reading the RTX 3060 and M5 numbers

The GSQ card currently gives IQ3_XXS **76.08 vs 75.91** for BF16 averaged across five tasks, or **100.2% recovery**, within evaluation noise. The circulated 99.6% claim lacks a matching evaluation in that revision. Neither percentage establishes accuracy on a million-token task. The quoted 3060 command shows capacity. The post supplies no timed prompt token count or retrieval trace. A full 1,048,576-token prefill at a sustained 130 tok/s would take about 2 h 14 min. That is arithmetic, not an observed run. [Model card and evaluation](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF#results)

The M5 data include three timed samples after warmup at each length, 8/8 synthetic retrieval checks across 32K and 64K, and 6/10 automatic code checks. The author identified cases where the grader extracted an example code block and missed an earlier function. Retain raw generations and report how they were graded. Peak MLX memory was 32.30 GB even at 512 tokens on that machine. Keep cold process launch, warm model load and first visible text as independent measurements on ours. [M5 dataset and scoring notes](https://huggingface.co/datasets/pratikgx/qwen4-35b-a3b-m5-pro-mac-mini-bench)

## Experiment order

1. **A16 first.** Finish the matched resident-Q8/Q4 task suite. Preserve short, incorrect, capped and thermally interrupted replies. Keep the stable default until both latency and answer quality justify changing it.
2. **Cold startup.** Compare Mac-prepacked resident Q4 with on-device conversion in the same signed build. Verify all 425 matrices and compare load time, first visible text and identical answers on the phone.
3. **Conversation.** Compare a fresh launch with a prepared engine, including browser submit to first painted text and final answer. Test recalling a prior turn after relaunch. Record any idle preparation time.
4. **Context and quantization.** Run the M1 length sweep, then compare KV precision or core quantization separately. For a longer context claim, include actual tokens processed, an uncached prompt and retrieval at multiple depths. For speculative decoding, measure draft acceptance and elapsed time separately for prose and code.

## Apple GPU tools

| Candidate | Decision and first experiment |
| --- | --- |
| **smol-metal** | Highest-priority new runtime reference for A16. It implements Qwen 4 with Metal I/O, a bounded expert cache and sparse embedding reads. The authors report 75.9 prefill and 12.4 decode tok/s on an 8 GB M1. Its fastest decode mode can drop cache misses, its default can retry only dominant misses, and prefill has an optional routed-weight cap. Start with an exact-routing control (all eight experts, cap disabled). Compare prefetch on/off at 256 MiB, with the same expert IDs, token output, cold flash bytes, read wait time, peak footprint and native TTFT recorded. Verify the storage API on the physical A16. [Pinned source](https://github.com/hyperionaidev/smol-metal/tree/7fb7f299219cfdbf5b1866482479526c7242caf6) · [Routing modes](https://github.com/hyperionaidev/smol-metal/blob/7fb7f299219cfdbf5b1866482479526c7242caf6/src/archs/qwen4exp/qwen4exp_backend.mm#L151-L171) |
| **tinygrad** | Use its Metal backend as an independent kernel experiment on M1. Benchmark group-64 affine Q4 projection with the phone's actual shapes, use the same packed inputs, and check the output against the current implementation. A full engine port would also require expert selection, bounded flash reads, recurrent state and iOS integration. [tinygrad](https://github.com/tinygrad/tinygrad) |
| **Mojo / Modular** | A candidate for authoring the same small projection benchmark. Modular documents Metal GPU support on M-series chips and limitations on M1. Establish numerical parity and measure synchronized per-shape runtime on M1 first. A16 use would additionally require a deployable iOS kernel verified on the phone. [Mojo](https://mojolang.org/) · [Hardware support](https://max.modular.com/gpu/hardware-compatibility/) |

[Phone checkpoint, DFlash2, transfer and shared chat experiments](iphone-research.md) · [Atomic Chat, Seppia, Lily, Theta, Warren and Franzon](serving-research.md)

[Measured A16 expert-cache reads and hits](iphone14-expert-cache.md)

[Independent M1 Pro reference on the six prespecified phone tasks](mac-phone-fixtures.md)

[Mac browser first text and final replies from the iPhone](iphone14-shared-chat.md)

[Standard multi-turn quality benchmark and pinned pilot](iphone-quality.md)

[Three consecutive replies in one foreground iPhone session](iphone14-continuous.md)

## Inkling 2 Mini comparison on the M1 Pro

Thinking Machines describes Inkling 2 Mini as a multimodal mixture-of-experts model that accepts images and text and generates text. The fixed English Multi-IF pilot measures text instruction following across turns. An image-understanding comparison needs a separate image set and each model's vision component. Use one greedy reply per turn, the model's own chat template and the same user inputs, history policy, context limit and output cap. Report the runtime and quantization for each model. [Original model card](https://huggingface.co/thinkingmachines/Inkling-2-Mini) · [Fixed Multi-IF pilot](iphone-quality.md)

The lotar Inkling recipe targets the RTX 5090 and RTX PRO 6000. It offers both raw inference and a serving layer that can sample and select among multiple answers. Compare the raw one-answer model first. A later consensus experiment should account for every candidate's tokens, latency and wall-clock cost. The recipe's separate prefill and decode measurements are relevant on Apple Silicon. Its NVIDIA kernel timings belong to the GPUs tested. [RTX recipe and benchmark harness](https://github.com/lotar/inkling-2-mini-rtx)

### Inkling on iPhone and Mac

AtomicChat publishes a 6.88 GB AD-IQ1_S GGUF. Its team reports running it on an 8 GB iPhone 16 Pro by fetching selected experts from storage under a 4 GB engine budget. That budget covers weights, KV and buffers. The app uses additional memory. For the 6 GB iPhone 14 Pro, measure actual footprint, time to first visible answer, and whether the app survives a second request before running the quality suite. [AtomicChat weights](https://huggingface.co/AtomicChat/Inkling-2-Mini-GGUF/tree/main) · [Team's device test](https://www.reddit.com/r/LocalLLaMA/comments/1y5idff/we_ran_inkling_2_mini_26b_on_an_iphone_16_pro/)

Grant AI's V2 EXL3 package totals 10.08 GB, with 8.14 GB in expert weights. The documented Metal runtime targets M-series Macs. An A16 experiment needs support for this expert format and bounded reads from flash. Record the selected runtime and precision on each quality result. [Grant AI model and runtime guide](https://huggingface.co/grant-ai/Inkling-2-Mini-EXL3)

The mlx-serve Inkling prerelease fixed a bug that ignored requested reasoning effort. Our M1 Pro llama.cpp pilot exhausted the 256-token cap without a visible answer in both settings. A Mac follow-up can compare the rendered reasoning setting and first visible answer under the same cap before testing a longer budget separately. The native mlx-serve app targets macOS. [Inkling release notes](https://github.com/ddalcu/mlx-serve/releases/tag/v26.11.4-pre-release.1) · [Server](https://github.com/ddalcu/mlx-serve) · [M1 Pro measurements](mac-inkling-multi-if.md)

Pratik's 64 GB M5 Pro test used mlx-serve 26.12.2, thinking off, eight concurrent coding agents and a 32,768-token per-reply budget. Inkling passed 67/67 behavioral tests and produced seven working apps out of eight. Qwen passed 57/67 and produced five. The transferable measure is whether generated code passes the same executable tests. Compare one phone request at a time and log output budget, visible-answer latency, quality, and thermal stops alongside throughput. [Open-ended coding comparison](https://github.com/pratikgx/local-ai-field-notes/blob/main/notes/2026-12-05-qwen4-vs-inkling-2-mini-open-ended-cage-match.md)

Yukon's Inkling MLX track uses a batch of one with 512 prompt tokens followed by 128 timed greedy tokens. Its M5 Max scoring weights decode gain at 75% and prefill gain at 25% in a geometric mean. Those weights express this track's priorities. The phone dashboard tracks time to the first visible answer and thermal recovery separately. The Swift/Metal engine package declares macOS 14 and the repo requires a compatible staged checkpoint. The M1 Pro can be tested locally; the A16 would require an iOS port and measured memory residency. [Challenge](https://www.yukon.org/mlxfast?benchmark=inkling2-mini&platform=mlx) · [Engine and fixture](https://github.com/Layr-Labs/mlxfast-inkling2-mini-engine) · [Package platforms](https://github.com/Layr-Labs/mlxfast-inkling2-mini-engine/blob/main/Package.swift)
