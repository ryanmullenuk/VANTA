#!/bin/zsh
# Downloads Apple's Core ML conversion of Depth Anything V2 Small (~49 MB, Apache-2.0).
set -euo pipefail
cd "$(dirname "$0")/.."
B="https://huggingface.co/apple/coreml-depth-anything-v2-small/resolve/main/DepthAnythingV2SmallF16.mlpackage"
P=Models/DepthAnythingV2SmallF16.mlpackage
for f in Manifest.json Data/com.apple.CoreML/model.mlmodel Data/com.apple.CoreML/weights/weight.bin; do
  mkdir -p "$P/$(dirname $f)"; curl -fL --progress-bar "$B/$f" -o "$P/$f"
done
echo "Model saved to $P"
