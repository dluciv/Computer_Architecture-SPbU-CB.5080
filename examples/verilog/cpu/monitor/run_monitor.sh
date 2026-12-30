#!/usr/bin/env bash
# Python REPL монитора. Симулятор должен уже ждать на FIFO.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE"
exec uv run monitor.py "$@"
