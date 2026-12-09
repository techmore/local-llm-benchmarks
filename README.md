# Local LLM benchmarks on Apple M1 Pro

[Open the interactive benchmark notebook](https://techmore.github.io/local-llm-benchmarks/) · [Experiment log](progress.jsonl)

The overview plots the share of nine Multi-IF replies meeting every instruction against median per-turn decode speed. Hover, focus, or tap a numbered checkpoint to inspect the configuration and evidence. The Iterations view includes prefill, first-token latency and other recorded metrics. The Change log records each experiment and its outcome.

[Inkling 2 Mini optimization card: everything tried, kept, rejected and still possible on the M1 Pro and iPhone 14 Pro](inkling-2-mini-optimization-card.md) · [Qwen 4 research register and prioritized device experiments](research.md) · [Catalog of every runtime, checkpoint and project tried, with strengths for testing](runtimes-catalog.md)

2021 MacBook Pro, Apple M1 Pro with 16 GPU cores and 32 GB of unified memory. macOS 27.2.1, connected to AC power.

Each configuration uses an 8,192-token context, one active request, greedy sampling, thinking disabled, and up to 128 output tokens. The figures are medians of three runs after a warm-up request. Prompt caching is disabled. First-token latency is measured at the local HTTP client. Prompt and generation rates come from each server's timing data.

Downloads were paused for the initial baseline and MTP comparison. The later control and microbatch runs overlapped Homebrew package installation, so small differences in those runs may reflect background load.

| Configuration | Prompt | Prompt tokens | Output tokens | First token (s) | Prompt (tok/s) | Generation (tok/s) |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Qwen 4 · llama.cpp · no MTP | short | 52 | 128 | 0.40 | 130.3 | 28.7 |
| Qwen 4 · llama.cpp · no MTP | long | 3804 | 128 | 11.64 | 326.9 | 29.7 |
| Qwen 4 · llama.cpp · MTP depth 1 | short | 52 | 128 | 0.40 | 132.4 | 29.9 |
| Qwen 4 · llama.cpp · MTP depth 1 | long | 3804 | 128 | 12.80 | 297.3 | 29.6 |
| Qwen 4 · llama.cpp · MTP depth 2 | short | 52 | 128 | 0.45 | 115.1 | 26.7 |
| Qwen 4 · llama.cpp · MTP depth 2 | long | 3804 | 128 | 13.41 | 283.8 | 27.5 |
| Qwen 4 · llama.cpp · repeated baseline | short | 52 | 128 | 0.44 | 118.2 | 26.5 |
| Qwen 4 · llama.cpp · repeated baseline | long | 3804 | 128 | 13.25 | 287.1 | 25.9 |
| Qwen 4 · llama.cpp · microbatch 256 | short | 52 | 128 | 0.37 | 141.9 | 31.0 |
| Qwen 4 · llama.cpp · microbatch 256 | long | 3804 | 128 | 14.52 | 262.1 | 25.4 |
| Qwen 4 · llama.cpp · final baseline | short | 52 | 128 | 0.42 | 123.8 | 26.4 |
| Qwen 4 · llama.cpp · final baseline | long | 3804 | 128 | 13.27 | 286.7 | 25.1 |

The [15-minute sustained generation benchmark](sustained-mac.md) reports five-minute throughput windows, time to first token, resident memory and swap.

## Tuning results

- Qwen 4 · llama.cpp · MTP depth 1, short prompt. +4.0% generation throughput relative to its baseline. The generated text matched in 3/3 runs.
- Qwen 4 · llama.cpp · MTP depth 1, long prompt. -0.6% generation throughput relative to its baseline. The generated text matched in 3/3 runs.
- Qwen 4 · llama.cpp · MTP depth 2, short prompt. -6.9% generation throughput relative to its baseline. The generated text matched in 3/3 runs.
- Qwen 4 · llama.cpp · MTP depth 2, long prompt. -7.5% generation throughput relative to its baseline. The generated text matched in 3/3 runs.
- Qwen 4 · llama.cpp · microbatch 256, short prompt. +16.8% generation throughput relative to its baseline. The generated text matched in 3/3 runs.
- Qwen 4 · llama.cpp · microbatch 256, long prompt. -2.2% generation throughput relative to its baseline. The generated text matched in 3/3 runs.

## Context and memory

- baseline-repeat passed the three-code retrieval check at 3,974 prompt tokens.
- baseline-repeat passed the three-code retrieval check at 7,790 prompt tokens.
- ubatch-256 passed the three-code retrieval check at 3,974 prompt tokens.
- ubatch-256 passed the three-code retrieval check at 7,790 prompt tokens.
- The first baseline started with no swap in use. macOS reported about 1.8 GiB used after that baseline and about 2.5 GiB after the MTP runs. These are system-wide figures that include any other running processes.
- The default microbatch size is 512. The smaller microbatch changes prefill chunking while keeping the model weights and 8K context fixed.

The default launch profile uses no speculative decoding and the default microbatch. MTP depth 1 slightly increased short-prompt generation speed in the initial comparison while increasing long-prompt latency. Depth 2 was slower. A 256-token microbatch increased short-prompt generation speed in its run and slowed long-prompt prefill. Neither change improved both prompt workloads.

Separate quality runs tested [synthetic tasks and a 24-turn ledger](mac-capabilities.md) and [eight sampled GSM8K problems](mac-gsm8k.md).

## Reproduce

Qwen uses llama.cpp 1.1.1 with Metal and Unsloth UD-IQ4_XS (revision 252c8a4e6592fd0e6e9a603f0230eb55eddcbe5c). Keep both GGUF shards in the same directory and pass the first one to llama-server. Use `-c 8192 --parallel 1 -ngl 99 --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU --reasoning off`. Run `python3 benchmark-qwen4.py` while the server listens on localhost port 8194. For MTP, add `--spec-type draft-mtp --spec-draft-n-max 1` or set the depth to 2.
For the smaller microbatch, add `--ubatch-size 256`. Run `python3 qwen-stability.py` with the server listening on the same port to repeat the retrieval checks.

- [Qwen GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/main/UD-IQ4_XS)
- [Inference optimisation methodology](https://github.com/sybil-solutions/inference-optimisation-skill)
- [Raw samples](benchmark-results.json)

[iPhone 14 Pro Qwen 4 measurements for resident Q8 and Q4](iphone14-resident.md)
