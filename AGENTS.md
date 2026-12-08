# Qwen 4 benchmark guidance

Use 0xSero's inference optimisation skill as the experiment method for this
project. Read the relevant references before changing the runtime, checkpoint,
or benchmark. Keep the method pinned so later runs remain comparable.
[Inference optimisation skill at fda968e](https://github.com/sybil-solutions/inference-optimisation-skill/blob/fda968e7fc1996aa23c67139c755fe541c9d4be0/skills/inference-optimisation/SKILL.md)

- Target Qwen 4 on the M1 Pro and iPhone 14 Pro. Record the exact checkpoint,
  runtime revision, hardware, context limit, and active inference settings.
- Establish the original build and settings as the control. Change one setting
  at a time and keep the checkpoint, prompt, generation settings, and intended
  context fixed for speed comparisons. Label changes to context, precision,
  or output behavior explicitly.
- Record startup, first-token latency where observable, prompt throughput,
  generation throughput, and the real token counts. Report peak memory and
  include swap on the Mac and effective cache size and thermal state on iPhone.
  For flash streaming, separate the size of the model on disk from resident
  memory. Measure storage bandwidth and cache misses before claiming an I/O
  ceiling.
- Keep raw samples and failed experiments. Serialize GPU tests, repeat the
  baseline around candidates where possible, and repeat surprising results.
  Use six or more valid samples before promoting a setting based on speed.
  Smaller samples may be published as initial observations with the count
  and test conditions.
- Check output parity for settings that should leave the answer unchanged.
  Verify retrieval close to the declared context limit and a sustained run
  within the device memory budget before recommending a setting. List any
  checks still pending and qualify conclusions to the workloads tested.
