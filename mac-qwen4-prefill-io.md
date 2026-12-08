# Qwen 4 prefill reads and chunk width on M1 Pro

This M1 Pro ran the same verified NVFP4 checkpoint as the iPhone with TensorFold's iPhone profile. One diagnostic sample at each prefill chunk width produced the same answer and token IDs. The default 16-row chunks requested the fewest expert bytes in these runs. Smaller chunks remain a stability experiment for the phone.

| Prefill chunk | Completed chunks | Prefill time | Prompt throughput | Settled expert read requests | Peak process footprint |
|---:|---:|---:|---:|---:|---:|
| 16 rows | 5 | 4.778 s | 14.86 tok/s | 14.99 GiB | 3.006 GiB |
| 8 rows | 9 | 4.963 s | 14.30 tok/s | 18.51 GiB | 3.005 GiB |
| 4 rows | 18 | 6.674 s | 10.64 tok/s | 22.33 GiB | 3.006 GiB |

The test used one Apple M1 Pro with 32 GiB unified memory and macOS 27.2.1 (26B131). Each session used the same binary, the same 71 rendered prompt tokens, greedy sampling and a four-token cap. All three returned `**7**` with the same token IDs, including the stop token recorded by the checker. The digit was correct and the Markdown failed the requested exact format. This is one output-parity check on one prompt.

The engine reported a 2,048-token context and a 16-row scratch reservation in all trials. Each used Q8 for 425 resident matrices, lazy positional row reads, and expert reads opened with `F_NOCACHE`. The requested 256 MiB expert cache reserved 254.8 MiB across 151 slots. The run used the iPhone system message, mixer-based forecast and TensorFold iPhone kernel switches. The 26 pinned checkpoint files cover 46.92 GB on disk. [Pinned NVFP4 checkpoint](https://huggingface.co/RadixArk/Qwen4-35B-A3B-NVFP4/tree/7d83fac3c8f038eebf69d6373e332853fb5001a7)

## Where prefill requests went

| Chunk | Token row calls / time | PLE row calls / time | PLE metadata views / time | Expert read calls / demand read time |
|---:|---:|---:|---:|---:|
| 16 | 71 / 4.62 ms | 1136 / 90.30 ms | 2272 / 0.54 ms | 17735 / 1358.7 ms |
| 8 | 71 / 0.18 ms | 1136 / 1.38 ms | 2272 / 0.33 ms | 22240 / 1669.5 ms |
| 4 | 71 / 0.24 ms | 1136 / 1.49 ms | 2272 / 0.35 ms | 27025 / 2162.9 ms |

Each trial requested 290,816 token-embedding bytes and 145,408 per-layer embedding (PLE) bytes. PLE accessed 4,544 logical scale bytes through mappings. Mapped-scale page faults can happen during conversion, so view-lookup time alone cannot time every memory access. Expert requests include reads settled by the existing engine and may include overlapping forecast work. Their byte counts do not establish physical SSD throughput. The sessions ran in 16, 8, then 4 order without flushing the OS cache. Reported system swap use stayed at 4,140.62 MiB.

## Replay of actual routing demands

| Chunk | Recorded demand batches | 151 slots LRU / oracle | 227 slots LRU / oracle | 303 slots LRU / oracle |
|---:|---:|---:|---:|---:|
| 16 | 320 | 9,962 / 9,160 | 9,962 / 8,701 | 9,962 / 8,314 |
| 8 | 480 | 12,391 / 11,059 | 12,391 / 10,296 | 12,391 / 9,592 |
| 4 | 840 | 15,414 / 12,799 | 15,414 / 11,376 | 15,414 / 10,041 |

Replay holds every member of a current demand batch in cache until that batch is ready. Its oracle can see future demands and omits all forecast reads. It therefore bounds demand-only loads for the recorded batch order. The running engine instead uses an LFU policy with read-ahead. Lower replay load counts do not predict a corresponding speed increase.

The input and output routing picks were identical in order within each layer after flattening batches. The recorded demand batches include prefill and the brief decode session. Every prefill chunk completed on the Mac. The app can log a start and completion marker per chunk with `TF_QWEN4_PREFILL_CHUNK_LOG=1`; set `TF_QWEN4_PREFILL_ROWS=8` or `4` for the smaller candidates. Leaving the setting unset selects 16. These runs do not establish whether smaller chunks improve iPhone stability, memory headroom, or long-context retrieval.

An initial open needed the tokenizer alias declared in the signed app manifest. The adjusted checker used a symlink-only view of the verified files. A pilot without resident Q8 was excluded before the matched runs.

[Raw profile and exact switches](mac-qwen4-prefill-io-results.json) · [Replay utility](replay-expert-demand.py) · [16-row trace](mac-qwen4-prefill-rows-16.trace.gz) · [8-row trace](mac-qwen4-prefill-rows-8.trace.gz) · [4-row trace](mac-qwen4-prefill-rows-4.trace.gz)
