# GSM8K sample on the M1 Pro

Qwen4-35B-A3B UD-IQ4_XS answered **8 of 8** sampled English GSM8K test questions correctly under the requested final-line format. Each response ended naturally within the 512-token limit. Together they used 619 completion tokens. The sample covers eight questions from the 1,319-question test split. Its score describes those specific questions.

The harness chose eight distinct zero-based row indices with Python's `random.Random(20261208).sample` before inference. Each fresh chat included one question and asked the model to work briefly, then place its numeric answer on a final line beginning with `####`. The grader compared that line with the reference, allowing comma separators and trailing decimal zeros. It graded the answer only. The model used greedy decoding, thinking disabled, no prompt cache and the [M1 Pro baseline settings](README.md#reproduce).

| Test row | Expected | Returned |
| ---: | ---: | ---: |
| 1046 | 189 | 189 |
| 342 | 87 | 87 |
| 64 | 300 | 300 |
| 1097 | 480 | 480 |
| 747 | 350 | 350 |
| 648 | 54 | 54 |
| 240 | 21 | 21 |
| 1263 | 500 | 500 |

## Reproduce

The script verifies the SHA-256 of the pinned test split. Start the baseline server on port 8194, then run the following commands.

```sh
curl --fail --location --output gsm8k-test.jsonl https://raw.githubusercontent.com/openai/grade-school-math/3101c7d5072418e28b9008a6636bde82a006892c/grade_school_math/data/test.jsonl
python3 gsm8k_sample.py gsm8k-test.jsonl
```

[Fixed dataset revision](https://github.com/openai/grade-school-math/tree/3101c7d5072418e28b9008a6636bde82a006892c) · [Scoring harness](gsm8k_sample.py) · [Model outputs and token counts](mac-gsm8k-results.jsonl)
