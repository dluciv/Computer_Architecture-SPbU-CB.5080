# BCD-часы: Icarus и Verilator на одном контроллере

Демо: синтезируемый контроллер часов `HH:MM:SS`, тактовый генератор и «железный
пульт» в testbench, связь с настоящим пультом на Python через два named pipe.
Один и тот же контроллер собирается двумя симуляторами — Icarus и Verilator;
между каталогами можно сделать `diff` и увидеть разницу диалектов. Сигнал
будильника сознательно не сделан — это практика для студентов.

```
[panel.py: curses] --cmd.fifo--> [vvp / Vclock] --disp.fifo--> [panel.py]
                                  clock_core (синтезируемо)
                                  bcd_alu x6, seg7_enc x6
```

## Раскладка

```
clock/
  README.md  .gitignore
  cmd.fifo  disp.fifo        # создаются скриптами
  face/      panel.py, run_panel.sh
  icarus/    *.sv, run_sim.sh, selftest.py
  verilator/ *.sv, run_sim.sh, selftest.py
```

Пульт и схема разнесены, но общаются через FIFO в каталоге `clock/`.

## Запуск

Два терминала, оба процесса в foreground (порядок запуска не важен):

```bash
# терминал 1
./icarus/run_sim.sh

# терминал 2
./face/run_panel.sh                  # такт 1 раз в секунду
PERIOD=0.2 ./face/run_panel.sh       # ускоренно, для проверки

python3 icarus/selftest.py           # без curses: часы и 23:59:59 -> 00:00:00
python3 verilator/selftest.py        # то же, но под Verilator

# вместо терминала 1 можно запустить Verilator:
./verilator/run_sim.sh
```

Каждый скрипт создаст `cmd.fifo` и `disp.fifo` в `clock/`, если их ещё нет.
Скрипты можно вызывать из любого каталога — пути они считают сами.

`face/panel.py` самодостаточен: PEP 723 + shebang
`#!/usr/bin/env -S uv run --script`. `uv` подберёт Python и поставит
`windows-curses` на Windows; без `uv` `run_panel.sh` откатится на `python3`.

Клавиши в пульте: `q` выход, `r` сброс, `h` час +1, `m` минута +1,
`p` вкл/выкл автотакта, `пробел` одиночный такт, `?` помощь.

Сборка Icarus вручную (из `clock/icarus/`):

```bash
iverilog -g2012 -s tb_clock -o clock.vvp \
    if_bundles.sv bcd_alu.sv seg7_enc.sv clock_core.sv tb_clock.sv
vvp clock.vvp +CMD=../cmd.fifo +DISP=../disp.fifo
```

Сборка Verilator вручную (из `clock/verilator/`):

```bash
verilator --binary --timing -Wno-fatal -Wno-TIMESCALEMOD --top tb_clock -o Vclock \
    interface.sv bcd_alu.sv seg7_enc.sv clock_core.sv tb_clock.sv
./obj_dir/Vclock +CMD=../cmd.fifo +DISP=../disp.fifo
```

## Протокол

`cmd.fifo`, строки от пульта к симулятору:

| строка | действие |
| ------ | -------- |
| `T` | COUNT — один ход времени |
| `R` | RESET — 00:00:00 |
| `H` | HOUR — час +1 |
| `M` | MIN — минута +1 |
| `Q` | завершить симуляцию |

`disp.fifo`, кадр от симулятора к пульту:

```
S <h10> <h1> <m10> <m1> <s10> <s1>
```

Шесть Two-hex масок сегментов. Битовая раскладка: `seg[0]=a, 1=b, 2=c, 3=d,
4=e, 5=f, 6=g`, `1` = сегмент зажжён. Пульт рисует каждую цифру как 5×5
ASCII-глиф и ставит `:` между HH/MM/SS.

## Файлы

