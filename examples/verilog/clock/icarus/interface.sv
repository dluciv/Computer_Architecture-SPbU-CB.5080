// ============================================================================
// "Интерфейсы" для демонстрации.
// Файл назван interface.sv намеренно: в версии для V-симулятора файл такой же,
// и diff показывает разницу диалектов, а не разные имена файлов.
//
// В полной SystemVerilog здесь было бы:
//
//   interface bcd_if;
//     logic [3:0] a, b;
//     logic       cin, cout;
//     modport add (input a, b, cin, output cout);
//   endinterface
//
//   module bcd_alu(bcd_if.add p); ... endmodule
//
// Icarus 13 умеет ОБЪЯВЛЯТЬ interface, но НЕ принимает interface/modport
// в списке портов модуля (синтаксическая ошибка). Поэтому переносимый
// аналог "пучка сигналов" — struct packed.
//
// BCD-сумматор использует ОДИН тип bcd_with_carry для обоих операндов
// и для результата: {digit, carry}. У входов carry — это входной перенос,
// у выхода — выходной. У второго операнда carry не используется и должен
// быть привязан к 0.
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
