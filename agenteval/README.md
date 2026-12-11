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

Hard tier (`--tier hard`), 8 tasks:
- rename a function across a package without touching a similar name;
- fix a build that fails twice (missing executable bit, missing output folder);
- find the first ERROR in a 3,000-line log and follow its request id;
- join two CSVs with best-of-runs and a tie rule;
- find a setting from a notes file and fix it for one platform only;
- write a reusable script that is checked on hidden data;
- find the commit that changed a value;
- a bulk edit scoped to one folder and to YAML files only.

| Model · engine | Hard tier | Median per task | Total |
|---|---|---|---|
| Inkling 2 Mini oQ4e-mtp · mlx-serve, effort low | **8/8** | 22 s | 182 s, quiet GPU |

Inkling solves all 20 tasks. The bake-off ranks the other models against this, and speed decides between models that tie.