| файл | что это |
| ---- | ------- |
| `face/panel.py` | curses-пульт и клавиатура |
| `face/run_panel.sh` | терминал 2: `panel.py` в foreground |
| `icarus/if_bundles.sv` | `typedef struct packed`: пучки вместо interface-портов |
| `verilator/interface.sv` | те же пучки как настоящий `interface` + `modport` |
| `*/bcd_alu.sv` | BCD-сумматор с коррекцией `+6`, тип `bcd_with_carry` |
| `*/seg7_enc.sv` | дешифратор BCD → 7 сегментов |
| `*/clock_core.sv` | контроллер: 6 разрядов, модули 60/24, `cmd` |
| `*/tb_clock.sv` | FIFO, тактирование, кадры; вне синтезируемой части |
| `icarus/run_sim.sh` | терминал 1: Icarus + `vvp` в foreground |
| `verilator/run_sim.sh` | терминал 1: Verilator в foreground |
| `*/selftest.py` | headless-проверка через те же FIFO |

У `bcd_alu` одно поле `carry` на все три порта: на входе `a.carry` — перенос
из младшего разряда, `b.carry` привязан к нулю, на выходе `y.carry` — перенос
в старший разряд. В версии Verilator те же порты объявлены через `modport`,
поэтому обращение к ним идёт как `bus.a`, `bus.y`.

## Сравнение диалектов

```bash
diff -ru --exclude=obj_dir --exclude='clock.vvp' clock/icarus clock/verilator
```

Главное отличие — `interface.sv` против `if_bundles.sv`: Icarus 13 умеет
объявлять `interface`, но не принимает его как порт модуля, поэтому там
`struct packed`. Verilator 5.054 поддерживает interface-порты и modport
полностью, поэтому `bcd_if` и `seg7_if` — настоящие интерфейсы, а модули
подключаются через `bcd_if.add p`, `seg7_if.enc p` и т.п. Для комбинационной
логики в V-версии используется `always_comb`, для регистров — `always_ff`.
Остальной код сохранён максимально похожим: отличаются только объявления
портов, пути FIFO и команда сборки.

## Синтезируемость

Контроллер (`clock_core.sv`, `bcd_alu.sv`, `seg7_enc.sv`) в обеих версиях:
один тактовый домен, один `clk`, синхронный сброс кодом `cmd`, никаких
`#`-задержек, `$display`, `$fopen` и работы с FIFO. Регистры не
инициализируются при объявлении (пульт шлёт `R` сразу после старта). Все
`always_comb` присваивают выходы во всех ветвях — защёлок не получается.
Интерфейсы и `struct packed` современные синтезаторы понимают; для старого
инструмента их легко развернуть в отдельные порты.

В реальном железе `cmd` должен приходить с **синхронизированного** дешифратора
кнопок (два триггера на входе) — в демо эту роль выполняет пульт через FIFO.

## Особенности Icarus 13, которые здесь учтены

- `interface` объявляется, но не принимается как порт модуля; modport тоже не
  компилируется. Поэтому «интерфейсы» сделаны как `struct packed`.
- `$system` в рантайме не зарегистрирован — реальное время задаёт пульт, а не
  `sleep` внутри Verilog.
- `$fopen(path, "r+")` открывает FIFO без ожидания писателя, но это поток
  только для чтения; `"w+"` создаёт файл, но `$fdisplay` его не пишет.
- `$fflush(fd)` не выталкивает строку в FIFO. Кадр пишется в свежеоткрытый
  файл и закрывается `$fclose` — этого достаточно.
- `$fgets` на пустом FIFO блокируется. Это нормально: команды читаются в
  отдельном `initial`, а кадр формируется прямо в задаче `step()`, чтобы не
  зависеть от порядка запуска `initial`-процессов в `vvp`.

## Что доделать студентам

1. Ввести регистр уставки будильника и компаратор с текущим временем.
2. Добавить выход `buzzer` в кадр (например, восьмой токен `B 0/1`) и пищать
   в `panel.py` через `print("\a", end="", flush=True)`.
3. Кнопки уставки будильника: новые коды `cmd` и их обработка в `clock_core`.
4. Синхронизаторы кнопок (2 FF) на входе `cmd`, если модель доходит до железа.
