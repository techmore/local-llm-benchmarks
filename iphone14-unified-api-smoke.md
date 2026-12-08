# Unified TensorFold API integration on iPhone 14 Pro

One signed TensorFold installation ran Qwen4-35B-A3B and LFM3-1.7B on the iPhone. The Mac relay accepted authenticated requests, returned completed replies and streamed server-sent events. All six integration checks passed. The six existing chat messages matched after deployment and the isolated requests. The Qwen checkpoint receipt and model file sizes matched across the installation. The app verified the LFM GGUF against its pinned digest before making it available.

| Check | Result | Client request to completion |
| --- | --- | ---: |
| Qwen 4, cold request | Returned `7` | 51.91 s |
| Qwen 4, fresh conversation with the engine still loaded | Streamed `8` and increased the native prefix restore count from 0 to 1 | 11.79 s |
| LFM3, thinking off | Returned `SAVED` | 2.28 s |
| LFM3, explicit prior conversation | Streamed the remembered word in two content events | 0.52 s |
| LFM3, thinking on with a supplied system message | Streamed only `133` as the visible answer. The engine counted 50 generated tokens. | 1.98 s |
| LFM3, one-token limit | Generated one native token and returned `finish_reason: length` | 0.58 s |

The phone reported Qwen 4 available in standard mode and LFM3 available with thinking off or on. Both used a 2,048-token context and greedy sampling. Qwen used the pinned TensorFold system-prefix engine with Q8 resident projections, NVFP4 experts and a 256 MiB expert cache. LFM3 used Q4_K_M GGUF and llama.cpp b13083 with Metal. The signed app binary digest, exact model and runtime pins, engine archive digests, request fixtures and native counters are in the raw receipt. [Sanitized integration receipt](iphone14-unified-api-smoke.json)

The client timings include relay dispatch, any model load, and output delivery. The smoke collected one sample per case with different prompts and output limits. First-visible latency, sustained thermal behavior, peak memory and comparative model quality were outside the measured scope. An earlier deployment check had a pending request until the running app was brought to the foreground. This table uses the final signed build and its separate six requests.
