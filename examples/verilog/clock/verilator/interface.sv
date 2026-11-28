// ============================================================================
// Настоящие SystemVerilog-интерфейсы для демонстрации диалекта.
//
// Симулятор V5.054 полностью поддерживает interface-порты и modport, поэтому
// здесь нет необходимости в «пучках» struct packed как в версии Icarus.
// Одинаковый с Icarus тип bcd_with_carry лежит в $unit и доступен интерфейсам.
//
// У bcd_alu один тип bcd_with_carry на a, b и y: a.carry — входной перенос,
// y.carry — выходной. b.carry не используется и привязан к нулю.
// ============================================================================

typedef struct packed {
    logic [3:0] digit;  // BCD-цифра
    logic       carry;  // вход: cin / выход: cout
} bcd_with_carry;

typedef struct packed {
    logic [3:0] digit;  // BCD-цифра
    logic       blank;  // 1 = погасить индикатор
} seg7_in_t;

typedef struct packed {
    logic [6:0] seg;    // {g, f, e, d, c, b, a}, 1 = зажжён
} seg7_out_t;

typedef struct packed {
    logic [3:0] h10;
    logic [3:0] h1;
    logic [3:0] m10;
    logic [3:0] m1;
    logic [3:0] s10;
    logic [3:0] s1;
} clock_digits_t;

interface bcd_if;
    bcd_with_carry a, b, y;
    modport add(input a, b, output y);
endinterface

interface seg7_if;
    seg7_in_t  p;
    seg7_out_t q;
    modport enc(input p, output q);
endinterface

interface digits_if;
    clock_digits_t d;
    modport out(output d);
endinterface
