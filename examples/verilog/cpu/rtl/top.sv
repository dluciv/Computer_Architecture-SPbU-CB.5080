// Верхний уровень: CPU + RAM + MMIO + debug-мультиплексор памяти.
// В железе dbg_* привязываются к нулю, ext_* идут на внешние порты.
module top (
    input  logic        clk,
    input  logic        rst,

    // Отладка
    input  logic        dbg_halt,
    input  logic        dbg_reg_we,
    input  logic [3:0]  dbg_reg_addr,
    input  logic [15:0] dbg_reg_wdata,
    output logic [15:0] dbg_reg_rdata,
    output logic [15:0] dbg_pc,
    output logic [15:0] dbg_pc_inst,
    output logic [2:0]  dbg_state,
    output logic [3:0]  dbg_trap_code,
    input  logic        dbg_mem_re,
    input  logic        dbg_mem_we,
    input  logic [15:0] dbg_mem_addr,
    input  logic [15:0] dbg_mem_wdata,
    input  logic [1:0]  dbg_mem_be,
    output logic [15:0] dbg_mem_rdata,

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

    // MMIO
    input  logic [15:0] ext_rdata,
    output logic [2:0]  ext_idx,
    output logic [15:0] ext_wdata,
    output logic        ext_we,
    output logic        ext_re
);
    logic [15:0] cpu_addr, cpu_wdata, ram_rdata, mmio_rdata;
    logic        cpu_re, cpu_we;
    logic [1:0]  cpu_be;

    logic        hit_mmio, dbg_sel;
    logic [15:0] ram_addr, ram_wdata;
    logic        ram_re, ram_we;
    logic [1:0]  ram_be;
    logic        mmio_re, mmio_we;
    logic [2:0]  mmio_idx;

    assign hit_mmio = (cpu_addr[15:4] == 12'h800);
    assign dbg_sel  = dbg_mem_re | dbg_mem_we;

    assign ram_addr  = dbg_sel ? dbg_mem_addr  : cpu_addr;
    assign ram_wdata = dbg_sel ? dbg_mem_wdata : cpu_wdata;
    assign ram_be    = dbg_sel ? dbg_mem_be    : cpu_be;
    assign ram_re    = dbg_sel ? dbg_mem_re    : (cpu_re & ~hit_mmio);
    assign ram_we    = dbg_sel ? dbg_mem_we    : (cpu_we & ~hit_mmio);

    assign mmio_re  = cpu_re & hit_mmio;
    assign mmio_we  = cpu_we & hit_mmio;
    assign mmio_idx = cpu_addr[3:1];

    assign dbg_mem_rdata = ram_rdata;

    cpu u_cpu (
        .clk           (clk),
        .rst           (rst),
        .mem_addr      (cpu_addr),
        .mem_wdata     (cpu_wdata),
        .mem_re        (cpu_re),
        .mem_we        (cpu_we),
        .mem_be        (cpu_be),
        .ram_rdata     (ram_rdata),
        .mmio_rdata    (mmio_rdata),
        .ecall_req     (ecall_req),
        .ecall_num     (ecall_num),
        .ecall_arg0    (ecall_arg0),
        .ecall_arg1    (ecall_arg1),
        .ecall_arg2    (ecall_arg2),
        .ecall_arg3    (ecall_arg3),
        .ecall_done    (ecall_done),
        .ecall_ret     (ecall_ret),
        .ecall_ret_we  (ecall_ret_we),
        .ecall_halt    (ecall_halt),
        .dbg_halt      (dbg_halt),
        .dbg_reg_we    (dbg_reg_we),
        .dbg_reg_addr  (dbg_reg_addr),
        .dbg_reg_wdata (dbg_reg_wdata),
        .dbg_reg_rdata (dbg_reg_rdata),
        .dbg_pc        (dbg_pc),
        .dbg_pc_inst   (dbg_pc_inst),
        .dbg_state     (dbg_state),
        .dbg_trap_code (dbg_trap_code)
    );

    ram u_ram (
        .clk   (clk),
        .addr  (ram_addr),
        .wdata (ram_wdata),
        .we    (ram_we),
        .be    (ram_be),
        .re    (ram_re),
        .rdata (ram_rdata)
    );

    mmio u_mmio (
        .clk       (clk),
        .idx       (mmio_idx),
        .wdata     (cpu_wdata),
        .we        (mmio_we),
        .re        (mmio_re),
        .rdata     (mmio_rdata),
        .ext_idx   (ext_idx),
        .ext_wdata (ext_wdata),
        .ext_we    (ext_we),
        .ext_re    (ext_re),
        .ext_rdata (ext_rdata)
    );

endmodule
