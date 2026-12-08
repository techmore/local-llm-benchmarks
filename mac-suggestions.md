# Follow-up suggestions on the M1 Pro: llama.cpp Qwen 4 vs TensorFold Qwen3.8-27B

This measures one job for the shared chat: after a reply, return three short follow-up messages the user could send next. Each engine read the same six short synthetic conversations and had to answer with a JSON array of exactly three strings.

Qwen4-35B-A3B on llama.cpp returned a full set in a median **1.65 s**, with first text at **0.55 s**. TensorFold with Qwen3.8-27B took a median **7.51 s**, with first text at **4.99 s**. Each engine returned strictly valid JSON in 15 of 18 replies. All three Qwen 4 misses were correct arrays inside Markdown code fences, so a fence-stripping parser recovers 18 of 18. All three TensorFold misses wrapped each suggestion in a `{"type":"text","text":…}` object, so the same parser keeps 15 of 18. **Decision: use llama.cpp with Qwen 4 for chat suggestions on this Mac.**

The engines ran different checkpoints. Qwen 4 is not in TensorFold 1.4.0's Mac catalog, and the phone's NVFP4 Qwen 4 checkpoint returns `UnsupportedQuantization` there. Qwen3.8-27B is the highest-rated model on TensorFold's list for this Mac. This result therefore compares two complete setups available on this machine, not the two runtimes on one checkpoint.

| Engine and checkpoint | n | First text, s | Full set, s | Decode, tok/s | Generated tokens | Strict JSON | Usable after fence strip | Load, s |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| llama.cpp · Qwen4-35B-A3B UD-IQ4_XS | 6 | 0.55 | 1.65 | 28.7 | 37 | 15/18 | 18/18 | 35.7 |
| TensorFold · Qwen3.8-27B MLX 4-bit + DFlash2 | 6 | 4.99 | 7.51 | 14.8 | 40.5 | 15/18 | 15/18 | 265.8 |

Timing columns are medians of the first run of each conversation (n = 6 per engine). Each engine ran every conversation three times. llama.cpp answered the second and third runs from its prompt cache, evaluating 4 new tokens each time. TensorFold reported `cached=0` on every request. The cached repeats are in the raw data but are excluded from the timing medians. JSON validity counts all 18 replies.

TensorFold's delay before first text was prompt processing, not reasoning. Its log reports `thinking=False`, `effort=none` and 0 reasoning tokens. The prompts were 178–185 tokens. TensorFold read them at about 36 tokens/s with no reuse between requests. Across all 19 requests, including the warm-up, its DFlash2 drafter accepted 566 of 1,505 drafted tokens (38%).

## Conditions

- Hardware: Apple M1 Pro, 32 GiB unified memory, macOS 27.2.1 (26B131). One server ran at a time, with no download running during the measured requests.
- llama.cpp 1.1.1 (build 12977, commit 1579b0254), Metal. [Unsloth Qwen4-35B-A3B UD-IQ4_XS at 252c8a4](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/252c8a4e6592fd0e6e9a603f0230eb55eddcbe5c/UD-IQ4_XS). Options: `-c 8192 --parallel 1 -ngl 99 --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU --reasoning off`, served on port 8194.
- TensorFold `tensorfold-native` 1.4.0 (macOS arm64 release), Metal. [TensorFold/Qwen3.8-27B-MLX-4bit at 22d8d53](https://huggingface.co/TensorFold/Qwen3.8-27B-MLX-4bit/tree/22d8d538154e0e5b6f8dcb1fcc74a60a0798104c) with the [z-lab/Qwen3.8-27B-DFlash2 drafter at 50307d4](https://huggingface.co/z-lab/Qwen3.8-27B-DFlash2/tree/50307d4c4cde6860d4eee73e2547cd786fe8e8a4). Options: `--context 8192 --no-thinking --no-update-check`, profile `stable`, with drafts on as TensorFold recommends for this Mac. TensorFold kept 17.7 GiB wired. At startup it warned of memory pressure with 7.6 GiB reported available.
- Requests: streaming OpenAI-compatible `/v1/chat/completions`, temperature 0, 120-token cap, one system message plus the conversation as a single user message. One unrecorded warm-up request preceded each engine.
- First text runs from request submission to the first non-empty content delta. Decode is (completion tokens − 1) ÷ (total − first text), using the server-reported completion count. Load runs from model loading to server readiness, as each server's own log reports it.

## Not measured

- **Peak memory and swap.** The script sampled the server process's resident size. That figure excludes llama.cpp's memory-mapped weights and Metal-wired memory, so it is not a memory measurement. The `peak_rss_bytes` field in the raw rows should not be read as one.
- **Thermal state.**
- **Longer chat histories.** The fixtures are short. Real chats are longer, and prompt processing grows with length. That would widen TensorFold's first-text gap more than llama.cpp's, but it was not measured.
- **Suggestion quality.** No grader scored it. The raw rows contain every reply, so the outputs can be compared directly.
- **Repeated control runs.** No baseline was repeated around the candidate. Six timing samples per engine make this an initial observation.

## Reproduce

Start one server at a time, then run the benchmark script against it. The `--pid` option is only used for the resident-size sampling described above.

```sh
python3 mac-suggestions.py --url http://127.0.0.1:8194 --label "llama.cpp · Qwen 4" --pid "$(pgrep -f llama-server)" --out mac-suggestions-results.jsonl
python3 mac-suggestions.py --url http://127.0.0.1:8197 --model Qwen3.8-27B-MLX-4bit --label "TensorFold · Qwen3.8-27B" --pid "$(pgrep -f 'tensorfold-native serve')" --out mac-suggestions-results.jsonl
```

[Script and fixtures](mac-suggestions.py) · [Raw replies, timings and token counts](mac-suggestions-results.jsonl)
