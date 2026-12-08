# Three consecutive Qwen 4 replies on one iPhone 14 Pro

One foreground TensorFold process completed three consecutive prompts using the normal local chat send path. The Mac collected the records. The A16 ran inference and kept the conversation on the iPhone. Every recorded event carried the same process identifier from app open through the completion marker. The trace contains one engine load, zero recorded resets or failed turns, and three saved answers. Both follow-ups explicitly reported retained context.

| Turn | Engine state | Fresh prompt tokens | Prefill (s) | First visible fragment (s) | Output tokens | Decode (tok/s) | Submit to saved answer (s) |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | Cold | 74 | 27.11 | 44.84 | 8 | 1.41 | 50.52 |
| 2 | Retained | 30 | 10.88 | 10.88 | 2 | 0.99 | 12.92 |
| 3 | Retained | 20 | 7.62 | 7.62 | 1 | 0.71 | 9.05 |

Fresh prompt tokens include chat-template and turn boundary tokens consumed in that generation. Time to the first visible fragment measures the first non-whitespace text callback on the phone after local dispatch. It includes model load on the first turn. Prefill and decode times come from the native engine. The final column also includes saving the assistant reply. Browser or network timing is outside this phone-only session.

## Conversation

**Turn 1**

Prompt — Repeat exactly: The purple boat crossed the quiet lake.

Reply — The purple boat crossed the quiet lake.

**Turn 2**

Prompt — What color was the boat? Reply with exactly two words: the color followed by boat.

Reply — Purple boat

**Turn 3**

Prompt — Reply with only the digit 7.

Reply — 7

Across the three prompts, 2/3 replies exactly matched the reference and 3/3 matched when letter case was ignored. The second prompt queries a fact supplied on the first turn. This is one conversation with three different inputs, so differences between turns combine model startup, input length and retained context.

The verified RadixArk Qwen4-35B-A3B-NVFP4 checkpoint ran on the 6 GB A16. The phone requested a 256 MiB expert cache and a 2,048-token context, with resident Q8 and greedy decoding. Model load took 17.72 s. Peak process footprint observed at turn boundaries was 3.00 GiB. All three turns reported nominal thermal state. Prefix priming, the shortened system prompt and model prepacking were disabled. The raw record includes timestamps relative to the launch.

[Three-turn raw metrics and transcript](iphone14-continuous.json)
