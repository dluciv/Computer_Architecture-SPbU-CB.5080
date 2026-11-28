// Дешифратор BCD -> 7 сегментов.
// Биты: seg[0]=a (верхний), 1=b, 2=c, 3=d (низ), 4=e, 5=f, 6=g (середина).
module seg7_enc (
    input  seg7_in_t  p,
    output seg7_out_t q
);

    /*
        a
      f   b
        g
      e   c
        d
    */

    always @* begin
        if (p.blank) begin
            q.seg = 7'b1000000; // g
        end else begin
            case (p.digit)
                4'd0: q.seg = 7'h3f; // abcdef
                4'd1: q.seg = 7'h06; // bc
                4'd2: q.seg = 7'h5b; // abdeg
                4'd3: q.seg = 7'h4f; // abcdg
                4'd4: q.seg = 7'h66; // bcfg
                4'd5: q.seg = 7'h6d; // acdfg
                4'd6: q.seg = 7'h7d; // acdefg
                4'd7: q.seg = 7'h07; // abc
                4'd8: q.seg = 7'h7f; // abcdefg
                4'd9: q.seg = 7'h6f; // abcdfg
                default: q.seg = 7'b1000; // d
            endcase
        end
    end
endmodule
