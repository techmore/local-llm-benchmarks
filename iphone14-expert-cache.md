# Expert reads on the iPhone 14 Pro

Three real Qwen4 sessions on A16 recorded 50–75 GiB of expert reads per two-question session. Each used 151 expert slots (254.8 MiB) across 40 layers, with eight experts selected per token per layer. The following are aggregate software counters over the entire session, including prefill, generation and forecast reads. They describe requested I/O. Physical storage traffic and average device bandwidth need separate measurement.

| Session | Prompt tokens across two turns | Generated tokens | Demand hit rate | Expert reads, GiB | Read calls | Accumulated demand read time |
|---|---:|---:|---:|---:|---:|---:|
| Block 1, resident Q8 | 193 | 19 | 28.90% | 50.08 | 60,257 | 42.81 s |
| Block 1, resident Q4 | 193 | 50 | 33.13% | 62.02 | 74,827 | 43.66 s |
| Block 2, resident Q4 | 232 | 62 | 33.06% | 74.91 | 90,405 | 53.43 s |

Only the first two sessions used identical prompts. They returned different token counts. The counters support measuring expert streaming next, but cannot rank resident precision or establish how much of first-token latency came from storage. The sessions reached serious or critical thermal state. The hit-rate denominator is the engine's count of distinct demanded keys per routing operation. The read-byte counter includes forecast reads and uses binary units.

## Next controlled change

Record per-prefill counters and capture the routing trace for a synthetic prompt with the existing 256 MiB cache. Replay the same demand sequence offline to estimate misses at other cache sizes. Then use a physically measured run to check whether fewer misses translate to lower first-token latency without exceeding the A16 memory budget. Hold all eight expert choices fixed, compare the generated token IDs, and measure prefill separately from decode. Only change forecast strategy after measuring the cache-size effect.

[Raw counters](iphone14-expert-cache.json) · [Physical test protocol and answers](iphone14-tg32-accuracy.md) · [Engine cache implementation](https://github.com/ThinkOffApp/TensorFold/blob/b2b997a2ff27bae446770b53c7332bdda68b954c/zig/src/families/qwen4/expert_cache.zig)

The [offline replay tool](replay-expert-demand.py) reads TensorFold's opt-in expert selection trace. It pins all selected experts for each layer batch and compares demand-only LRU with a future-aware minimum-load bound at the same slot count. The bound is a diagnostic, not a deployable policy. The production engine also forecasts reads and uses LFU. Run `python3 replay-expert-demand.py synthetic-prompt.trace --slots 151 227 303`. Use a dedicated synthetic-prompt capture because writing a trace can perturb device timing.
