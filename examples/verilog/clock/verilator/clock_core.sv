// ============================================================================
// Синтезируемый контроллер часов (Verilator-диалект: interface + always_comb).
//
// Один тактовый домен, один clk, все действия — по posedge clk.
// cmd — код операции, который в реальном железе приходил бы от
// синхронизированного дешифратора кнопок; в демо его шлёт пульт.
//
//   cmd = 00 COUNT  — обычный ход времени
//   cmd = 01 RESET  — 00:00:00
//   cmd = 10 HOUR   — час +1
//   cmd = 11 MIN    — минута +1
//
// В DUT нет задержек, системных задач и работы с FIFO: всё это в tb_clock.sv.
// ============================================================================
module clock_core (
    input  logic       clk,
    input  logic [1:0] cmd,
    digits_if.out      bus
);
    localparam logic [1:0] C_COUNT = 2'd0;
    localparam logic [1:0] C_RESET = 2'd1;
    localparam logic [1:0] C_HOUR  = 2'd2;
    localparam logic [1:0] C_MIN   = 2'd3;

    clock_digits_t d;
    assign bus.d = d;

    // Интерфейсы вместо шести пар p/q и шести struct-пучков.
    bcd_if s1(), s10(), m1(), m10(), h1(), h10();

    // Разрешения инкремента. Для COUNT это цепочка переносов,
    // для HOUR/MIN — прямая установка нужного разряда.
    // Десятки секунд/минут считают по модулю 6 (не по модулю 10),
    // поэтому их "переполнение" 5 -> 0 дешифруется отдельно.
    wire inc_s1  = (cmd == C_COUNT);
    wire inc_s10 = inc_s1 & s1.y.carry;
    wire sec_wrap = (d.s10 == 4'd5) && inc_s10;

    wire inc_m1  = (cmd == C_COUNT) ? (s10.y.carry | sec_wrap) : (cmd == C_MIN);
    wire inc_m10 = inc_m1 & m1.y.carry;
    wire min_wrap = (d.m10 == 4'd5) && inc_m10;

    wire inc_h1  = (cmd == C_COUNT) ? (m10.y.carry | min_wrap) : (cmd == C_HOUR);
    wire inc_h10 = inc_h1 & h1.y.carry;

    // a.digit — текущая цифра, a.carry — перенос из младшего разряда.
    // Второй операнд всегда 0: b.carry явно привязан, чтобы не было X.
    assign s1.a  = {d.s1,  inc_s1};
    assign s10.a = {d.s10, inc_s10};
    assign m1.a  = {d.m1,  inc_m1};
    assign m10.a = {d.m10, inc_m10};
    assign h1.a  = {d.h1,  inc_h1};
    assign h10.a = {d.h10, inc_h10};

    assign s1.b  = '{4'd0, 1'b0};
    assign s10.b = '{4'd0, 1'b0};
    assign m1.b  = '{4'd0, 1'b0};
    assign m10.b = '{4'd0, 1'b0};
    assign h1.b  = '{4'd0, 1'b0};
    assign h10.b = '{4'd0, 1'b0};

    bcd_alu u_s1  (.bus(s1.add));
    bcd_alu u_s10 (.bus(s10.add));
    bcd_alu u_m1  (.bus(m1.add));
    bcd_alu u_m10 (.bus(m10.add));
    bcd_alu u_h1  (.bus(h1.add));
    bcd_alu u_h10 (.bus(h10.add));

    // 23:59:59 -> 00:00:00, а не 24:00:00.
    wire hour_wrap = (d.h10 == 4'd2) && (d.h1 == 4'd3) && inc_h1;

    always_ff @(posedge clk) begin
        if (cmd == C_RESET) begin
            d <= '{default: '0};
        end else begin
            d.s1  <= inc_s1  ? s1.y.digit  : d.s1;
            d.s10 <= sec_wrap ? 4'd0 : (inc_s10 ? s10.y.digit : d.s10);

            d.m1  <= inc_m1  ? m1.y.digit  : d.m1;
            d.m10 <= min_wrap ? 4'd0 : (inc_m10 ? m10.y.digit : d.m10);

            if (hour_wrap) begin
                d.h1  <= 4'd0;
                d.h10 <= 4'd0;
            end else begin
                d.h1  <= inc_h1  ? h1.y.digit  : d.h1;
                d.h10 <= inc_h10 ? h10.y.digit : d.h10;
            end
        end
    end
endmodule
