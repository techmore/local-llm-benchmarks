# System-prefix reuse on iPhone 14 Pro

The iPhone saved three control replies. Stage 3 accumulated 30.31 seconds of observed serious or critical thermal state through recovery. That stopped the paired run before stage 4 or the prefix-reuse arm.

| Arm | Input | Rows forwarded | Prefill | First text | Full turn | Thermal verdict |
|---|---|---:|---:|---:|---:|---|
| control | Repeat the sentence | 74 | 27.04 s | 45.51 s | 51.13 s | clean |
| control | Recall the color | 30 | 10.86 s | 10.87 s | 12.80 s | clean |
| control | Return one digit | 71 | 25.35 s | 25.36 s | 26.63 s | rework |

Each measured arm opened its own engine after iOS reported nominal thermal state. The protocol uses one Q8 engine load per arm, the production TensorFold system prompt, the original NVFP4 experts, 2,048-token context, a requested 256 MiB expert cache, GPU warm mode 1, greedy sampling and a ten-token output cap. A completed fourth stage includes a 30-second final observation. The first turn includes engine loading in first-text and full-turn time. Native prefill excludes model load. Each later fresh conversation reset the stream and retained the loaded weights. The arm order was control then candidate. OS file-cache state was uncontrolled.

The benchmark sampled thermal state every half second and on iOS thermal notifications. More than 30 seconds of combined observed serious or critical heat in one stage stops the run. A clean arm requires every stage and zero observed serious or critical heat; a nonclean control prevents candidate launch. The model decoded on the phone, and the Mac collected isolated benchmark telemetry. One sample per stage is a pilot. Longer contexts, repeated randomized arm order, and memory-pressure behavior need independent measurement. [Raw stage timings and sampled token IDs](iphone14-system-prefix.json) · [Mac check and implementation](mac-qwen4-system-prefix.md)
