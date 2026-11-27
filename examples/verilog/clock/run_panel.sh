#!/usr/bin/env bash
# Терминал 2: пульт в foreground. PERIOD=0.2 ./run_panel.sh — ускорить такт.
set -euo pipefail
cd "$(dirname "$0")"

for f in cmd.fifo disp.fifo; do
    [ -p "$f" ] || mkfifo "$f"
done

# panel.py самодостаточен: PEP 723 + shebang через uv run --script.
# Без uv остаётся обычный python3.
if command -v uv >/dev/null 2>&1; then
    exec ./panel.py --cmd cmd.fifo --disp disp.fifo --period "${PERIOD:-1.0}"
else
    exec python3 panel.py --cmd cmd.fifo --disp disp.fifo --period "${PERIOD:-1.0}"
fi
