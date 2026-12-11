# Deferred Qwen4 · first nine-turn attempt

The first two replies matched exactly and passed 7/7 checks. Turn 3 stopped after 30.39 seconds at serious heat. Six prompts were not submitted.

The phone was charging. The completed turns ran at 2.736 and 2.822 tokens/s after the first token. The partial third answer generated 90 tokens. We excluded it from accuracy and speed. The complete session failed the thermal gate. See the [receipt and scores](iphone14-qwen4-deferred-stop.json).

TensorFold 5d261e8 on iPhone 14 Pro, A16, 6 GB unified memory, smol-metal c35f441, compact Qwen4-35B-A3B Q6/Q2_K/IQ4_NL 25.24 GB, Q8 KV, context 2048, two readers, 16 rows, 256 output tokens, greedy, thinking off. TF_QWEN_COMPACT_MULTI_IF=1, TF_QWEN_COMPACT_ROWS=16, TF_DECODE_POLICY=metal-defer, TF_EXPERT_CACHE_MIB=352.
