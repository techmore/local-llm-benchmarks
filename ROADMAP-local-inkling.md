# Roadmap: a useful local model on the M1 Pro Mac and the iPhone 14 Pro

Last updated 2026-12-10. Detailed results live in `inkling-2-mini-optimization-card.md`. Agent-task eval: `agenteval/`.

## Goal

A local model plus engine, driven through one OpenAI-style API by the Inkling Studio app, that can do the kind of work a coding agent does: shell commands, log and receipt parsing, config edits, bug fixes with tests, git, and summarizing long tool output. It also has to feel usable.

| Target | Mac (M1 Pro, 32 GB) | iPhone 14 Pro (6 GB) |
|---|---|---|
| First words | ≤ 3 s | ≤ 8 s |
| 300-token chat answer | ≤ 30 s | ≤ 90 s |
| Hard task | ≤ 2 min | ≤ 5 min |
| Heat | — | no "serious" within 5 min, from a nominal start |
| Agent tasks (20) | as many as possible, at the fastest time per task | the subset that fits a phone (chat, light tools) |

We trade some intelligence for usability only where our own tests show a gain in speed or responsiveness.

## Where we stand

| | Mac | Phone |
|---|---|---|
| Model | Inkling 2 Mini | Inkling 2 Mini, Bonsai IQ2_XXS (7.7 GB, streamed from flash) |
| Engine | **mlx-serve, oQ4e-mtp**: 30.6 tok/s, GSM8K 29/30, Multi-IF 7/9, **agent tasks 20/20** (median 15–22 s per task) | **smol-metal**: defer 0.05 + cache prior 0.05, 2 read threads, 3.4–4.4 tok/s |
| Response time | smol at 6 GiB: PASS 4/4; mlx-serve not yet run through the app's test | chat ~57 s (pass), first words 4.8 s (pass), heat not serious from a nominal start; hard task not yet measured |
| Long context | 32K fine; 128K decode 2.9 tok/s; 256K prefill takes hours | not attempted |

Ruled out, with reasons in the card:
- tinygrad and teenygrad;
- BaseRT (closed engine);
- GPU routing (−8 GSM8K);
- 2 loop passes for every token;
- 64-expert MAPLE prune;
- the CPU rescue on the A16;
- the 12% skip on the phone;
- drafting on the M1 (mlx-serve, omlx, mlxfast, smol).

## Running now

1. **Prime LoRA A/B** (Bonsai on llama.cpp, with and without the Prime adapter): 20 agent tasks + GSM8K. Prime claims far less over-thinking, so the question is whether we get fewer thinking tokens and faster answers at the same pass rate.
2. **Downloads:** Gemma 4 26B-A4B IQ2_M, LA-REAP-64E, gpt-oss-20b, Qwen 3.6 35B-A3B IQ2_XXS, and the Qwen 3.6 phone GGUF (smolmaxxing). Shrunky and Prime are already here.

## Next, in order (each step's result decides the next)

The Mac GPU runs one thing at a time; the app session stays off it until each step is done.

1. **MoL-Hybrid decode** (`INK_DECODE_PASSES=1` in smol, built). Reads the prompt with 3 passes and writes with 1, reading pass-3 memory. Test hybrid vs exact on the same model: GSM8K 30, Multi-IF 9, the 20 agent tasks, and the 300-token response time.
   - **Keep** if GSM8K is within 1 and the agent tasks within 1, with a clear speed gain. Then it goes to the phone (step 7), where it should roughly halve expert reads.
   - **Port it to mlx-serve** (MLX) if it holds, so the Mac's fastest engine gets it too.
2. **Rosetta rerun** (quiet GPU, base vs LoRA, 20 decompile tasks, 8K-token cap at the recommended effort). The first run lost 7 of 10 base answers to a 3K cap. This answers whether RL post-training of Inkling, applied as a LoRA to our quantized model, keeps its gains. If it does, the same route can carry our own usability tuning (step 9).
3. **MTPLX** (Apache-2.0, built from source): its Inkling Bare Speed pack, built locally from the SER8 checkpoint, with its MTP drafter on and off. Same speed test, agent tasks and GSM8K. A Danilo Poccia write-up (M5 Pro) had Inkling on MTPLX finish three agent coding tasks in 2 min 24 s, where Bonsai 2 27B took 12 min 22 s. Drafting may pay off on agent output even though it didn't on chat. Then a **native tool-call mode** for the agent eval: in that write-up Inkling broke 7 of 10 calls to a tool named `read_file`.
4. **mlxfast retest** of today's main (c7f04b3) against mlx-serve and smol: same 300-token chat and agent tasks.
5. **Model bake-off on the Mac:** agent tasks (main score), then GSM8K, Multi-IF and response time. Order: Prime-merged Inkling, Shrunky-18B, Gemma 4 26B-A4B, LA-REAP-64E, gpt-oss-20b, Qwen 3.6 35B-A3B. Quality uses the GGUFs; finalists are timed on their fastest Mac engine, which is MLX where it exists.
6. **App defaults:** Mac Inkling on mlx-serve (port 11234) once steps 1–4 confirm it, and the phone at io=2 once the app's response-time rerun passes.
7. **Phone:**
   - (a) MoL-Hybrid on smol: response time and heat.
   - (b) Qwen 3.6 35B-A3B phone GGUF, streamed the smolmaxxing way (expert pool, routing bias, 2 big-core threads), against Inkling. It runs 4.9–5.7 tok/s on a 2022 Android phone.
   - (c) Nanbeige 3B, fully resident, as the fast fallback.
8. **Adaptive loop exit** (from Adaptive-Looped-Qwen4): stop after pass 1 or 2 on easy tokens using a free signal, such as top-1 agreement or a small hidden-state change. Measure first how often the pass-2 token matches the pass-3 token. This may stack with MoL-Hybrid's confidence fallback.
9. **Our own post-training, only if steps 1–4 leave a gap:** a LoRA trained on our agent-task transcripts for shorter thinking and cleaner tool use, following the Prime and Rosetta recipes.

## Long context (250K–1M), in parallel once the GPU is free

- **JetBrains K2V1 two-tier KV** (their llama.cpp branch `inkling2-mini-500k`, CUDA only so far): port to Metal. This makes the per-token KV read roughly constant, the cause of our 128K slowdown. A proposed separate session (`k2v1-metal-port`) is waiting for the user to start it.
- **Faster prefill:** their attention-kernel work, plus mlxfast's prompt-path kernels. Without it, prompts past 128K take hours.
- **Retrieval into 16–32K prompts** as the practical fallback for the app.

## Rules we keep

- Two engines are fine (one for the Mac, one for the iPhone) when each is the fastest on its platform; a shared codebase is not a goal in itself (user decision, 2026-12-10). That leaves mlxfast with no remaining advantage on the M1 (16.2 tok/s vs mlx-serve's 30.7 in round 2), so its retest is dropped.

- Build engines from source; no closed or prebuilt engines.
- One GPU job at a time; contended numbers don't count.
- Every result goes into the card or this repo, and is pushed right after committing.
- The phone runs only when it's free and unlocked, starts from nominal heat (the app's 30 s heat gate), and never shares runs with the app session.

## Watch list (not released or not yet testable)

- **Ai2 Olmo 72B MoE** (72.6B total, 4.1B active, fully open; previewed at NeurIPS on 2026-12-10, with no weights or benchmarks yet). Too large for the Mac at 4 bits (about 38 GB). At 2 bits (about 20 GB) it could be a phone streaming candidate: 4.1B active with no loops may mean fewer expert reads per token than Inkling's 48 layer visits. Test it once there's a GGUF and agent-task scores.
