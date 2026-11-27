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

    bcd_alu_in_t  in_s1, in_s10, in_m1, in_m10, in_h1, in_h10;
    bcd_alu_out_t q_s1,  q_s10,  q_m1,  q_m10,  q_h1,  q_h10;

    // Разрешения инкремента. Для COUNT это цепочка переносов,
    // для HOUR/MIN — прямая установка нужного разряда.
    // Десятки секунд/минут считают по модулю 6 (не по модулю 10),
    // поэтому их "переполнение" 5 -> 0 дешифруется отдельно.
    wire inc_s1  = (cmd == C_COUNT);
    wire inc_s10 = inc_s1 & q_s1.cout;
    wire sec_wrap = (d.s10 == 4'd5) && inc_s10;

    wire inc_m1  = (cmd == C_COUNT) ? (q_s10.cout | sec_wrap) : (cmd == C_MIN);
    wire inc_m10 = inc_m1 & q_m1.cout;
    wire min_wrap = (d.m10 == 4'd5) && inc_m10;

    wire inc_h1  = (cmd == C_COUNT) ? (q_m10.cout | min_wrap) : (cmd == C_HOUR);
    wire inc_h10 = inc_h1 & q_h1.cout;

    assign in_s1  = {d.s1,  4'd0, inc_s1};
    assign in_s10 = {d.s10, 4'd0, inc_s10};
    assign in_m1  = {d.m1,  4'd0, inc_m1};
    assign in_m10 = {d.m10, 4'd0, inc_m10};
    assign in_h1  = {d.h1,  4'd0, inc_h1};
    assign in_h10 = {d.h10, 4'd0, inc_h10};

    bcd_alu u_s1  (.p(in_s1),  .q(q_s1));
    bcd_alu u_s10 (.p(in_s10), .q(q_s10));
    bcd_alu u_m1  (.p(in_m1),  .q(q_m1));
    bcd_alu u_m10 (.p(in_m10), .q(q_m10));
    bcd_alu u_h1  (.p(in_h1),  .q(q_h1));
    bcd_alu u_h10 (.p(in_h10), .q(q_h10));

    // 23:59:59 -> 00:00:00, а не 24:00:00.
    wire hour_wrap = (d.h10 == 4'd2) && (d.h1 == 4'd3) && inc_h1;

    always @(posedge clk) begin
        if (cmd == C_RESET) begin
            d <= {6{4'd0}};
        end else begin
            d.s1  <= inc_s1  ? q_s1.sum  : d.s1;
            d.s10 <= sec_wrap ? 4'd0 : (inc_s10 ? q_s10.sum : d.s10);

            d.m1  <= inc_m1  ? q_m1.sum  : d.m1;
            d.m10 <= min_wrap ? 4'd0 : (inc_m10 ? q_m10.sum : d.m10);

            if (hour_wrap) begin
                d.h1  <= 4'd0;
                d.h10 <= 4'd0;
            end else begin
                d.h1  <= inc_h1  ? q_h1.sum  : d.h1;
                d.h10 <= inc_h10 ? q_h10.sum : d.h10;
            end
        end
    end
endmodule
