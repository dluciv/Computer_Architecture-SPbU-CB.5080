# Реализация ПУСК: трёхтактный FSM

Документ описывает микроархитектуру. ISA и кодировки — в `README.md`;
при расхождении приоритет у `README.md`.

Цели:

- три такта на обычную инструкцию: `FETCH -> EXEC -> WB`;
- синтезируемый SystemVerilog, совместимый с Icarus Verilog (`-g2012`) и
  Verilator;
- один тактовый домен, синхронный сброс, синхронная память;
- ECALL пока вынесен за пределы CPU в отдельный модуль/тестбенч.

## Структура модулей

```
top
├── cpu     — FSM, декодер, regfile, ALU, выборка
├── ram     — 32768 x 16, синхронная
├── mmio    — 8 внешних 16-битных портов
└── ecall   — системные вызовы (вне CPU)
```

CPU не знает, что такое `putchar` или `puts`; он только выставляет
`ecall_*` и ждёт `ecall_done`.

## 1. Такты и состояния

| Такт | Состояние | Что происходит |
|----|----|----|
| 1 | `ST_FETCH` | `cpu_mem_addr = PC`, `cpu_mem_re = 1`; в конце такта `PC_inst <= PC`, `PC <= PC + 2` |
| 2 | `ST_EXEC` | `instr = ram_rdata`; декодирование, чтение регистров, ALU, вычисление адреса/перехода; для load — `cpu_mem_re = 1`, для store — `cpu_mem_we = 1` |
| 3 | `ST_WB` | запись в регистровый файл, обновление `PC`; для load данные уже в `ram_rdata`/`mmio_rdata` |

Память синхронная, с задержкой чтения один такт:

- адрес выдан в `FETCH` → инструкция доступна в `EXEC`;
- адрес выдан в `EXEC` (load) → данные доступны в `WB`.

Важно: в `EXEC` инструкция читается из `ram_rdata`. Нельзя
мультиплексировать `ram_rdata` на MMIO во время `EXEC`, иначе
декодирование сломается. Поэтому:

- `instr = ram_rdata` в `EXEC`;
- в `WB` данные load выбираются как
  `mmio_sel_W ? mmio_rdata : ram_rdata`, где `mmio_sel_W` защёлкнут в
  `EXEC`.

`ECALL` добавляет состояние ожидания `ST_ECALL`, поэтому обычная
инструкция — 3 такта, `ecalli` — минимум 4 такта (плюс ожидание, если
блок ECALL не успел за такт).

### Защёлкивание результатов `EXEC`

Комбинационная логика `EXEC` зависит от `ram_rdata` (это инструкция). В
конце `EXEC` память может обновить `rdata` (для load/store), поэтому все
результаты декодирования надо защёлкнуть на переходе `EXEC -> WB`:

- `reg_we_W`, `waddr_W`, `wb_sel_W`;
- `wdata_W` (ALU/imm/PC), `mmio_sel_W`, `addr0_W`;
- `pc_we_W`, `pc_target_W`;
- `ecall_num_W`, `ecall_arg_W`, `ecall_ret_W`, `ecall_ret_we_W`,
  `halt_W`.

В `WB` используются только `*_W`; на `ram_rdata` в `WB` опирается только
выбор данных load. Это не даёт `EXEC`-логике «поплыть» в конце такта и
заранее задаёт форму будущих pipeline-регистров.

## 2. Регистровый файл

16 регистров по 16 бит, `r0` — жёсткий ноль.

- 2 порта чтения для обычного datapath: `rs1`, `rs2`.
- 1 порт записи: `we`, `waddr`, `wdata`.
- Дополнительно — прямые выходы `r4..r7` для ECALL (`arg0..arg3`).
- Запись в `r0` игнорируется; чтение `r0` — ноль.
- Запись происходит в `WB`, чтение — в `EXEC`; bypass не нужен.
- Сброс: `r3 = FFFE`, остальные регистры — 0. `r1 = 1` и `rF = FFFF`
  выставляет стартовый код, как сказано в README.

``` systemverilog
module regfile (
    input  logic        clk,
    input  logic        rst,
    input  logic [3:0]  rs1,
    input  logic [3:0]  rs2,
    output logic [15:0] rd1,
    output logic [15:0] rd2,
    input  logic        we,
    input  logic [3:0]  waddr,
    input  logic [15:0] wdata,
    output logic [15:0] arg0,  // r4
    output logic [15:0] arg1,  // r5
    output logic [15:0] arg2,  // r6
    output logic [15:0] arg3   // r7
);
```

