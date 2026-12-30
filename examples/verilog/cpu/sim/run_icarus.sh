#!/usr/bin/env bash
# Симулятор Icarus в foreground. Запускать из любого каталога.
# Ctrl+C завершает vvp; монитор после этого отключается.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"

for f in cmd.fifo evt.fifo; do
    [ -p "$ROOT/$f" ] || mkfifo "$ROOT/$f"
done

mkdir -p "$HERE/build"
iverilog -g2012 -s tb_cpu -o "$HERE/build/cpu.vvp" \
    "$ROOT"/rtl/*.sv "$ROOT/tb/tb_cpu.sv"

echo "icarus: жду команды из $ROOT/cmd.fifo (Ctrl+C — выход)"
cd "$ROOT"
exec vvp "$HERE/build/cpu.vvp" +CMD="$ROOT/cmd.fifo" +EVT="$ROOT/evt.fifo"
