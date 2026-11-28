#!/usr/bin/env bash
# Пульт в foreground. Запускать из любого каталога.
# PERIOD=0.2 ./run_panel.sh — ускорить такт.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
COMMON="$(cd "$HERE/.." && pwd)"

for f in cmd.fifo disp.fifo; do
    [ -p "$COMMON/$f" ] || mkfifo "$COMMON/$f"
done

# panel.py самодостаточен: PEP 723 + shebang через uv run --script.
# Без uv остаётся обычный python3.
if command -v uv >/dev/null 2>&1; then
    exec "$HERE/panel.py" --cmd "$COMMON/cmd.fifo" --disp "$COMMON/disp.fifo" \
         --period "${PERIOD:-1.0}"
else
    exec python3 "$HERE/panel.py" --cmd "$COMMON/cmd.fifo" --disp "$COMMON/disp.fifo" \
         --period "${PERIOD:-1.0}"
fi
