#!/usr/bin/env bash
# Симулятор Icarus в foreground. Запускать из любого каталога.
# Ctrl+C завершает vvp.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
COMMON="$(cd "$HERE/.." && pwd)"

for f in cmd.fifo disp.fifo; do
    [ -p "$COMMON/$f" ] || mkfifo "$COMMON/$f"
done

iverilog -g2012 -s tb_clock -o "$HERE/clock.vvp" \
    "$HERE/if_bundles.sv" "$HERE/bcd_alu.sv" "$HERE/seg7_enc.sv" \
    "$HERE/clock_core.sv" "$HERE/tb_clock.sv"

echo "icarus: жду команды из $COMMON/cmd.fifo (Ctrl+C — выход)"
cd "$HERE"
exec vvp clock.vvp +CMD="$COMMON/cmd.fifo" +DISP="$COMMON/disp.fifo"
