// ============================================================================
// Синтезируемый контроллер часов.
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
    input  logic         clk,
    input  logic [1:0]   cmd,
    output clock_digits_t digits
);
    localparam logic [1:0] C_COUNT = 2'd0;
    localparam logic [1:0] C_RESET = 2'd1;
    localparam logic [1:0] C_HOUR  = 2'd2;
    localparam logic [1:0] C_MIN   = 2'd3;

    clock_digits_t d;
    assign digits = d;

    bcd_with_carry a_s1,  b_s1,  q_s1;
    bcd_with_carry a_s10, b_s10, q_s10;
    bcd_with_carry a_m1,  b_m1,  q_m1;
    bcd_with_carry a_m10, b_m10, q_m10;
    bcd_with_carry a_h1,  b_h1,  q_h1;
    bcd_with_carry a_h10, b_h10, q_h10;

    // Разрешения инкремента. Для COUNT это цепочка переносов,
    // для HOUR/MIN — прямая установка нужного разряда.
    // Десятки секунд/минут считают по модулю 6 (не по модулю 10),
    // поэтому их "переполнение" 5 -> 0 дешифруется отдельно.
    wire inc_s1  = (cmd == C_COUNT);
    wire inc_s10 = inc_s1 & q_s1.carry;
    wire sec_wrap = (d.s10 == 4'd5) && inc_s10;

    wire inc_m1  = (cmd == C_COUNT) ? (q_s10.carry | sec_wrap) : (cmd == C_MIN);
    wire inc_m10 = inc_m1 & q_m1.carry;
    wire min_wrap = (d.m10 == 4'd5) && inc_m10;

    wire inc_h1  = (cmd == C_COUNT) ? (q_m10.carry | min_wrap) : (cmd == C_HOUR);
    wire inc_h10 = inc_h1 & q_h1.carry;

    // a.digit — текущая цифра, a.carry — перенос из младшего разряда.
    // Второй операнд всегда 0: b.carry явно привязан, чтобы не было X.
    assign a_s1  = {d.s1,  inc_s1};
    assign a_s10 = {d.s10, inc_s10};
    assign a_m1  = {d.m1,  inc_m1};
    assign a_m10 = {d.m10, inc_m10};
    assign a_h1  = {d.h1,  inc_h1};
    assign a_h10 = {d.h10, inc_h10};

    assign b_s1  = {4'd0, 1'b0};
    assign b_s10 = {4'd0, 1'b0};
    assign b_m1  = {4'd0, 1'b0};
    assign b_m10 = {4'd0, 1'b0};
    assign b_h1  = {4'd0, 1'b0};
    assign b_h10 = {4'd0, 1'b0};

    bcd_alu u_s1  (.a(a_s1),  .b(b_s1),  .y(q_s1));
    bcd_alu u_s10 (.a(a_s10), .b(b_s10), .y(q_s10));
    bcd_alu u_m1  (.a(a_m1),  .b(b_m1),  .y(q_m1));
    bcd_alu u_m10 (.a(a_m10), .b(b_m10), .y(q_m10));
    bcd_alu u_h1  (.a(a_h1),  .b(b_h1),  .y(q_h1));
    bcd_alu u_h10 (.a(a_h10), .b(b_h10), .y(q_h10));

    // 23:59:59 -> 00:00:00, а не 24:00:00.
    wire hour_wrap = (d.h10 == 4'd2) && (d.h1 == 4'd3) && inc_h1;

    always @(posedge clk) begin
        if (cmd == C_RESET) begin
            d <= {6{4'd0}};
        end else begin
            d.s1  <= inc_s1  ? q_s1.digit  : d.s1;
            d.s10 <= sec_wrap ? 4'd0 : (inc_s10 ? q_s10.digit : d.s10);

            d.m1  <= inc_m1  ? q_m1.digit  : d.m1;
            d.m10 <= min_wrap ? 4'd0 : (inc_m10 ? q_m10.digit : d.m10);

            if (hour_wrap) begin
                d.h1  <= 4'd0;
                d.h10 <= 4'd0;
            end else begin
                d.h1  <= inc_h1  ? q_h1.digit  : d.h1;
                d.h10 <= inc_h10 ? q_h10.digit : d.h10;
            end
        end
    end
endmodule