`rd1`, `rd2` — комбинационные мультиплексоры; `arg0..3` можно сделать
прямыми тапами массива регистров.

## 3. Память и MMIO

Адресное пространство — 64 КиБ, байтовое, Little-Endian.

| Диапазон        | Назначение                            |
|-----------------|---------------------------------------|
| `0x0000–0x7FFF` | RAM: код и данные                     |
| `0x8000–0x800F` | MMIO: 8 внешних 16-битных портов      |
| `0x8010–0xFFFD` | RAM: стек и данные                    |
| `0xFFFE–0xFFFF` | начальная вершина стека (`SP = FFFE`) |

RAM физически можно держать 64 КиБ; окно MMIO перекрывает
`0x8000–0x800F` и имеет приоритет. MMIO — только word-доступ
(`lw`/`sw`). `lb`/`lbu`/`sb` по MMIO и выборка инструкции из MMIO —
trap.

### RAM

``` systemverilog
module ram (
    input  logic        clk,
    input  logic [15:0] addr,
    input  logic [15:0] wdata,
    input  logic        we,
    input  logic [1:0]  be,     // 11: word, 01: low byte, 10: high byte
    input  logic        re,
    output logic [15:0] rdata
);
```

- 32768 слов по 16 бит (64 КиБ).
- Чтение: `if (re) rdata <= mem[addr[15:1]];` (`addr[0]` не влияет).
- Запись: `be[0]` — младший байт (`mem[..][7:0] <= wdata[7:0]`), `be[1]`
  — старший (`mem[..][15:8] <= wdata[15:8]`).
- `lw`/`sw`: `be = 2'b11`; адрес должен быть чётным, иначе trap.
- `lb`/`lbu` читают слово по `addr & ~1`; байт выбирает CPU по
  защёлкнутому `addr0_W`.
- `sb`: `addr[0]=0` → `be=2'b01`, `wdata={8'b0, rs[7:0]}`; `addr[0]=1` →
  `be=2'b10`, `wdata={rs[7:0], 8'b0}`.
- Инициализация: `$readmemh` под `ifdef SIMULATION`; для FPGA —
  `.mif`/`.coe` или загрузчик.

### MMIO

``` systemverilog
module mmio (
    input  logic        clk,
    input  logic [2:0]  idx,       // addr[3:1]
    input  logic [15:0] wdata,
    input  logic        we,
    input  logic        re,
    output logic [15:0] rdata,
    output logic [2:0]  ext_idx,
    output logic [15:0] ext_wdata,
    output logic        ext_we,
    output logic        ext_re,
    input  logic [15:0] ext_rdata
);
```

- `rdata <= ext_rdata` по `re`; задержка один такт, как у RAM.
- Внешние порты обязаны выдавать `ext_rdata` комбинационно в такте
  `ext_re`.
- `idx`/`ext_idx` — номер порта `0..7`.

### Подключение памяти

- `is_mmio(addr) = (addr[15:4] == 12'h800)`.
- Для fetch: если `is_mmio(PC)` — trap.
- Для `lw`/`sw`: если `is_mmio(eff)` — обращение к MMIO, иначе к RAM.
- Для `lb`/`lbu`/`sb`: если `is_mmio(eff)` — trap.
- RAM и MMIO — отдельные slave-порты; top-level декодирует `cpu_mem_*`:
  - `hit_mmio = is_mmio(cpu_mem_addr)`;
  - `ram_re = cpu_mem_re & ~hit_mmio`,
    `ram_we = cpu_mem_we & ~hit_mmio`;
  - `mmio_re = cpu_mem_re & hit_mmio`,
    `mmio_we = cpu_mem_we & hit_mmio`;
  - при `hit_mmio` адрес RAM можно не подавать.
- RAM и MMIO имеют отдельные `rdata`; выбор для load — в `WB` по
  защёлкнутому `mmio_sel_W`.

### Datapath и мультиплексоры

Один ALU, два порта чтения регистрового файла, один порт памяти.

| Мультиплексор | Варианты |
|----|----|
| `alu_a_sel` | `A_RS1` — обычные R-операции и `addi`/`slli`/`sltu`; `A_RS2` — `srl`/`sra` |
| `alu_b_sel` | `B_RS2`; `B_IMM8_SEXT`; `B_IMM4_SHIFT` = `sext4(imm4)<<1`; `B_SHAMT` = `f2`; `B_CONST1` |
| `waddr_sel` | `rd` (R/U8/I4); `f1` (escape); `r2` (`jal`) |
| `mem_addr_sel` | `PC` (fetch); `EFF` = `rP + offset`; `F2` (escape-адрес) |
| `mem_wdata_sel` | `RS2` (`sw`); `BYTE_LOW`/`BYTE_HIGH` (`sb`) |
| `wb_sel` | см. раздел 5 |

