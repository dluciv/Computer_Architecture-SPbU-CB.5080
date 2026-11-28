#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = [
#   "windows-curses; sys_platform == 'win32'",
# ]
# ///
"""Пульт часов: curses + два named pipe

cmd.fifo  ->  vvp / Vclock (команды T/R/H/M/Q)
disp.fifo <-  vvp / Vclock ("S <6 hex-масок сегментов>")

curses_portable: stdlib на Unix, пакет windows-curses на Windows.
"""

import argparse
import curses
import os
import sys
import time

# seg[0]=a, 1=b, 2=c, 3=d, 4=e, 5=f, 6=g
SEG_ORDER = "abcdefg"


def glyph(mask):
    """Одна цифра 5x5 символов по маске сегментов."""
    lit = {name: bool(mask & (1 << i)) for i, name in enumerate(SEG_ORDER)}
    a, b, c, d = (lit[x] for x in ("a", "b", "c", "d"))
    e, f, g = (lit[x] for x in ("e", "f", "g"))
    return [
        " " + ("---" if a else "   ") + " ",
        ("|" if f else " ") + "   " + ("|" if b else " "),
        " " + ("---" if g else "   ") + " ",
        ("|" if e else " ") + "   " + ("|" if c else " "),
        " " + ("---" if d else "   ") + " ",
    ]


def draw(stdscr, masks, auto, period, help_on):
    height, width = stdscr.getmaxyx()

    def put(y, x, text):
        if 0 <= y < height and 0 <= x < width:
            try:
                stdscr.addnstr(y, x, text, width - x - 1)
            except curses.error:
                pass

    stdscr.clear()
    put(0, 1, "BCD CLOCK  -  Icarus / Verilator + named pipes")

    digits = [glyph(m) for m in masks]
    for row in range(5):
        line = ""
        for i in range(6):
            if i in (2, 4):                      # разделители HH:MM:SS
                line += (":" if row in (1, 3) else " ") + " "
            line += digits[i][row] + " "
        put(2 + row, 2, line)

    state = "auto tick: %s  period: %.2fs" % ("ON " if auto else "OFF", period)
    keys = "q quit | r reset | h hour+ | m min+ | p auto | space step | ? help"
    put(8, 1, state + "   " + keys)

    if help_on:
        put(10, 1, "T=count  R=reset  H=hour+  M=min+  Q=quit (protocol over cmd.fifo)")
        put(11, 1, "Frame: S <seg_h10> ... <seg_s1> in hex, bits = gfedcba")
    stdscr.refresh()


def run(stdscr, args):
    stdscr.nodelay(True)
    stdscr.timeout(0)
    try:
        curses.curs_set(0)
    except curses.error:
        pass

    cmd_fd = os.open(args.cmd, os.O_WRONLY)              # ждёт reader (vvp)
    # O_RDWR, чтобы не ловить EOF, когда vvp закрывает кадр после записи.
    disp_fd = os.open(args.disp, os.O_RDWR | os.O_NONBLOCK)

    def send(cmd):
        os.write(cmd_fd, (cmd + "\n").encode("ascii"))

    masks = [0] * 6
    buffer = ""
    auto = not args.no_auto
    period = args.period
    next_tick = time.monotonic() + period
    help_on = False
    dirty = True

    send("R")  # сбросить X-состояние регистров DUT

    try:
        while True:
            now = time.monotonic()
            if auto and now >= next_tick:
                send("T")
                next_tick = now + period

            ch = stdscr.getch()
            if ch != -1:
                key = chr(ch).lower()
                if key == "q":
                    send("Q")
                    break
                elif key == "r":
                    send("R")
                elif key == "h":
                    send("H")
                elif key == "m":
                    send("M")
                elif key == "p":
                    auto = not auto
                    next_tick = now + period
                    dirty = True
                elif ch == ord(" "):
                    send("T")
                elif key == "?":
                    help_on = not help_on
                    dirty = True

            try:
                data = os.read(disp_fd, 65536)
            except BlockingIOError:
                data = b""

            if data:
                buffer += data.decode("ascii", "replace")
                while "\n" in buffer:
                    line, buffer = buffer.split("\n", 1)
                    parts = line.split()
                    if len(parts) >= 7 and parts[0] == "S":
                        try:
                            frame = [int(x, 16) for x in parts[1:7]]
                        except ValueError:
                            continue
                        if frame != masks:
                            masks = frame
                            dirty = True

            if dirty:
                draw(stdscr, masks, auto, period, help_on)
                dirty = False

            time.sleep(0.02)
    finally:
        os.close(cmd_fd)
        os.close(disp_fd)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cmd", default="cmd.fifo")
    parser.add_argument("--disp", default="disp.fifo")
    parser.add_argument("--period", type=float, default=1.0,
                        help="период автоматического такта, секунды")
    parser.add_argument("--no-auto", action="store_true",
                        help="не тикать автоматически, только по пробелу")
    args = parser.parse_args()

    try:
        curses.wrapper(lambda stdscr: run(stdscr, args))
    except FileNotFoundError as exc:
        print("panel: нет FIFO (%s). Запустите run.sh или создайте их." % exc,
              file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
