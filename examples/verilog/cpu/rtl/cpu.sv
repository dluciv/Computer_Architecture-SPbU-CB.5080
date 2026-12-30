// ПУСК: заготовка процессора.
//
// Интерфейс задан в ../MONITOR.md, система команд — в ../README.md.
// Сейчас CPU не выполняет инструкции: между командами он стоит в ST_HALTED,
// а пустой каркас FSM просто проходит FETCH -> EXEC -> WB по тактам.
// Регистровый файл подключён, поэтому через монитор работают regs(),
// set_reg(), mem(), set_mem(), dump(), load(), save(), reset(), status().
//
// Задача реализации: FSM, выборка инструкций, декодер, ALU, управление PC,
// обработка trap и протокол ECALL. Порты менять не нужно.

/* verilator lint_off UNUSEDSIGNAL */
module cpu (
    input  logic        clk,
    input  logic        rst,

    // Память: отдельные rdata у RAM и MMIO
    output logic [15:0] mem_addr,
    output logic [15:0] mem_wdata,
    output logic        mem_re,
    output logic        mem_we,
    output logic [1:0]  mem_be,
    input  logic [15:0] ram_rdata,
    input  logic [15:0] mmio_rdata,

    // ECALL
    output logic        ecall_req,
    output logic [7:0]  ecall_num,
    output logic [15:0] ecall_arg0,
    output logic [15:0] ecall_arg1,
    output logic [15:0] ecall_arg2,
    output logic [15:0] ecall_arg3,
    input  logic        ecall_done,
    input  logic [15:0] ecall_ret,
    input  logic        ecall_ret_we,
    input  logic        ecall_halt,

    // Отладка
    input  logic        dbg_halt,
    input  logic        dbg_reg_we,
    input  logic [3:0]  dbg_reg_addr,
    input  logic [15:0] dbg_reg_wdata,
    output logic [15:0] dbg_reg_rdata,
    output logic [15:0] dbg_pc,
    output logic [15:0] dbg_pc_inst,
    output logic [2:0]  dbg_state,
    output logic [3:0]  dbg_trap_code
);
    localparam logic [2:0]
        ST_FETCH  = 3'd0,
        ST_EXEC   = 3'd1,
        ST_WB     = 3'd2,
        ST_HALTED = 3'd6;

    logic [2:0]  state;
    logic [15:0] rdata1, rdata2;

    assign dbg_state = state;

    // Пустой каркас FSM: такты проходят, но инструкции не выполняются.
    always @(posedge clk) begin
        if (rst)
            state <= dbg_halt ? ST_HALTED : ST_FETCH;
        else
            case (state)
                ST_FETCH:  state <= ST_EXEC;
                ST_EXEC:   state <= ST_WB;
                ST_WB:     state <= dbg_halt ? ST_HALTED : ST_FETCH;
                ST_HALTED: if (!dbg_halt) state <= ST_FETCH;
                default:   state <= ST_HALTED;
            endcase
    end

    regfile u_regfile (
        .clk       (clk),
        .rst       (rst),
        .raddr1    (4'd0),
        .raddr2    (4'd0),
        .rdata1    (rdata1),
        .rdata2    (rdata2),
        .we        (1'b0),
        .waddr     (4'd0),
        .wdata     (16'd0),
        .dbg_we    (dbg_reg_we),
        .dbg_addr  (dbg_reg_addr),
        .dbg_wdata (dbg_reg_wdata),
        .dbg_rdata (dbg_reg_rdata),
        .r4        (ecall_arg0),
        .r5        (ecall_arg1),
        .r6        (ecall_arg2),
        .r7        (ecall_arg3)
    );

    assign mem_addr     = 16'd0;
    assign mem_wdata    = 16'd0;
    assign mem_re       = 1'b0;
    assign mem_we       = 1'b0;
    assign mem_be       = 2'b00;

    assign ecall_req    = 1'b0;
    assign ecall_num    = 8'd0;

    assign dbg_pc        = 16'd0;
    assign dbg_pc_inst   = 16'd0;
    assign dbg_trap_code = 4'd0;
endmodule
/* verilator lint_on UNUSEDSIGNAL */
