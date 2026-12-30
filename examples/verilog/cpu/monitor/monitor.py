#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""Монитор ПУСК: заготовка REPL поверх двух named pipe.

cmd.fifo  -> vvp / Vcpu   (команды)
evt.fifo  <- vvp / Vcpu   (события и ответы)

Реализованы только работа с FIFO (ensure_fifo, Link) и утилиты
(parse_hex, HELP). Протокол, движок, ECALL и публичный API — TODO
по ../MONITOR.md.
"""

from __future__ import annotations

import os
import stat

QUANTUM = 10_000


# ---------------------------------------------------------------------------
# FIFO — пример работы с named pipe (готово)
# ---------------------------------------------------------------------------
def ensure_fifo(path: str) -> None:
    if not os.path.exists(path):
        os.mkfifo(path)
    elif not stat.S_ISFIFO(os.stat(path).st_mode):
        raise RuntimeError(f"{path}: существует и это не FIFO")


class Link:
    """Один писатель в cmd.fifo, один читатель evt.fifo.

    O_RDWR на обоих концах: иначе readline() ловит EOF между сообщениями,
    потому что симулятор открывает evt.fifo на запись заново для каждой
    строки и закрывает его.
    """

    def __init__(self, cmd_path: str, evt_path: str) -> None:
        ensure_fifo(cmd_path)
        ensure_fifo(evt_path)
        self.cmd_fd = os.open(cmd_path, os.O_RDWR)
        self.cmd = os.fdopen(self.cmd_fd, "w", buffering=1, encoding="ascii")
        self.evt_fd = os.open(evt_path, os.O_RDWR)
        self.evt = os.fdopen(self.evt_fd, "r", buffering=1, encoding="ascii")

    def send(self, line: str) -> None:
        self.cmd.write(line + "\n")
        self.cmd.flush()

    def recv(self) -> str:
        line = self.evt.readline()
        if not line:
            raise EOFError("симулятор закрыл evt.fifo")
        return line.strip()

    def close(self) -> None:
        for f in (self.cmd, self.evt):
            try:
                f.close()
            except OSError:
                pass


# ---------------------------------------------------------------------------
# Публичный API монитора (TODO: MONITOR.md разд. 5–6)
# ---------------------------------------------------------------------------
class Monitor:
    def __init__(self, cmd_path: str, evt_path: str) -> None:
        raise NotImplementedError("TODO: подключиться к FIFO и дождаться READY")

    def run(self, max_instr: int | None = None) -> None:
        raise NotImplementedError("TODO: кванты RUN, Ctrl+C — останов")

    def halt(self) -> None:
        raise NotImplementedError("TODO: останов на границе инструкции")

    def step(self, n: int = 1) -> int:
        raise NotImplementedError("TODO: STEP, вернуть PC")

    def reset(self) -> int:
        raise NotImplementedError("TODO: RESET")

    def reg(self, n: int) -> int:
        raise NotImplementedError("TODO: REGREAD")

    def set_reg(self, n: int, v: int) -> None:
        raise NotImplementedError("TODO: REGWRITE")

    def regs(self) -> None:
        raise NotImplementedError("TODO: таблица r0..rF")

    def mem(self, addr: int) -> int:
        raise NotImplementedError("TODO: MEMREAD")

    def set_mem(self, addr: int, v: int) -> None:
        raise NotImplementedError("TODO: MEMWRITE")

    def mem8(self, addr: int) -> int:
        raise NotImplementedError("TODO: MEMREADB")

    def set_mem8(self, addr: int, v: int) -> None:
        raise NotImplementedError("TODO: MEMWRITEB")

    def dump(self, addr: int = 0, n: int = 16) -> None:
        raise NotImplementedError("TODO: hex + ASCII, по 8 слов в строке")

    def load(self, path: str) -> int:
        raise NotImplementedError("TODO: загрузить parse_hex(path) через MEMWRITE")

    def save(self, path: str, addr: int = 0, n: int = 16) -> None:
        raise NotImplementedError("TODO: прочитать слова и записать файл")

    def feed(self, s: str) -> None:
        raise NotImplementedError("TODO: буфер символов для getchar")

    def status(self) -> None:
        raise NotImplementedError("TODO: режим, PC, причина останова")

    def help(self) -> None:
        raise NotImplementedError("TODO: напечатать HELP")

    def close(self) -> None:
        raise NotImplementedError("TODO: QUIT и закрыть FIFO")

    def quit(self) -> None:
        raise NotImplementedError("TODO: close() и выход")


# ---------------------------------------------------------------------------
# Утилиты (готово)
# ---------------------------------------------------------------------------
def parse_hex(path: str) -> list[tuple[int, int]]:
    words: list[tuple[int, int]] = []
    addr = 0
    with open(path, "r", encoding="ascii") as f:
        for raw in f:
            line = raw.split("#", 1)[0].split(";", 1)[0].strip()
            if not line:
                continue
            for tok in line.split():
                if tok.startswith("@"):
                    addr = int(tok[1:], 16) & 0xFFFF
                else:
                    words.append((addr, int(tok, 16) & 0xFFFF))
                    addr = (addr + 2) & 0xFFFF
    return words


HELP = """\
run(max_instr=None)   выполнять до EXIT/TRAP или лимита (Ctrl+C — останов)
halt()                остановить на границе инструкции
step(n=1)             выполнить n инструкций, вернуть PC
reset()               сброс, PC=0
reg(n), set_reg(n,v)  регистр rN
regs()                таблица r0..rF
mem(a), set_mem(a,v)  слово памяти
mem8(a), set_mem8(a,v) байт памяти
dump(a, n=16)         hex + ASCII
load(path), save(path, a, n)
feed("...")           символы для getchar
status()              режим, PC, причина останова
quit()                завершить симулятор и выйти
"""


def main() -> None:
    raise NotImplementedError("TODO: argparse (--cmd/--evt) + REPL (code.interact)")


if __name__ == "__main__":
    main()
