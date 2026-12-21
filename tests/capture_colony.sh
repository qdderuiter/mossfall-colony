#!/usr/bin/env bash
# Renders the reference colony (colony=1) at seed 42, noon, zoom 1.25 and 2.0, with the HUD on and clean,
# through Forward+ on lavapipe, plus meta.json. Usage: tests/capture_colony.sh <outdir> [key=value ...]
# Extra key=value args go to tests/screenshot.gd after the defaults (seed=, elapsed=, frames=, ...).
set -euo pipefail
out="${1:?usage: tests/capture_colony.sh <outdir> [key=value ...]}"
shift || true
cd "$(dirname "$0")/.."
mkdir -p "$out"
export VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
width=1600; height=900
# value of a key=value extra arg, or a default
arg() { local v="$2"; for a in "${@:3}"; do [[ "$a" == "$1="* ]] && v="${a#*=}"; done; echo "$v"; }
seed=$(arg seed 42 "$@"); elapsed=$(arg elapsed 144.9 "$@"); frames=$(arg frames 90 "$@")
for zoom in 1.25 2.0; do
  for mode in hud clean; do
    xvfb-run -a -s "-screen 0 ${width}x${height}x24" godot --rendering-driver vulkan --resolution "${width}x${height}" \
      --path . res://tests/screenshot.tscn -- colony=1 seed="$seed" elapsed="$elapsed" frames="$frames" zoom="$zoom" \
      clean=$([[ $mode == clean ]] && echo 1 || echo 0) "$@" out="$out/colony_z${zoom}_${mode}.png"
  done
done
cat > "$out/meta.json" <<JSON
{
  "git_sha": "$(git rev-parse HEAD)",
  "git_dirty": $([[ -n "$(git status --porcelain -- scripts scenes assets tests)" ]] && echo true || echo false),
  "godot": "$(godot --version | head -1)",
  "renderer": "Forward+ (vulkan) via lavapipe",
  "vulkan_icd": "$VK_ICD_FILENAMES",
  "seed": $seed,
  "elapsed": $elapsed,
  "zoom": [1.25, 2.0],
  "frames": $frames,
  "resolution": "${width}x${height}",
  "extra_args": "$*",
  "date": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
JSON
echo "captures in $out"
