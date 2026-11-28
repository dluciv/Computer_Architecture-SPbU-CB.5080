// Одноразрядный BCD-сумматор ("BCD-АЛУ").
// 9 + 1 = 10 -> после коррекции +6 получаем 0 и перенос carry=1.
//
// Один тип на все три порта интерфейса: bus.a.carry — входной перенос,
// bus.b.carry должен быть 0, bus.y.carry — выходной перенос.
module bcd_alu (bcd_if.add bus);
    wire [4:0] raw  = {1'b0, bus.a.digit} + {1'b0, bus.b.digit} + bus.a.carry;
    wire [3:0] corr = raw[3:0] + 4'd6;

    always_comb begin
        if (raw > 5'd9) begin
            bus.y.digit = corr;      // 10..15 -> 0..5 после +6
            bus.y.carry = 1'b1;
        end else begin
            bus.y.digit = raw[3:0];
            bus.y.carry = 1'b0;
        end
    end
endmodule
