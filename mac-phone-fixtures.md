# Mac reference on the six prespecified iPhone tasks

The M1 Pro scored **0/6 strictly correct** and **0/6 on the phone's alternate content rule**. Both ordering replies contained the right names in the right order, surrounded by curly braces. The requested JSON arrays require square brackets. Both arithmetic answers and the code-trace answer were numerically wrong. The filter response omitted one qualifying name and reached the output cap.

| Seed | Task | Reference | Model output |
| ---: | --- | --- | --- |
| 17 | Arithmetic | 28 | 63 in Markdown bold |
| 17 | Ordering | fir, elm, pine, ash | Right order in braces |
| 17 | Filtering | ash, pine | Only pine in the array, followed by a truncated explanation |
| 17 | Code tracing | −24 | 14 in Markdown bold |
| 29 | Arithmetic | 59 | 71 in Markdown bold |
| 29 | Ordering | yew, fir, ash, pine | Right order in braces |

The six user prompts and reference answers match the prespecified phone protocol exactly. Every prompt started a fresh context. The test preserved TensorFold's iPhone system message on the Mac, disabled thinking, used greedy decoding, and capped generation at 48 tokens. SHA-256 checks for all six rendered prompt strings agreed with independent rendering of the pinned phone checkpoint template. The phone logs for the first two fixtures reported 97 and 96 prompt tokens, matching the Mac counts. [Pinned phone template](https://huggingface.co/RadixArk/Qwen4-35B-A3B-NVFP4/blob/7d83fac3c8f038eebf69d6373e332853fb5001a7/tokenizer-compat/chat_template.jinja)

Strict scoring requires the entire response to parse as the correct JSON type and value. The alternate rule accepts one correct integer or one correct JSON array embedded in a reply. Both scores are published exactly as applied to the phone. The ordering observations above describe failures of format adherence that those rules capture.

This is an independent reference on the M1 Pro's Unsloth UD-IQ4_XS GGUF and llama.cpp build 12977. TensorFold uses RadixArk NVFP4 and a different engine on the iPhone. The results cannot isolate a hardware or quantization effect. The [broader Mac capability suite](mac-capabilities.md) used different prompts or settings, including a longer response budget.

## Reproduce

Use the [baseline M1 Pro launch settings](README.md#reproduce) with one slot, a 2,048-token context, `--cache-reuse 0` and port 8197. Run `python3 mac-phone-fixtures.py`. Each JSON line includes the prompt, reference, actual output, scores, effective token counts and rendered prompt hash.

[Harness](mac-phone-fixtures.py) · [Six raw results](mac-phone-fixtures-results.jsonl) · [Physical iPhone measurements](iphone14-resident.md)
