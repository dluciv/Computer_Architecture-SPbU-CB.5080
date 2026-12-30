// Регистровый файл: 16 x 16, r0 — жёсткий ноль.
// Два порта чтения для datapath и отдельный debug-порт.
module regfile (
    input  logic        clk,
    input  logic        rst,
    input  logic [3:0]  raddr1,
    input  logic [3:0]  raddr2,
    output logic [15:0] rdata1,
    output logic [15:0] rdata2,
    input  logic        we,
    input  logic [3:0]  waddr,
    input  logic [15:0] wdata,
    input  logic        dbg_we,
    input  logic [3:0]  dbg_addr,
    input  logic [15:0] dbg_wdata,
    output logic [15:0] dbg_rdata,
    output logic [15:0] r4,
    output logic [15:0] r5,
    output logic [15:0] r6,
    output logic [15:0] r7
);
    logic [15:0] regs [0:15];
    integer i;

    always @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < 16; i = i + 1)
                regs[i] <= 16'h0000;
            regs[3] <= 16'hFFFE;
        end else if (dbg_we) begin
            if (dbg_addr != 4'd0)
                regs[dbg_addr] <= dbg_wdata;
        end else if (we) begin
            if (waddr != 4'd0)
                regs[waddr] <= wdata;
        end
    end

    always @* begin
        rdata1    = (raddr1   == 4'd0) ? 16'h0000 : regs[raddr1];
        rdata2    = (raddr2   == 4'd0) ? 16'h0000 : regs[raddr2];
        dbg_rdata = (dbg_addr == 4'd0) ? 16'h0000 : regs[dbg_addr];
        r4 = regs[4];
        r5 = regs[5];
        r6 = regs[6];
        r7 = regs[7];
    end
endmodule
