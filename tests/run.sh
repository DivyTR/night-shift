#!/usr/bin/env bash
# Runs the test suite headless and fails if any test fails OR the engine logs a script
# error. GDScript runtime errors abort a test function without raising, so the log is
# the only reliable signal for them.
set -uo pipefail
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/.."
log="$(mktemp)"
"$GODOT" --headless --path . -s res://tests/run_tests.gd 2>&1 | tee "$log"
status=${PIPESTATUS[0]}
if grep -qE 'SCRIPT ERROR|^ERROR:' "$log"; then
  echo ""
  echo "Engine errors were logged during the tests:"
  grep -E 'SCRIPT ERROR|^ERROR:' "$log"
  status=1
fi
rm -f "$log"
exit $status
