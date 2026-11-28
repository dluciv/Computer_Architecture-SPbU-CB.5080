#!/usr/bin/env bash
# Симулятор Verilator в foreground. Запускать из любого каталога.
# Ctrl+C завершает процесс.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
COMMON="$(cd "$HERE/.." && pwd)"

for f in cmd.fifo disp.fifo; do
    [ -p "$COMMON/$f" ] || mkfifo "$COMMON/$f"
done

cd "$HERE"
verilator --binary --timing -Wno-fatal -Wno-TIMESCALEMOD --top tb_clock -o Vclock \
    interface.sv bcd_alu.sv seg7_enc.sv clock_core.sv tb_clock.sv

echo "verilator: жду команды из $COMMON/cmd.fifo (Ctrl+C — выход)"
exec ./obj_dir/Vclock +CMD="$COMMON/cmd.fifo" +DISP="$COMMON/disp.fifo"
