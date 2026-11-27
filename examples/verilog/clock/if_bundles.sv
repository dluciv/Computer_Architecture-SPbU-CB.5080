// ============================================================================
// "Интерфейсы" для демонстрации.
//
// В полной SystemVerilog здесь было бы:
//
//   interface bcd_if;
//     logic [3:0] a, b;
//     logic       cin;
//     modport add (input a, b, cin, output sum, cout);
//   endinterface
//
//   module bcd_alu(bcd_if.add p); ... endmodule
//
// Icarus 13 умеет ОБЪЯВЛЯТЬ interface, но НЕ принимает interface/modport
// в списке портов модуля (синтаксическая ошибка). Поэтому переносимый
// аналог "пучка сигналов" — struct packed: один порт вместо набора проводов.
// Имена *_in_t / *_out_t играют роль modport-направлений.
// ============================================================================

typedef struct packed {
    logic [3:0] a;      // операнд A (BCD)
    logic [3:0] b;      // операнд B (BCD)
    logic       cin;    // перенос в младший разряд
} bcd_alu_in_t;

typedef struct packed {
    logic [3:0] sum;    // результат (BCD)
    logic       cout;   // перенос из старшего разряда
} bcd_alu_out_t;

typedef struct packed {
    logic [3:0] digit;  // BCD-цифра
    logic       blank;  // 1 = погасить индикатор
} seg7_in_t;

typedef struct packed {
    logic [6:0] seg;    // {g, f, e, d, c, b, a}, 1 = зажжён
} seg7_out_t;

// Четыре разряда часов, минуты и секунды: HH MM SS.
// Порядок полей = порядок разрядов слева направо.
typedef struct packed {
    logic [3:0] h10;
    logic [3:0] h1;
    logic [3:0] m10;
    logic [3:0] m1;
    logic [3:0] s10;
    logic [3:0] s1;
} clock_digits_t;
