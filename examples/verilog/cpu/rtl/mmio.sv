// 8 внешних 16-битных портов. Чтение с задержкой один такт, как у RAM.
module mmio (
    input  logic        clk,
    input  logic [2:0]  idx,
    input  logic [15:0] wdata,
    input  logic        we,
    input  logic        re,
    output logic [15:0] rdata,
    output logic [2:0]  ext_idx,
    output logic [15:0] ext_wdata,
    output logic        ext_we,
    output logic        ext_re,
    input  logic [15:0] ext_rdata
);
    assign ext_idx   = idx;
    assign ext_wdata = wdata;
    assign ext_we    = we;
    assign ext_re    = re;

    always @(posedge clk) begin
        if (re)
            rdata <= ext_rdata;
    end
endmodule
