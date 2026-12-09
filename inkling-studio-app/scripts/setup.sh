#!/bin/bash
# Put llama.cpp b13083's llama.xcframework (iOS + macOS slices) into lib/build-apple/.
# Usage: scripts/setup.sh [path/to/llama.xcframework]
set -e
cd "$(dirname "$0")/.."
SRC=${1:-}
if [ -z "$SRC" ]; then
  echo "Build it from llama.cpp b13083 with: ./build-xcframework.sh  (then pass build-apple/llama.xcframework)"; exit 1
fi
mkdir -p lib/build-apple && rm -rf lib/build-apple/llama.xcframework && cp -R "$SRC" lib/build-apple/
echo "llama.xcframework ready; now run: xcodegen generate"
