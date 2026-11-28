// ============================================================================
// Testbench = "железный пульт": читает команды из cmd.fifo и пишет кадры
// сегментов в disp.fifo. Сам DUT (clock_core) остаётся синтезируемым.
// V-версия использует интерфейсы и logic/always_comb в DUT.
// ============================================================================
`timescale 1ns/1ps

module tb_clock;
    localparam logic [1:0] LC_COUNT = 2'd0;
    localparam logic [1:0] LC_RESET = 2'd1;
    localparam logic [1:0] LC_HOUR  = 2'd2;
    localparam logic [1:0] LC_MIN   = 2'd3;

    logic       clk = 1'b0;
    logic [1:0] cmd = LC_COUNT;

    digits_if digits_bus();
    clock_core dut (
        .clk(clk),
        .cmd(cmd),
        .bus(digits_bus)
    );

    seg7_if e_h10(), e_h1(), e_m10(), e_m1(), e_s10(), e_s1();

    assign e_h10.p = {digits_bus.d.h10, 1'b0};
    assign e_h1.p  = {digits_bus.d.h1,  1'b0};
    assign e_m10.p = {digits_bus.d.m10, 1'b0};
    assign e_m1.p  = {digits_bus.d.m1,  1'b0};
    assign e_s10.p = {digits_bus.d.s10, 1'b0};
    assign e_s1.p  = {digits_bus.d.s1,  1'b0};

    seg7_enc enc_h10(.bus(e_h10));
    seg7_enc enc_h1 (.bus(e_h1));
    seg7_enc enc_m10(.bus(e_m10));
    seg7_enc enc_m1 (.bus(e_m1));
    seg7_enc enc_s10(.bus(e_s10));
    seg7_enc enc_s1 (.bus(e_s1));

    int cmd_fd = 0;
    int frame_fd;
    int n;
    int plus_ret;
    int vcd_en = 0;
    logic [2047:0] cmd_path;
    logic [2047:0] disp_path;
    logic [2047:0] line;
    logic [63:0]   key;

    // Кадр пишется в свежеоткрытый файл и закрывается: $fclose
    // гарантированно выталкивает строку в FIFO.
    task automatic write_frame;
        begin
            frame_fd = $fopen(disp_path, "w");
            if (frame_fd != 0) begin
                $fdisplay(frame_fd, "S %02h %02h %02h %02h %02h %02h",
                          e_h10.q.seg, e_h1.q.seg, e_m10.q.seg,
                          e_m1.q.seg,  e_s10.q.seg, e_s1.q.seg);
                $fclose(frame_fd);
            end
        end
    endtask

    // Одна команда = один такт = один кадр. Кадр пишется здесь же,
    // чтобы не зависеть от порядка запуска initial-процессов.
    task automatic step(input logic [1:0] op);
        begin
            cmd = op;
            #1 clk = 1'b1;
            #1 clk = 1'b0;
            #1 write_frame();
        end
    endtask

    initial begin
        cmd_path  = "cmd.fifo";
        disp_path = "disp.fifo";
        plus_ret = $value$plusargs("CMD=%s", cmd_path);
        plus_ret = $value$plusargs("DISP=%s", disp_path);

        // "r+" открывает FIFO без ожидания писателя (O_RDWR).
        cmd_fd = $fopen(cmd_path, "r+");
        if (cmd_fd == 0) begin
            $display("tb: cannot open cmd FIFO");
            $finish;
        end

        plus_ret = $value$plusargs("VCD=%d", vcd_en);
        if (plus_ret != 0) begin
            $dumpfile("clock.vcd");
            $dumpvars(0, tb_clock);
        end
        // Кадр во время 0 не шлём: регистры DUT ещё не определены.
        // Пульт сам шлёт R сразу после старта.
    end

    // Команды приходят из пульта. $fgets блокируется, но это отдельный
    // Verilog-процесс: тактовый генератор здесь — сам поток команд.
    initial begin
        forever begin
            line = "                                                        ";
            n = $fgets(line, cmd_fd);
            if (n <= 0) begin
                #1;
                continue;
            end
            n = $sscanf(line, "%s", key);
            if (n < 1)
                continue;

            case (key)
                "T": step(LC_COUNT);
                "R": step(LC_RESET);
                "H": step(LC_HOUR);
                "M": step(LC_MIN);
                "Q": begin
                         $fclose(cmd_fd);
                         $finish;
                     end
                default: $display("tb: unknown command [%0s]", key);
            endcase
        end
    end
endmodule
