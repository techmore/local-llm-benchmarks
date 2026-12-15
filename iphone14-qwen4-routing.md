# Qwen4 on iPhone 14 Pro · routing and expert reads

Metal led at 2.225 tok/s. Splitting the reads and overlapping shared work reached 2.144. No completed run cleared 2.5 tok/s. Three complete trials, all 42 IDs matched and heat stayed nominal. One sample per mode. Two incomplete runs excluded. Wait includes prior work and excludes CPU fetch.

| Trial | tok/s | Route wait | Route GPU | Wake | Fetch | I/O to GPU | Expert GPU | Shared GPU | First text s | Peak GiB | Heat |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| Split + shared 1 | 2.144 | 431.8 | 104.4 | 6.5 | 1.0 | 269.2 | 41.0 | 6.5 | 11.79 | 2.90 | nominal |
| Metal 1 | 2.225 | 417.6 | 103.4 | 7.5 | 1.6 | 240.9 | 42.3 | 0.0 | 11.56 | 2.90 | nominal |
| Cached 1 | 1.905 | 254.8 | 102.6 | 6.3 | 232.8 | 0.0 | 42.1 | 0.0 | 10.68 | 2.87 | nominal |

All timing columns between route wait and shared GPU are milliseconds per decode interval. The three completed runs are in execution order. All were on battery with low power mode off. Each held all eight routed experts, 1,640 grouped layers, 1,599 deferred waits and a 352 MiB explicit cache. The review fixture uses its own system instruction. Prefix reuse was enabled without a chat disk hit.

## What the wait measures

The [previous grouped result](iphone14-qwen4-generation96.md) showed 420.8 ms of host wait. This control reproduced it at 417.6 ms. Routing GPU work took 103.4 ms and observed GPU completion to host resumption took 7.5 ms. Expert read dispatch to GPU start averaged 240.9 ms per token, including scheduling. With deferred waits the CPU waits for the preceding expert commands when it asks for the next routing result. These timers overlap. They cannot be added to infer storage time.

Splitting gate, up and down into three independent Metal I/O buffers with separate event dependencies and executing the shared branch while they loaded did not cut the wait. All 1,635 read batches were split and the shared branch ran separately 1,640 times. On the cached CPU path, storage waits move into fetch. Zero I/O-to-GPU and shared values indicate paths without separate instrumentation for those operations.

## Incomplete runs

The four-reader uncached run matched all 42 IDs at 2.219 tok/s. Route wait fell to 201.8 ms but fetch took 226.1 ms. It lacks the terminal recovery record. The shared-only run last reported preflight waiting. Neither establishes a thermal pass. Repeats were interrupted and no mode was promoted. These token checks are for a single public task, not a full accuracy benchmark.

## Reproduction

Private qwen4-local 0666bfa. Split and Metal control used the initial build before adding direct four-reader modes. Same 96-row compact Qwen4, Q2_K, Q8 KV, greedy task extraction as the previous grouped run. Set TF_QWEN_COMPACT_PILOT=1, TF_REVIEW_PROBE=original, TF_QWEN_COMPACT_CAP=160, TF_QWEN_COMPACT_ROWS=96, TF_FUSE_Q2K=1, TF_COMPACT_PREFIX=1, TF_EXPERT_CACHE_MIB=352 and TF_DECODE_POLICY=metal-defer. TF_ROUTE_TEST in order was both, base, cached, uncached and shared. Decode uses 41 intervals through EOS. Thermal gate waits for nominal and includes 30 seconds of final recovery.

[Device events](iphone14-qwen4-routing.json)
