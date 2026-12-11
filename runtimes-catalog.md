# Runtimes, checkpoints and projects for Inkling 2 Mini and Qwen 4

Every engine, checkpoint and outside project we have tried or considered for the two target devices, with what each is good for when testing. Devices: 2021 MacBook Pro, M1 Pro, 32 GB (about 21 GiB usable by the GPU, about 200 GB/s memory bandwidth), and iPhone 14 Pro (A16, 6 GB).

Numbers are ours, from this repository, unless marked as the publisher's. Publisher numbers almost all come from M5, M3 Ultra or NVIDIA hardware with 2–4× this Mac's bandwidth, so they do not transfer.

Status key: **measured** = we ran it on our hardware · **ruled out** = checked and does not fit or does not apply · **open** = worth a test, not run yet.

## Mac runtimes for Inkling 2 Mini

Workload for the decode column: effort low, temperature 0, 4096-token cap, one request at a time. GSM8K is the fixed 30-question set; Multi-IF is the pinned 3-conversation, 9-turn English pilot.

| Runtime | Checkpoint | Status | Decode | GSM8K | Multi-IF strict | Strengths for testing | Weaknesses | Evidence |
|---|---|---|---|---|---|---|---|---|
| [mlx-serve](https://github.com/ddalcu/mlx-serve) 26.12.2 | `mlx-community/Inkling-2-Mini-oQ4e-mtp`, 16.9 GB | **measured, current daily server** | 30.6 tok/s | 29/30 | 7/9 | Brew install, OpenAI API, no failures, honours `reasoning_effort` and `chat_template_kwargs`, sizes context from free memory, PLD n-gram drafting | Runs Inkling serial-only: no MTP/DSpark for `inkling2_loop`, skips `mtp.safetensors` | [mac-inkling-mlx-servers.md](mac-inkling-mlx-servers.md) |
| [omlx](https://github.com/jundot/omlx) 0.8.6rc1 | same oQ4e-mtp | measured | 31.4 tok/s | 30/30 | 5/9 (one empty reply) | Runs the bundled MTP head (about 60–77% accepted, ~2.2 tokens per round); makes the oQ mixed-precision quants | Memory guard rejects prompts on a 32 GB Mac until given a custom ceiling; server exited with status 3; an MTP round costs about two normal steps on this MoE, so drafting nets ~0 | [mac-inkling-mlx-servers.md](mac-inkling-mlx-servers.md) |
| [Ollama](https://ollama.com) 0.40.21 | `inkling-2-mini:26b-a5b-nvfp4`, 20 GB | measured | 23.5 tok/s | 28/30 | 7/9 | Official option on the model card; simplest install | Bigger checkpoint, ~25% slower than the MLX servers; drafter tag needs a newer Ollama | [mac-inkling-vs-qwen4.md](mac-inkling-vs-qwen4.md) |
| [TensorFold](https://github.com/ThinkOffApp/tensorfold-iphone) 1.4.0 | `grant-ai/Inkling-2-Mini-EXL3` 2.67 bpw + DFlash2 drafter, 10.1 GB | measured (8 questions) | 15.5 tok/s | 8/8 of 8 | — | Small checkpoint; the engine behind our iPhone Qwen 4 app | Drafter does not help on M1; slow model load | [mac-inkling-runtimes.md](mac-inkling-runtimes.md) |
| [llama.cpp](https://github.com/ggml-org/llama.cpp) 1.1.1 | GSQ-RCO Q2_K_XL GGUF, 9.8 GB | measured (8 questions) | 15.8 tok/s | 7/8 of 8 | — | Same engine family as the iPhone Inkling pilot; GGUF quants go down to 1-bit | Does not parse Inkling thinking (needs `--reasoning-format none`); slowest here | [mac-inkling-runtimes.md](mac-inkling-runtimes.md) |
| mlx-serve | `mlx-community/Inkling-2-Mini-oQ2.5e-mtp`, 11.6 GB (2–3-bit experts, 8-bit attention) | measured | 30.3 tok/s (speed test) | 28/30 | 7/9 | 10.9 GB resident, 107K-token context, nearly the same quality | No faster than oQ4e: mlx-serve's Inkling path is engine-bound, not bandwidth-bound; thinks longer (377 s vs 295 s for GSM8K 30) | [mac-inkling-hillclimb.md](mac-inkling-hillclimb.md) |
| [nanoattention](https://github.com/justrach/nanoattention) v0.3.76 | `mlx-community/Inkling-2-Mini-4bit` 17.3 GB + `incoai/Inkling-2-Mini-DFlash2` drafter 1 GB | **measured: runs with one kernel off** | 14.4 tok/s at ≤1,024 context; drafter fails | — | — | Native Zig/Metal engine with Inkling support; its DFlash2 drafter averages about 4.6 accepted tokens per verify (vs omlx MTP's 2.2); publisher reports 57 → 148 tok/s on an M3 Ultra and an M1 Max kernel branch that doubles raw Qwen 4 decode (35 → 75 tok/s); MIT, prebuilt 1.6 MB CLI | Every number is from M3 Ultra, M1 Max or M4 Pro (2× our bandwidth or more); Qwen 4 path needs 31 GB, too big for us; its OpenAI server is a Python adapter | [publisher eval](https://github.com/justrach/nanoattention/blob/main/benchmarks/inkling-eval-v034.md) · [M1 Max notes](https://github.com/justrach/nanoattention/blob/main/docs/M1_MAX_APPLE7.md) |
| [warpgrid](https://github.com/cglab-public/warpgrid) v0.7.6 | official NVFP4, or `cglab-org/Inkling-2-Mini-Q3-warpgrid` 13.8 GB | open | | | | From-scratch C++/Metal engine written for Inkling's loops, AttnRes, sconv and DSpark; DFlash2 drafting; the closest thing to the "custom engine" idea | Publisher's own 16 GB M4 mini figures (15–19 tok/s at 3-bit) are below our mlx-serve; Metal 4 required; 43 stars, changes daily; own checkpoint format | publisher README |
| [Exo](https://github.com/exo-explore/exo), Llama App, SGLang, vLLM | — | not tried | | | | Listed on the official model card | SGLang/vLLM target CUDA; Exo is for multi-device clusters | [model card](https://huggingface.co/thinkingmachines/Inkling-2-Mini) |
| [Yukon MLX track](https://www.yukon.org/mlxfast) Swift/Metal engine | staged checkpoint | open | | | | Speed challenge entries focused on batch-1 decode | Needs its own staged checkpoint; scoring tuned to M5 Max | [research.md](research.md) |

## Mac runtimes for Qwen 4 (35B-A3B)

| Runtime | Checkpoint | Status | Decode | Strengths | Weaknesses | Evidence |
|---|---|---|---|---|---|---|
| llama.cpp 1.1.1 | Unsloth UD-IQ4_XS, 31 GB | **measured, former daily server** | 26–30 tok/s; 0.4 s to first text | Keeps the 11.5 GB per-layer table on the CPU side (`-ot per_layer_token_embd=CPU`), so it fits; MTP depth 1 gives +4% on short prompts | 18–20 GB resident; heavy swap alongside other models | [README.md](README.md) · [sustained-mac.md](sustained-mac.md) |
| Ollama | every Qwen 4 tag | ruled out | | | All tags are 36 GB or more | — |
| [nanoattention](https://github.com/justrach/nanoattention) | MLX 4-bit text, 31.3 GB | ruled out | | DFlash2 drafter idea | MLX keeps the whole model on the GPU; 31 GB will not fit in 21 GiB; M1 never tested by the authors | — |
| TensorFold (Mac) | — | ruled out | | | Rejects the phone's NVFP4 Qwen 4 files (`UnsupportedQuantization`); Qwen 4 not in its Mac catalog | — |
| omlx | `oQ4e-mtp`, 33 GB | measured once, Dec 4 | 9.9 tok/s | | Too big for GPU memory; about half the weights reloaded each request | — |
| [Aurora Lily](https://github.com/aurora-silicon/aurora-lily) | UD-IQ1_M | open | | Expert store and cache under memory pressure; MTP | Linux/Vulkan through Asahi, which supports M1/M2 only | [serving-research.md](serving-research.md) |

## iPhone 14 Pro

| Path | Model | Status | Result | Strengths | Weaknesses | Evidence |
|---|---|---|---|---|---|---|
| TensorFold iPhone fork | Qwen 4, RadixArk NVFP4 experts, 46.9 GB streamed from storage | **measured** | About 5–6 tok/s; first text after ~21–26 s in the resident tests | Reads only the selected experts into a 256 MiB cache; the only Qwen 4 path that runs on 6 GB | Long first-text wait; thermal throttling on sustained use | [iphone14-resident.md](iphone14-resident.md) · [iphone14-expert-cache.md](iphone14-expert-cache.md) |
| llama.cpp b13083 iOS framework | Inkling, AtomicChat AD-IQ1_S GGUF, 6.88 GB | **measured (viability)** | Loads with Apple's Extended Virtual Addressing entitlement and answers the digit smoke test | Proves Inkling can run on the phone through mmap | 1-bit quality, CPU-only, two threads; a viability test, not usable chat | [iphone14-inkling-pilot.md](iphone14-inkling-pilot.md) |
| [Atomic Chat](https://github.com/AtomicBot-ai/Atomic-Chat) | Inkling and Qwen 4 GGUFs | open | Publisher: Inkling on an 8 GB iPhone 16 Pro under a 4 GB budget | Repeated-layer residency and expert prefetch designed for phones | Different phone; their policy is not in upstream llama.cpp | [research.md](research.md) |
| [smol-metal](research.md) | Qwen 4 | open | Publisher: 12.4 tok/s decode on an 8 GB M1 | Metal I/O, bounded expert cache, sparse embedding reads | No Inkling support | [research.md](research.md) |
| mlx-swift / mlx-serve on iOS | — | ruled out for Inkling today | | | MLX keeps all weights resident; even the 11.6 GB oQ2.5e is twice the phone's RAM | — |

## Small and mid-size baselines

| Model | Size | Status | Why it is in the comparison |
|---|---|---|---|
| [LFM3-1.7B](https://huggingface.co/LiquidAI/LFM3-1.7B) | 1.7B dense, ~1.9 GB at 8-bit | measured | Liquid's only LFM3 text model. The fast, small floor: what a phone-sized model scores on the same tests. iPhone: 33.8 tok/s, 7/8 Multi-IF strict, 0/6 known-answer ([iphone14-lfm3.md](iphone14-lfm3.md)). Mac (mlx-serve, 8-bit): 81.8 tok/s; GSM8K 22/30 thinking off, 28/30 thinking on; Multi-IF 6/9 ([mac-inkling-hillclimb.md](mac-inkling-hillclimb.md)) |
| [LFM2.5-24B-A2B](https://huggingface.co/LiquidAI/LFM2.5-24B-A2B) | 24B MoE, ~2B active | open | Liquid's largest text model; similar total size to Inkling but less work per token and no thinking |

## Other projects looked at

| Project | What it is | Verdict |
|---|---|---|
| [codegraff](https://github.com/justrach/codegraff) | Terminal coding agent | Not a runtime; no local speed numbers. Can use nanoattention as a local provider. |
| [nanoui](https://github.com/justrach/nanoui) | Zig GPU-drawn UI framework for macOS, iOS and others | Not inference; a possible shell for a native iOS chat app. |
| [lotar inkling-2-mini-rtx](https://github.com/lotar/inkling-2-mini-rtx) | NVIDIA recipe with best-of-n serving | CUDA only; its prefill and decode split is a useful reporting model. |
| [Seppia](https://github.com/sfumato-ai/seppia) | CUDA runtime that streams Qwen 4's per-layer table rows | Idea worth copying for the iPhone; CUDA only. |
| Theta (Weightspace Labs) | Training in weight space | No Qwen 4 or Inkling checkpoint to test. |
| tinygrad, Mojo | Kernel experiments | Only for single-kernel comparisons on M1. |

## Customizing our own checkpoint

The runtime is only half the speed. On the M1 Pro, Inkling decode is limited by bytes read per token: about 3 GB per token at 4 bits, so 30 tok/s is roughly 90 GB/s of the chip's ~200 GB/s. Making our own checkpoint changes that number directly. Candidates, cheapest first:

1. **Mixed precision tuned to us.** omlx's oQ quantizer is already installed. Recipes between oQ4e and oQ2.5e (for example 3-bit experts with 4-bit looped layers) trade size against quality in small steps. Score each against GSM8K and Multi-IF.
2. **Drop the vision tower** for text-only serving. That saves about 0.6 GB on disk and in memory, with no effect on text.
3. **Expert pruning.** Measure which of the 128 experts fire on our own chats (the iPhone expert-cache replay script already does this for Qwen 4), then drop or down-quantize rarely used ones. This is the only route that could shrink Inkling toward what a 6 GB phone can hold.
4. **Fewer loop passes.** The middle 12 layers run three times. Two passes would cut about a quarter of the work per token. Quality impact is unknown, and it may need fine-tuning to recover.
5. **Distillation or fine-tuning** a smaller student on Inkling's own outputs. This is the most work and the biggest possible change.

Every custom checkpoint goes through the same gates as any other: the six-prompt speed test, GSM8K 30, Multi-IF 9, and memory and swap readings.
