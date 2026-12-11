#!/usr/bin/env bash
# Inkling 2 Mini decode speed on Aurora (Fedora) Linux with omarchy-mlx, for comparison with macOS.
# Run on the Mac booted into Aurora, plugged in, nothing else heavy running:
#   curl -fsSL https://raw.githubusercontent.com/techmore/local-llm-benchmarks/main/aurora-inkling-speedtest.sh | bash
# Results: ~/inkling-aurora/results.jsonl (and the log beside it). Bring that file back to the Mac.
#
# Pins (change on purpose, never silently):
#   omarchy-mlx release v0.7.56 wheel (2026-12-03), mlx-lm 0.31.3 + omarchy patch set (install.sh --patch-venv)
#   model mlx-community/Inkling-2-Mini-4bit (Joshua Warren's tested checkpoint; also on the Mac for a same-weights control)
set -euo pipefail

WORK="$HOME/inkling-aurora"; VENV="$HOME/.venvs/mlx"; MODEL_REPO="mlx-community/Inkling-2-Mini-4bit"
WHEEL="https://github.com/joshuaswarren/omarchy-mlx/releases/download/v0.7.56/mlx_omarchy-0.32.4.dev202612031906+9a89fad90-cp314-cp314-linux_aarch64.whl"
RAW="https://raw.githubusercontent.com/techmore/local-llm-benchmarks/main"
mkdir -p "$WORK"; exec > >(tee -a "$WORK/run.log") 2>&1
echo "== $(date -Is) aurora-inkling-speedtest"

# 1. Preflight: Apple GPU on Linux, AC power, enough memory and disk.
[[ "$(uname -m)" == aarch64 ]] || { echo "Not aarch64: run this on the Mac booted into Aurora."; exit 1; }
if ls /sys/class/power_supply/*/online >/dev/null 2>&1 && ! grep -q 1 /sys/class/power_supply/*/online; then
  echo "On battery: plug in first (battery runs are not comparable)."; exit 1; fi
free -g | sed -n 2p
avail=$(df -BG --output=avail "$HOME" | tail -1 | tr -dc 0-9); echo "disk free: ${avail} GB"
(( avail >= 25 )) || { echo "Need about 25 GB free for the 17 GB model plus the venv."; exit 1; }

# 2. Packages (Fedora): Python 3.14 for the cp314 wheel, Fortran runtime, Vulkan tools for provenance.
if command -v dnf >/dev/null; then
  sudo dnf install -y python3.14 libgfortran vulkan-tools git curl patch
fi
vulkaninfo --summary 2>/dev/null | grep -E "deviceName|driverName|driverInfo" | head -3 || echo "vulkaninfo unavailable"

# 3. omarchy-mlx venv (system Borealis driver as is: do NOT install omarchy-mlx-vulkan or set VK_DRIVER_FILES).
unset VK_DRIVER_FILES MLX_OMARCHY_ALLOW_NON_APPLE || true
if [[ ! -x "$VENV/bin/python" ]]; then python3.14 -m venv "$VENV"; fi
"$VENV/bin/pip" install -q --upgrade pip
"$VENV/bin/pip" install -q "$WHEEL"
"$VENV/bin/pip" install -q --no-deps mlx-lm==0.31.3
"$VENV/bin/pip" install -q "transformers[sentencepiece]==5.16.1" numpy protobuf pyyaml jinja2 huggingface_hub
curl -fsSL https://raw.githubusercontent.com/joshuaswarren/omarchy-mlx/v0.7.56/install.sh | MLX_OMARCHY_VERSION=v0.7.56 bash -s -- --patch-venv "$VENV"
"$VENV/bin/python" -c "import mlx_lm.models.inkling2" && echo "inkling2 model code present (omarchy patches applied)"
"$VENV/bin/python" -c "import mlx.core as mx; print('device:', mx.default_device())"

# 4. Model (resumable).
"$VENV/bin/python" - <<EOF
from huggingface_hub import snapshot_download
p = snapshot_download("$MODEL_REPO")
print("model at", p)
open("$WORK/model_path", "w").write(p)
EOF

# 5. Speed test: same six prompts, greedy, thinking off, 400-token cap, 2 reps as the macOS run.
curl -fsSL "$RAW/aurora_inkling_speedbench.py" -o "$WORK/aurora_inkling_speedbench.py"
"$VENV/bin/python" -I "$WORK/aurora_inkling_speedbench.py" --model "$(cat "$WORK/model_path")" \
  --label "Inkling 2 Mini 4bit · omarchy-mlx v0.7.56 · Aurora Linux · M1 Pro 16-core · thinking off" \
  --out "$WORK/results.jsonl"

echo "== done. Results: $WORK/results.jsonl  Log: $WORK/run.log"