Адреса портов чтения зависят от инструкции — это тоже мультиплексоры:

| Инструкция           | Порт A             | Порт B          | Запись |
|----------------------|--------------------|-----------------|--------|
| R-арифметика, `slt`  | `7:4`              | `3:0`           | `11:8` |
| `addi`               | `11:8`             | —               | `11:8` |
| `lui`                | —                  | —               | `11:8` |
| `lw`                 | `7:4` (`rP`)       | —               | `11:8` |
| `sw`                 | `7:4` (`rP`, база) | `11:8` (данные) | —      |
| `beq`/`bne`/`blt`    | `11:8`             | `7:4`           | —      |
| `srl`/`sra`          | `3:0` (`rs`)       | —               | `7:4`  |
| `lb`/`lbu`           | `3:0` (`rP`)       | —               | `7:4`  |
| `sb`                 | `3:0` (`rP`, база) | `7:4` (данные)  | —      |
| `jalr`               | `3:0` (`rP`)       | —               | `7:4`  |
| `lpc`                | —                  | —               | `7:4`  |
| `slli`/`srli`/`srai` | `7:4`              | —               | `7:4`  |
| `sltu`               | `7:4`              | `3:0`           | `7:4`  |

`EFF` для `lw`/`sw` = `rP + (sext4(imm4) << 1)`; для `lb`/`lbu`/`sb`
адрес берётся из `rP` без смещения.

### ECALL и порт памяти

В состоянии `ST_ECALL` CPU отдаёт порт RAM блоку ECALL:

``` systemverilog
// CPU -> top
logic        ecall_mem_grant;
logic [15:0] ecall_mem_addr;
logic        ecall_mem_re;
// top -> ECALL
logic [15:0] ecall_mem_rdata;   // = ram_rdata
```

Top-level мультиплексор (только RAM; MMIO блоку ECALL недоступен):

``` systemverilog
logic [15:0] ram_addr;
logic        ram_re, ram_we;

assign ram_addr = ecall_mem_grant ? ecall_mem_addr : cpu_mem_addr;
assign ram_re   = ecall_mem_grant ? ecall_mem_re   : (cpu_mem_re & ~hit_mmio);
assign ram_we   = ecall_mem_grant ? 1'b0           : (cpu_mem_we & ~hit_mmio);
assign mmio_re  = cpu_mem_re & hit_mmio;
assign mmio_we  = cpu_mem_we & hit_mmio;
assign ecall_mem_rdata = ram_rdata;
```

ECALL только читает память; записывать через этот порт нельзя.

## 4. Блок выборки инструкций

Регистры:

- `PC` — адрес следующей инструкции;
- `PC_inst` — адрес текущей инструкции (защёлкивается в `FETCH`).

`FETCH`:

```
cpu_mem_addr = PC
cpu_mem_re   = 1
PC_inst <= PC
PC      <= PC + 2
```

`EXEC`:

- `instr = ram_rdata` — инструкция уже доступна;
- `target = PC_inst + (off(imm) << 1)` для `j`, `jal`, `beq`, `bne`,
  `blt`, где `off(x) = sext(x) + (x ≥ 0 ? 1 : 0)`;
- `lpc rd` → `rd = PC_inst`;
- `jal`/`jalr` → link `r2`/`rd = PC` (адрес следующей инструкции);
- `jalr` → target из регистра; нечётный target — trap.
- `jr rP` — псевдо `jalr r0, rP`, отдельной логики не требует.

`WB`:

- если `pc_we`, то `PC <= target`;
- иначе `PC` уже указывает на следующую инструкцию.

Выборка из MMIO — trap. Адреса инструкций всегда чётные.

## 5. Управляющее устройство

Состояния (для совместимости с Icarus — `localparam`, не `enum`):

``` systemverilog
localparam logic [2:0]
    ST_FETCH = 3'd0,
    ST_EXEC  = 3'd1,
    ST_WB    = 3'd2,
    ST_ECALL = 3'd3,
    ST_TRAP  = 3'd4,
    ST_HALT  = 3'd5;
```

