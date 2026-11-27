// Одноразрядный BCD-сумматор ("BCD-АЛУ").
// 9 + 1 = 10 -> после коррекции +6 получаем 0 и перенос carry=1.
//
// Один тип на все три порта: a.carry — входной перенос, b.carry должен
// быть 0, y.carry — выходной перенос.
module bcd_alu (
    input  bcd_with_carry a,
    input  bcd_with_carry b,
    output bcd_with_carry y
);
    wire [4:0] raw  = {1'b0, a.digit} + {1'b0, b.digit} + a.carry;
    wire [3:0] corr = raw[3:0] + 4'd6;

    always @* begin
        if (raw > 5'd9) begin
            y.digit = corr;      // 10..15 -> 0..5 после +6
            y.carry = 1'b1;
        end else begin
            y.digit = raw[3:0];
            y.carry = 1'b0;
        end
    end
endmodule
