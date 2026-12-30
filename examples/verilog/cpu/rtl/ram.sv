// Синхронная RAM 32768 x 16 (64 КиБ, байтовая адресация).
// be[0] — младший байт, be[1] — старший.
/* verilator lint_off UNUSEDSIGNAL */
module ram (
    input  logic        clk,
    input  logic [15:0] addr,
    input  logic [15:0] wdata,
    input  logic        we,
    input  logic [1:0]  be,
    input  logic        re,
    output logic [15:0] rdata
);
    logic [15:0] mem [0:32767];

    always @(posedge clk) begin
        if (we) begin
            if (be[0])
                mem[addr[15:1]][7:0] <= wdata[7:0];
            if (be[1])
                mem[addr[15:1]][15:8] <= wdata[15:8];
        end
        if (re)
            rdata <= mem[addr[15:1]];
    end
endmodule
/* verilator lint_on UNUSEDSIGNAL */