| Состояние | Действие | Переход |
|----|----|----|
| `ST_FETCH` | выдать `PC` в память | `ST_EXEC`; `ST_TRAP`, если `is_mmio(PC)` |
| `ST_EXEC` | декодировать, выполнить ALU, выставить память | `ST_ECALL` для `ecalli`, `ST_TRAP` при ошибке, иначе `ST_WB` |
| `ST_WB` | записать регистр, обновить `PC` | `ST_FETCH` или `ST_HALT` |
| `ST_ECALL` | ждать `ecall_done`, держать `ecall_mem_grant` | `ST_WB` |
| `ST_TRAP` | зафиксировать `trap`, ждать внешнего сброса | — |
| `ST_HALT` | останов | — |

### Поля инструкции

| Формат | Поля                                                             |
|--------|------------------------------------------------------------------|
| R      | `rd=11:8`, `rs1=7:4`, `rs2=3:0`                                  |
| U8     | `rd=11:8`, `imm8=7:0`                                            |
| I4     | `a=11:8`, `rP=7:4`, `imm4=3:0` (`a` = `rd` у `lw`, `rs2` у `sw`) |
| B      | `rs1=11:8`, `rs2=7:4`, `imm4=3:0`                                |
| J      | `imm12=11:0`                                                     |
| X      | `subop=11:8`, `f1=7:4`, `f2=3:0`                                 |

### Управляющие сигналы

- `reg_we`, `waddr_sel`, `wb_sel`;
- `alu_op`, `alu_a_sel`, `alu_b_sel`;
- `mem_re`, `mem_we`, `mem_be`, `mem_addr_sel`, `mem_wdata_sel`;
- `pc_we`, `pc_sel`;
- `ecall_req`, `ecall_num`;
- `trap`, `trap_code`.

`wb_sel`: `WB_ALU`, `WB_MEM`, `WB_BYTE_SEXT`, `WB_BYTE_ZEXT`, `WB_IMM`,
`WB_PC_INST`, `WB_PC_NEXT`, `WB_ECALL`.

### Группы инструкций

| Инструкции | Управление |
|----|----|
| `add/sub/and/or/xor/slt` | `reg_we`, `waddr=rd`, `alu` над `rs1`,`rs2` |
| `lui` | `reg_we`, `waddr=rd`, `WB_IMM = imm8<<8` |
| `addi` | `reg_we`, `waddr=rd`, ALU add: `rd + sext8(imm8)` |
| `j` | `pc_we`, `pc=target` |
| `beq/bne/blt` | `pc_we=take`, `pc=target` |
| `lw` | `reg_we`, `waddr=rd`, `mem_re`, `addr=eff`, `WB_MEM` |
| `sw` | `mem_we`, `be=2'b11`, `addr=eff`, `wdata=a` (поле `rs2`) |
| `jal` | `reg_we`, `waddr=r2`, `WB_PC_NEXT`, `pc_we`, `pc=target` |
| `srl/sra` | `reg_we`, `waddr=f1`, ALU shift: `f2 >> 1` |
| `lb/lbu` | `reg_we`, `waddr=f1`, `mem_re`, `addr=f2`, `WB_BYTE_SEXT/ZEXT` |
| `sb` | `mem_we`, `be` по `addr[0]` (значение `f2`), `addr=f2`, `wdata=BYTE_LOW/HIGH(f1)` |
| `jalr` | `reg_we`, `waddr=f1`, `WB_PC_NEXT`, `pc_we`, `pc=f2` |
| `lpc` | `reg_we`, `waddr=f1`, `WB_PC_INST` |
| `slli/srli/srai` | `reg_we`, `waddr=f1`, ALU shift: `f1` на `f2` |
| `sltu` | `reg_we`, `waddr=f1`, ALU `sltu`: `f1 < f2` |
| `ecalli` | `ecall_req`, `ecall_num=instr[7:0]` |

`ret` и `jr` — псевдоинструкции (`jalr r0, r2` и `jalr r0, rP`), отдельных строк в декодере не требуют.

### ALU и расширения

Операции ALU: `ADD`, `SUB`, `AND`, `OR`, `XOR`, `SLT`, `SLTU`, `SLL`,
`SRL`, `SRA`, `PASS_A`, `PASS_B`.

- `sext4`, `sext8`, `sext12` — знаковое расширение.
- `eff = rP + (sext4(imm4) << 1)` для `lw/sw`.
- `off(x) = sext(x) + (x ≥ 0 ? 1 : 0)`; `target = PC_inst + (off(imm) << 1)`.
- `slt` — знаковое, `sltu` — беззнаковое.
- `add`/`sub` — арифметика по модулю 2^16.
- `lui` и `lpc` можно не гонять через ALU, а подать прямо в `WB`.

