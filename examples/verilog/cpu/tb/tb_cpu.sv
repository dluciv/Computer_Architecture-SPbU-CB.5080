// ============================================================================
// tb_cpu: FIFO-мост между монитором и синтезируемым top.
// Время идёт только по командам: тик делает тестбенч, а не always #5.
// Это принципиально: $fgets на пустом FIFO блокирует симуляционное время.
// ============================================================================
`timescale 1ns/1ps

module tb_cpu;
    localparam logic [2:0]
        ST_WB     = 3'd2,
        ST_ECALL  = 3'd3,
        ST_TRAP   = 3'd4,
        ST_HALT   = 3'd5,
        ST_HALTED = 3'd6;

    logic clk = 1'b0;
    logic rst = 1'b0;

    logic        dbg_halt = 1'b1;
    logic        dbg_reg_we = 1'b0;
    logic [3:0]  dbg_reg_addr = 4'd0;
    logic [15:0] dbg_reg_wdata = 16'd0;
    logic [15:0] dbg_reg_rdata;
    logic [15:0] dbg_pc, dbg_pc_inst;
    logic [2:0]  dbg_state;
    logic [3:0]  dbg_trap_code;

    logic        dbg_mem_re = 1'b0, dbg_mem_we = 1'b0;
    logic [15:0] dbg_mem_addr = 16'd0, dbg_mem_wdata = 16'd0;
    logic [1:0]  dbg_mem_be = 2'b00;
    logic [15:0] dbg_mem_rdata;

    logic [7:0]  ecall_num;
    logic [15:0] ecall_arg0, ecall_arg1, ecall_arg2, ecall_arg3;
    logic        ecall_done = 1'b0;
    logic [15:0] ecall_ret = 16'd0;
    logic        ecall_ret_we = 1'b0;
    logic        ecall_halt = 1'b0;

    logic [15:0] exit_code = 16'd0;

    top dut (
        .clk           (clk),
        .rst           (rst),
        .dbg_halt      (dbg_halt),
        .dbg_reg_we    (dbg_reg_we),
        .dbg_reg_addr  (dbg_reg_addr),
        .dbg_reg_wdata (dbg_reg_wdata),
        .dbg_reg_rdata (dbg_reg_rdata),
        .dbg_pc        (dbg_pc),
        .dbg_pc_inst   (dbg_pc_inst),
        .dbg_state     (dbg_state),
        .dbg_trap_code (dbg_trap_code),
        .dbg_mem_re    (dbg_mem_re),
        .dbg_mem_we    (dbg_mem_we),
        .dbg_mem_addr  (dbg_mem_addr),
        .dbg_mem_wdata (dbg_mem_wdata),
        .dbg_mem_be    (dbg_mem_be),
        .dbg_mem_rdata (dbg_mem_rdata),
        .ecall_req     (),
        .ecall_num     (ecall_num),
        .ecall_arg0    (ecall_arg0),
        .ecall_arg1    (ecall_arg1),
        .ecall_arg2    (ecall_arg2),
        .ecall_arg3    (ecall_arg3),
        .ecall_done    (ecall_done),
        .ecall_ret     (ecall_ret),
        .ecall_ret_we  (ecall_ret_we),
        .ecall_halt    (ecall_halt),
        .ext_rdata     (16'd0),
        .ext_idx       (),
        .ext_wdata     (),
        .ext_we        (),
        .ext_re        ()
    );

    integer cmd_fd = 0;
    integer ncmd;
    reg [1023:0] line;
    reg [127:0]  kw;
    reg          quit_requested;
    reg [2047:0] cmd_path;
    reg [2047:0] evt_path;

    // ------------------------------------------------------------------
    // Время
    // ------------------------------------------------------------------
    task automatic tick;
        begin
            #1 clk = 1'b1;
            #1 clk = 1'b0;
        end
    endtask

    // ------------------------------------------------------------------
    // События в evt.fifo: открыть, написать, закрыть.
    // ------------------------------------------------------------------
    task automatic evt_ready;
        integer fd;
        begin
            fd = $fopen(evt_path, "w");
            if (fd != 0) begin $fdisplay(fd, "READY"); $fclose(fd); end
        end
    endtask

    task automatic evt_halted(input [15:0] pc);
        integer fd;
        begin
            fd = $fopen(evt_path, "w");
            if (fd != 0) begin $fdisplay(fd, "HALTED %04h", pc); $fclose(fd); end
        end
    endtask

    task automatic evt_running(input [15:0] pc);
        integer fd;
        begin
            fd = $fopen(evt_path, "w");
            if (fd != 0) begin $fdisplay(fd, "RUNNING %04h", pc); $fclose(fd); end
        end
    endtask

    task automatic evt_exit(input [15:0] code);
        integer fd;
        begin
            fd = $fopen(evt_path, "w");
            if (fd != 0) begin $fdisplay(fd, "EXIT %0d", code); $fclose(fd); end
        end
    endtask

    task automatic evt_trap(input [3:0] code, input [15:0] pc);
        integer fd;
        begin
            fd = $fopen(evt_path, "w");
            if (fd != 0) begin $fdisplay(fd, "TRAP %0d %04h", code, pc); $fclose(fd); end
        end
    endtask

    task automatic evt_ecall(input [7:0] num, input [15:0] a0,
                             input [15:0] a1, input [15:0] a2, input [15:0] a3);
        integer fd;
        begin
            fd = $fopen(evt_path, "w");
            if (fd != 0) begin
                $fdisplay(fd, "ECALL %0d %04h %04h %04h %04h", num, a0, a1, a2, a3);
                $fclose(fd);
            end
        end
    endtask

    task automatic evt_ok;
        integer fd;
        begin
            fd = $fopen(evt_path, "w");
            if (fd != 0) begin $fdisplay(fd, "OK"); $fclose(fd); end
        end
    endtask

    task automatic evt_ok_hex(input [15:0] v);
        integer fd;
        begin
            fd = $fopen(evt_path, "w");
            if (fd != 0) begin $fdisplay(fd, "OK %04h", v); $fclose(fd); end
        end
    endtask

    task automatic evt_err(input [255:0] msg);
        integer fd;
        begin
            fd = $fopen(evt_path, "w");
            if (fd != 0) begin $fdisplay(fd, "ERR %0s", msg); $fclose(fd); end
        end
    endtask

    // ------------------------------------------------------------------
    // Ввод
    // ------------------------------------------------------------------
    task automatic read_line;
        begin
            ncmd = 0;
            while (ncmd <= 0) begin
                line = 0;
                ncmd = $fgets(line, cmd_fd);
            end
        end
    endtask

    function automatic logic is_mmio(input [15:4] hi);
        is_mmio = (hi == 12'h800);
    endfunction

    function automatic logic is_halted;
        is_halted = (dbg_state == ST_HALTED) || (dbg_state == ST_ECALL) ||
                    (dbg_state == ST_TRAP)   || (dbg_state == ST_HALT);
    endfunction

    // ------------------------------------------------------------------
    // Сброс
    // ------------------------------------------------------------------
    task automatic do_reset;
        begin
            dbg_halt = 1'b1;
            rst = 1'b1;
            tick;
            rst = 1'b0;
        end
    endtask

    // ------------------------------------------------------------------
    // Одна инструкция. status: 0 — ок, 1 — exit, 2 — trap.
    // ------------------------------------------------------------------
    task automatic cpu_step(input bit halt_after, output integer status);
        reg done;
        begin
            done = 1'b0;
            status = 0;
            while (!done && !quit_requested) begin
                if (dbg_state == ST_ECALL) begin
                    handle_ecall(status);
                    if (status != 0) done = 1'b1;
                end else if (dbg_state == ST_TRAP) begin
                    status = 2; done = 1'b1;
                end else if (dbg_state == ST_HALT) begin
                    status = 1; done = 1'b1;
                end else if (dbg_state == ST_WB) begin
                    dbg_halt = halt_after;
                    tick;
                    dbg_halt = 1'b1;
                    if (dbg_state == ST_HALT) status = 1;
                    else if (dbg_state == ST_TRAP) status = 2;
                    done = 1'b1;
                end else begin
                    tick;
                end
            end
        end
    endtask

    // ------------------------------------------------------------------
    // ECALL: ждём SVC, попутно обслуживая debug-команды.
    // ------------------------------------------------------------------
    task automatic handle_ecall(output integer status);
        reg done;
        reg [15:0] rv;
        integer we, hlt, cnt;
        begin
            status = 0;
            done = 1'b0;
            evt_ecall(ecall_num, ecall_arg0, ecall_arg1, ecall_arg2, ecall_arg3);
            while (!done && !quit_requested) begin
                read_line;
                cnt = $sscanf(line, "%s", kw);
                if (cnt < 1) begin
                    // пустая строка
                end else if (kw == "SVC") begin
                    cnt = $sscanf(line, "%s %h %d %d", kw, rv, we, hlt);
                    if (cnt >= 4) begin
                        if (hlt != 0) exit_code = ecall_arg0;
                        ecall_ret    = rv;
                        ecall_ret_we = (we != 0);
                        ecall_halt   = (hlt != 0);
                        ecall_done   = 1'b1;
                        tick;
                        ecall_done   = 1'b0;
                        done = 1'b1;
                    end else begin
                        evt_err("bad SVC");
                    end
                end else begin
                    dispatch_debug(kw, 1'b1);
                end
            end
        end
    endtask

    // ------------------------------------------------------------------
    // Debug-команды: доступны только в halted-состояниях.
    // ------------------------------------------------------------------
    task automatic dispatch_debug(input [127:0] key, input bit in_ecall);
        integer cnt, r;
        reg [15:0] a, v, w;
        begin
            if (key == "REGREAD") begin
                cnt = $sscanf(line, "%s %d", kw, r);
                if (cnt >= 2 && r >= 0 && r < 16) begin
                    dbg_reg_addr = r[3:0];
                    #1;
                    evt_ok_hex(dbg_reg_rdata);
                end else evt_err("bad REGREAD");
            end else if (key == "REGWRITE") begin
                cnt = $sscanf(line, "%s %d %h", kw, r, v);
                if (cnt >= 3 && r >= 0 && r < 16 && is_halted()) begin
                    dbg_reg_addr  = r[3:0];
                    dbg_reg_wdata = v;
                    dbg_reg_we    = 1'b1;
                    tick;
                    dbg_reg_we    = 1'b0;
                    evt_ok;
                end else evt_err("bad REGWRITE");
            end else if (key == "MEMREAD" || key == "MEMREADB") begin
                cnt = $sscanf(line, "%s %h", kw, a);
                if (cnt >= 2 && !is_mmio(a[15:4]) && is_halted()) begin
                    dbg_mem_addr = {a[15:1], 1'b0};
                    dbg_mem_re   = 1'b1;
                    tick;
                    dbg_mem_re   = 1'b0;
                    w = dbg_mem_rdata;
                    if (key == "MEMREADB") begin
                        if (a[0]) w = {8'h00, w[15:8]};
                        else      w = {8'h00, w[7:0]};
                    end
                    evt_ok_hex(w);
                end else evt_err("bad or busy MEMREAD");
            end else if (key == "MEMWRITE" || key == "MEMWRITEB") begin
                cnt = $sscanf(line, "%s %h %h", kw, a, v);
                if (cnt >= 3 && !is_mmio(a[15:4]) && is_halted()) begin
                    dbg_mem_addr  = {a[15:1], 1'b0};
                    dbg_mem_wdata = (key == "MEMWRITEB")
                                    ? (a[0] ? {v[7:0], 8'h00} : {8'h00, v[7:0]})
                                    : v;
                    dbg_mem_be    = (key == "MEMWRITEB")
                                    ? (a[0] ? 2'b10 : 2'b01) : 2'b11;
                    dbg_mem_we    = 1'b1;
                    tick;
                    dbg_mem_we    = 1'b0;
                    evt_ok;
                end else evt_err("bad or busy MEMWRITE");
            end else if (key == "HALT") begin
                dbg_halt = 1'b1;
                evt_halted(dbg_pc);
            end else if (key == "QUIT") begin
                quit_requested = 1'b1;
            end else if (in_ecall) begin
                evt_err("command not allowed during ECALL");
            end else begin
                evt_err("unknown command");
            end
        end
    endtask

    // ------------------------------------------------------------------
    // Очередь команд, когда CPU стоит
    // ------------------------------------------------------------------
    task automatic dispatch_idle(input [127:0] key);
        integer cnt, n;
        begin
            if (key == "RUN") begin
                cnt = $sscanf(line, "%s %d", kw, n);
                if (cnt >= 2 && n >= 0) begin
                    if (n == 0) evt_halted(dbg_pc);
                    else serve(n, 1'b0);
                end else evt_err("bad RUN");
            end else if (key == "STEP") begin
                serve(1, 1'b1);
            end else if (key == "RESET") begin
                do_reset;
                evt_halted(dbg_pc);
            end else if (key == "HALT") begin
                dbg_halt = 1'b1;
                evt_halted(dbg_pc);
            end else if (key == "SVC") begin
                evt_err("unexpected SVC");
            end else if (key == "QUIT") begin
                quit_requested = 1'b1;
            end else begin
                dispatch_debug(key, 1'b0);
            end
        end
    endtask

    // ------------------------------------------------------------------
    // Выполнить n инструкций; последняя паркует CPU в ST_HALTED.
    // ------------------------------------------------------------------
    task automatic serve(input integer n, input bit is_step);
        integer i, st;
        begin
            st = 0;
            i = 0;
            dbg_halt = 1'b0;
            while ((i < n) && (st == 0) && !quit_requested) begin
                cpu_step((i == n - 1), st);
                i = i + 1;
            end
            dbg_halt = 1'b1;
            if (st == 1) evt_exit(exit_code);
            else if (st == 2) evt_trap(dbg_trap_code, dbg_pc_inst);
            else if (is_step) evt_halted(dbg_pc);
            else evt_running(dbg_pc);
        end
    endtask

    // ------------------------------------------------------------------
    // Старт
    // ------------------------------------------------------------------
    initial begin
        cmd_path = "cmd.fifo";
        evt_path = "evt.fifo";
        if ($value$plusargs("CMD=%s", cmd_path)) ;
        if ($value$plusargs("EVT=%s", evt_path)) ;

        cmd_fd = $fopen(cmd_path, "r+");
        if (cmd_fd == 0) begin
            $display("tb_cpu: cannot open cmd FIFO");
            $finish;
        end

        quit_requested = 1'b0;
        do_reset;
        evt_ready;

        while (!quit_requested) begin
            read_line;
            if ($sscanf(line, "%s", kw) >= 1)
                dispatch_idle(kw);
        end
        $finish;
    end
endmodule
