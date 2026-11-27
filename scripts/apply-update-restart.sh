#!/bin/sh
set -eu
ROOT=${1:-${IVI_ROOT:-/opt/ivi}}
BIN=${2:-$ROOT}

if command -v systemctl >/dev/null 2>&1 && systemctl is-enabled ivi-shell >/dev/null 2>&1; then
  systemctl restart ivi-shell || true
elif [ -x "$ROOT/run-ivi-shell.sh" ]; then
  "$ROOT/run-ivi-shell.sh" &
elif [ -x "$BIN/ivi-shell" ]; then
  "$BIN/ivi-shell" &
fi
