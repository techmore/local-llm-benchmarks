# Agent-task eval

Twelve shell tasks of the kind a coding agent does day to day:
- find disk hogs;
- pick the fastest arm from JSONL receipts;
- edit one value in a JSON config;
- list the `INK_*` env vars C++ code reads;
- fix a bug until the unit tests pass;
- triage a server log;
- commit one file but not another;
- turn a CSV into a sorted markdown table;
- pull a fact out of a long model card;
- delete only `*.tmp` files;
- repair broken JSON;
- find two services on the same port.

The model replies with one ```bash block per turn and sees the output, until it says DONE (at most 12 steps). A check function then inspects the task folder. Every check was verified to pass with a correct solution and fail with none. Commands run under `sandbox-exec`, with no network and writes only inside the task folder.

```
python3 agenteval.py http://127.0.0.1:PORT MODEL out.jsonl [--effort low] [--only task,task]
```

## Results (M1 Pro 32 GB)

| Model · engine | Passed | Median per task | Total | Notes |
|---|---|---|---|---|
| Inkling 2 Mini oQ4e-mtp · mlx-serve, effort low | **12/12** | 15 s | 408 s (149 s for 9 tasks on a quiet GPU) | 3 tasks ran while another server held 3.2 GB of GPU memory; one of them took 229 s |

12/12 means the set is too easy to rank strong models. A harder tier follows: multi-file edits, longer logs, tasks that need recovering from a failed command, and ambiguous instructions.
