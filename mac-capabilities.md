# M1 Pro task scores and conversation state

Qwen4-35B-A3B UD-IQ4_XS ran on the M1 Pro with llama.cpp, 8,192 context tokens, greedy decoding, thinking disabled, and a 96-token output limit per turn. Each stand-alone fixture starts a fresh conversation. The ledger reuses every prior user message and actual model reply. Each request includes its conversation history.

The primary score requires the requested integer or JSON array to parse and equal the reference. Explanations, Markdown, or extra fields fail strict parsing. The separate ledger numeric score accepts a single integer optionally enclosed in Markdown bold. A correct final number embedded in a paragraph can therefore still fail these measures.

| Run | Arithmetic | Ordering | Filtering | Code tracing | Ledger, strict | Ledger, numeric |
|---|---:|---:|---:|---:|---:|---:|
| Ordinary decoding | 0/3 | 0/3 | 0/3 | 0/3 | 0/24 | 1/24 |
| Schema-constrained decoding | 0/3 | 3/3 | 2/3 | 0/3 | 3/24 | 3/24 |
| Held-out ordinary decoding | 0/2 | 0/2 | 0/2 | 0/2 | — | — |
| Held-out schema-constrained decoding | 0/2 | 2/2 | 2/2 | 0/2 | — | — |

On the eight held-out fixtures, the constrained model passed all four ordering and filtering tests. It missed both arithmetic and both code-tracing tests. Ordinary decoding scored 0/8 under the exact-output rule, although its two arithmetic explanations each ended in the correct value. All five ordinary ordering responses across the original and held-out sets also contained the correct order inside a wrapper. Use the strict scores when the caller needs machine-readable output.

The 96-token budget affected five ordinary responses in the initial suite and two in the held-out suite. No schema-constrained response consumed its full allowance.

The schema-constrained run was chosen after observing formatting errors. Its grammar specifies only the answer type (integer or string array). The held-out pair uses two additional generator seeds. These fixtures measure specific tasks and output requirements. Differences in throughput here also reflect different output lengths.

The 24-turn ledger uses three accounts, one transfer per turn, and a balance query after every transfer. An early error remains in the model's subsequent conversation history. A Mac model-file download ran during collection.

## Reproduction

Use the [M1 Pro baseline launch settings](README.md#reproduce), then run these commands with Qwen 4 listening on loopback port 8194.

```sh
python3 capability_suite.py
python3 capability_suite.py --constrain-format
python3 capability_suite.py --seeds 73 89 --turns 0
python3 capability_suite.py --constrain-format --seeds 73 89 --turns 0
```

[Raw responses, expected answers and token counts](mac-capability-results.json) · [Synthetic fixtures and scorer](capability_suite.py)
