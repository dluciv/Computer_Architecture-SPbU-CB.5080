// Одноразрядный BCD-сумматор ("BCD-АЛУ").
// 9 + 1 = 10 -> после коррекции +6 получаем 0 и перенос cout=1.
module bcd_alu (
    input  bcd_alu_in_t  p,
    output bcd_alu_out_t q
);
    wire [4:0] raw  = {1'b0, p.a} + {1'b0, p.b} + p.cin;
    wire [3:0] corr = raw[3:0] + 4'd6;

    always @* begin
        if (raw > 5'd9) begin
            q.sum  = corr;      // 10..15 -> 0..5 после +6
            q.cout = 1'b1;
        end else begin
            q.sum  = raw[3:0];
            q.cout = 1'b0;
        end
    end
endmodule