### Trap

`trap_code`:

- `0` — неизвестный opcode/subop;
- `1` — нечётный адрес `lw/sw`;
- `2` — байтовый доступ к MMIO;
- `3` — выборка инструкции из MMIO;
- `4` — нечётный адрес `jalr`;
- `5` — ошибка ECALL.

При trap: `state <= ST_TRAP`, `trap=1`, сохранить `PC_inst` для отладки.
В такте, где обнаружен trap, память не трогается (`re=we=0`) — иначе
нечётный `sw` успел бы записать слово.

## 6. Блок ECALL

CPU не содержит реализацию системных вызовов — только интерфейс. Блок
ECALL реализуется отдельным модулем (в тестбенче или позже UART-модулем
для FPGA).

``` systemverilog
// CPU -> ECALL
logic        ecall_req;
logic [7:0]  ecall_num;
logic [15:0] ecall_arg0, ecall_arg1, ecall_arg2, ecall_arg3; // r4..r7

// ECALL -> CPU
logic        ecall_done;   // импульс: результат готов
logic        ecall_ret_we;
logic [15:0] ecall_ret;
logic        halt;
```

Handshake:

- в `ST_EXEC` CPU на один такт выставляет `ecall_req`, `ecall_num`,
  `arg0..3`, затем уходит в `ST_ECALL`;
- в `ST_ECALL` держит `ecall_mem_grant=1` и ждёт `ecall_done`; блок
  ECALL сам защёлкивает запрос;
- по `ecall_done` CPU защёлкивает `ecall_ret`, `ecall_ret_we`, `halt` и
  переходит в `ST_WB`;
- в `ST_WB` при `ecall_ret_we` пишет `r4 <= ecall_ret` (через
  `wb_sel=WB_ECALL`, `waddr_W=r4`);
- при `halt_W` переходит в `ST_HALT` (после `ST_WB`).

Функции:

| `ecall_num` | Функция   | Аргументы           | Результат                       |
|-------------|-----------|---------------------|---------------------------------|
| `0`         | `exit`    | `r4` — код          | `halt=1`                        |
| `1`         | `putchar` | `r4` — символ       | нет                             |
| `2`         | `puts`    | `r4` — адрес строки | нет                             |
| `3`         | `getchar` | нет                 | `r4` — символ, `ecall_ret_we=1` |

`puts` читает строку из RAM через `ecall_mem_*`, пока не встретит 0.
Блок ECALL только читает; запись запрещена.

Реализация для симуляции:

- Icarus: `$write("%c", ...)`, `$finish`, `$fgetc`/тестовый буфер для
  `getchar`;
- Verilator: тот же интерфейс, реализация в C++ harness или через DPI;
  `$write`/`$finish` работают в `--binary`;
- FPGA: заменить на UART, сохранив handshake.

## 7. Сброс и инициализация

- `rst` — синхронный, активный высокий.
- По сбросу: `PC=0`, `state=ST_FETCH`, `PC_inst=0`, `r3=FFFE`, остальные
  регистры 0.
- RAM не сбрасывается; загружается через `$readmemh` (симуляция) или
  `.mif`/`.coe`/загрузчик (FPGA).
- Код размещается с адреса 0; данные — после кода; стек растёт вниз от
  `FFFE`.

## 8. Совместимость с Icarus и Verilator

- Только `logic`, `always_ff`, `always_comb`; без `#delay`, `wait`,
  `fork`.
- Состояния — `localparam`, не `enum` (проще для Icarus).
- В синтезируемых модулях нет `initial`; инициализация RAM — под
  `ifdef SIMULATION`.
- Синхронная RAM, зарегистрированный выход; без асинхронного reset у
  BRAM.
- Все выходы `always_comb` присваиваются во всех ветках — иначе
  Verilator ругается на latch.
- Никаких иерархических ссылок из RTL; ECALL-стаб — отдельный модуль.
- Проверка:
  - `iverilog -g2012 -o sim rtl/*.sv tb/*.sv && vvp sim`
  - `verilator --lint-only -Wall --top-module cpu rtl/*.sv`
  - для запуска: `verilator --binary --top-module tb rtl/*.sv tb/*.sv`

## 9. Что не входит в эту версию

- конвейер, forwarding, branch prediction;
- прерывания и исключения кроме trap/halt;
- wait states для MMIO (предполагается один такт);
- кэши, виртуальная память, самомодифицирующийся код;
- байтовый доступ к MMIO;
- аппаратная инициализация `r1`/`rF` (это делает стартовый код).
