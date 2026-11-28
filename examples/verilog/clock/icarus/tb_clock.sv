// ============================================================================
// Testbench = "железный пульт": читает команды из cmd.fifo и пишет кадры
// сегментов в disp.fifo. Сам DUT (clock_core) остаётся синтезируемым.
// ============================================================================
`timescale 1ns/1ps

module tb_clock;
    localparam [1:0] LC_COUNT = 2'd0;
    localparam [1:0] LC_RESET = 2'd1;
    localparam [1:0] LC_HOUR  = 2'd2;
    localparam [1:0] LC_MIN   = 2'd3;

    reg         clk = 1'b0;
    reg  [1:0]  cmd = LC_COUNT;

    clock_digits_t digits;

    seg7_in_t  si_h10, si_h1, si_m10, si_m1, si_s10, si_s1;
    seg7_out_t so_h10, so_h1, so_m10, so_m1, so_s10, so_s1;

    assign si_h10 = {digits.h10, 1'b0};
    assign si_h1  = {digits.h1,  1'b0};
    assign si_m10 = {digits.m10, 1'b0};
    assign si_m1  = {digits.m1,  1'b0};
    assign si_s10 = {digits.s10, 1'b0};
    assign si_s1  = {digits.s1,  1'b0};

    seg7_enc e_h10 (.p(si_h10), .q(so_h10));
    seg7_enc e_h1  (.p(si_h1),  .q(so_h1));
    seg7_enc e_m10 (.p(si_m10), .q(so_m10));
    seg7_enc e_m1  (.p(si_m1),  .q(so_m1));
    seg7_enc e_s10 (.p(si_s10), .q(so_s10));
    seg7_enc e_s1  (.p(si_s1),  .q(so_s1));

    clock_core dut (
        .clk(clk),
        .cmd(cmd),
        .digits(digits)
    );

    integer cmd_fd = 0;
    integer frame_fd;
    integer n;
    integer plus_ret;
    integer vcd_en = 0;
    reg [2047:0] cmd_path;
    reg [2047:0] disp_path;
    reg [2047:0] line;
    reg [63:0]   key;

    // Icarus 13 не сбрасывает буфер $fflush() на файловом дескрипторе,
    // поэтому кадр пишется в свежеоткрытый файл и закрывается: $fclose
    // гарантированно выталкивает строку в FIFO.
    task write_frame;
        begin
            frame_fd = $fopen(disp_path, "w");
            if (frame_fd != 0) begin
                $fdisplay(frame_fd, "S %02h %02h %02h %02h %02h %02h",
                          so_h10.seg, so_h1.seg, so_m10.seg,
                          so_m1.seg,  so_s10.seg, so_s1.seg);
                $fclose(frame_fd);
            end
        end
    endtask

    // Одна команда = один такт = один кадр. Кадр пишется здесь же,
    // чтобы не зависеть от порядка запуска initial-процессов в vvp.
    task step(input [1:0] op);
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
