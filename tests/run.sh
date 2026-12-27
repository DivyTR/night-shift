#!/usr/bin/env bash
# Runs the test suite headless and fails if any test fails OR the engine logs a script
# error. GDScript runtime errors abort a test function without raising, so the log is
# the only reliable signal for them. The suite runs three times at once: in first person
# (LOOK=eyes), with the camera that follows you (3d) and with the pixel-art office (2d),
# each with its own user folder.
set -uo pipefail
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
pids=()

for look in eyes 3d 2d; do
  LOOK=$look XDG_DATA_HOME="$work/$look" "$GODOT" --headless --path . -s res://tests/run_tests.gd >"$work/$look.log" 2>&1 &
  pids[${#pids[@]}]=$!
done
status=0
i=0
for look in eyes 3d 2d; do
  wait "${pids[$i]}" || status=1
  i=$((i + 1))
  echo "=== $look ==="
  cat "$work/$look.log"
  if grep -qE 'SCRIPT ERROR|^ERROR:' "$work/$look.log"; then
    echo ""
    echo "Engine errors were logged during the tests ($look):"
    grep -E 'SCRIPT ERROR|^ERROR:' "$work/$look.log"
    status=1
  fi
done
rm -rf "$work"
exit $status
