#!/usr/bin/env bash
# Симулятор Verilator в foreground. Запускать из любого каталога.
# Ctrl+C завершает процесс.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"

for f in cmd.fifo evt.fifo; do
    [ -p "$ROOT/$f" ] || mkfifo "$ROOT/$f"
done

mkdir -p "$HERE/build"
cd "$ROOT"
verilator --binary --timing -Wno-fatal -Wno-TIMESCALEMOD -Wno-PINCONNECTEMPTY \
    --top tb_cpu -Mdir "$HERE/build/verilator" -o Vcpu \
    rtl/*.sv tb/tb_cpu.sv

echo "verilator: жду команды из $ROOT/cmd.fifo (Ctrl+C — выход)"
exec "$HERE/build/verilator/Vcpu" +CMD="$ROOT/cmd.fifo" +EVT="$ROOT/evt.fifo"
