#!/usr/bin/env bash
# Терминал 1: симулятор в foreground. Ctrl+C завершает vvp.
set -euo pipefail
cd "$(dirname "$0")"

for f in cmd.fifo disp.fifo; do
    [ -p "$f" ] || mkfifo "$f"
done

iverilog -g2012 -s tb_clock -o clock.vvp \
    if_bundles.sv bcd_alu.sv seg7_enc.sv clock_core.sv tb_clock.sv

echo "sim: жду команды из cmd.fifo (Ctrl+C — выход)"
exec vvp clock.vvp +CMD=cmd.fifo +DISP=disp.fifo
