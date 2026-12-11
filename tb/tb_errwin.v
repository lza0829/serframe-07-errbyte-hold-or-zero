`timescale 1ns/1ps
`include "uart_params.vh"
// 错窗收字台：直接在外线上按节拍灌帧，按成因注入错，观测收字成列在错窗里的形态。
// 驱动时序与发送模块一致：起位立即拉低，其后每位在 tick 沿以非阻塞更新，
// 接收侧在同一 tick 沿采到前一电平。
//
// 口径由编译宏 SF_WIN_ZERO 选择（定义 = 对外驱零，未定义 = 粘末好字），
// 由 scripts/run_errwin.sh 依当前策略注入。全程同一套口径，四类错因不得改口。
module tb_errwin;
    localparam integer DIV = `SF_BAUD_DIV;
`ifdef SF_WIN_ZERO
    localparam integer WIN_ZERO = 1;
`else
    localparam integer WIN_ZERO = 0;
`endif

    reg clk, rst_n;
    reg [7:0] line_reg;
    reg start;
    reg [7:0] dinb;
    reg use_par, odd_mode;

    wire line_out, tx_busy, tx_done, rx_busy, rx_done, ferr, perr, brk, sticky;
    wire [7:0] dout;

    uart_top dut (
        .clk(clk), .rst_n(rst_n), .tx_start(start), .tx_data(dinb),
        .use_parity(use_par), .odd_mode(odd_mode), .loopback(1'b0),
        .ext_line_in(line_reg[0]),
        .line_out(line_out), .tx_busy(tx_busy), .tx_done(tx_done),
        .rx_data(dout), .rx_busy(rx_busy), .rx_done(rx_done),
        .frame_err(ferr), .parity_err(perr), .break_seen(brk), .sticky(sticky)
    );

    initial clk = 0;
    always #1 clk = ~clk;

    integer errors;

    // 等到下一个节拍沿（tick 高一拍）
    task wait_tick;
        begin
            @(posedge clk);
            while (dut.tick !== 1'b1) @(posedge clk);
        end
    endtask

    // 一帧：起位立即低；随后每位在节拍沿非阻塞更新
    task drive_frame(
        input [7:0] d,
        input inject_par,
        input par_level,
        input inject_stop,
        input stop_level
    );
        integer i;
        begin
            line_reg[0] = 1'b0;               // 起位立即拉低
            wait_tick;                        // T0：起位中位
            for (i = 0; i < 8; i = i + 1) begin
                line_reg[0] <= d[i];
                wait_tick;
            end
            line_reg[0] <= inject_par ? par_level : (^(d));
            wait_tick;
            line_reg[0] <= inject_stop ? stop_level : 1'b1;
            wait_tick;
            line_reg[0] <= 1'b1;
            wait_tick;
            repeat (DIV) @(posedge clk);
        end
    endtask

    task expect_rx(input [7:0] exp, input [255:0] tag);
        begin
            if (dout !== exp) begin
                $display("ERRWIN_FAIL %0s got=%h exp=%h wz=%0d fe=%b pe=%b",
                         tag, dout, exp, WIN_ZERO, ferr, perr);
                errors = errors + 1;
            end else begin
                $display("ERRWIN_OK %0s dout=%h wz=%0d fe=%b pe=%b",
                         tag, dout, WIN_ZERO, ferr, perr);
            end
        end
    endtask

    task seed_good(input [7:0] good);
        begin
            drive_frame(good, 1'b0, 1'b0, 1'b0, 1'b1);
            if (dout !== good || ferr || perr) begin
                $display("ERRWIN_FAIL seed got=%h exp=%h fe=%b pe=%b",
                         dout, good, ferr, perr);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        errors = 0;
        rst_n = 0; start = 0; dinb = 0; use_par = 1; odd_mode = 0;
        line_reg = 8'h01;   // 线上默认高（bit0 = 1）
        repeat (4) @(negedge clk);
        rst_n = 1;
        repeat (2) @(negedge clk);

        // ---- 干净对照：无错帧必须写回本拍字节 ----
        seed_good(8'hC3);
        $display("ERRWIN_CLEAN dout=%h wz=%0d fe=%b pe=%b", dout, WIN_ZERO, ferr, perr);
        if (dout !== 8'hC3 || ferr || perr) begin
            $display("ERRWIN_FAIL clean got=%h fe=%b pe=%b", dout, ferr, perr);
            errors = errors + 1;
        end

        // ---- 奇偶错：先种好字 A5，再发同数据但校验位翻转的帧 ----
        seed_good(8'hA5);
        drive_frame(8'hA5, 1'b1, ~(^8'hA5), 1'b0, 1'b1);
        if (!perr) begin $display("ERRWIN_FAIL parity not flagged"); errors=errors+1; end
        expect_rx(WIN_ZERO ? 8'h00 : 8'hA5, "parity");

        // ---- 止位错：先种好字 3C，再发同数据但止位拉低的帧 ----
        seed_good(8'h3C);
        drive_frame(8'h3C, 1'b0, 1'b0, 1'b1, 1'b0);
        if (!ferr) begin $display("ERRWIN_FAIL stop not flagged"); errors=errors+1; end
        expect_rx(WIN_ZERO ? 8'h00 : 8'h3C, "stop");

        // ---- 起位采样错：种好字 96，起位中位拉高（不成帧）----
        seed_good(8'h96);
        line_reg[0] = 1'b0;                    // 起位拉低
        repeat (DIV/2) @(posedge clk);
        line_reg[0] <= 1'b1;                   // 中位抬回高，制造起位采样错
        repeat (DIV*4) @(posedge clk);
        if (!ferr) begin $display("ERRWIN_FAIL start not flagged"); errors=errors+1; end
        expect_rx(WIN_ZERO ? 8'h00 : 8'h96, "start");

        // ---- 连续两拍错：先种好字 5A，再连发两帧奇偶错 ----
        seed_good(8'h5A);
        drive_frame(8'h5A, 1'b1, ~(^8'h5A), 1'b0, 1'b1);
        expect_rx(WIN_ZERO ? 8'h00 : 8'h5A, "double1");
        drive_frame(8'h5A, 1'b1, ~(^8'h5A), 1'b0, 1'b1);
        expect_rx(WIN_ZERO ? 8'h00 : 8'h5A, "double2");

        // ---- 邻签槽位无错传输的收字记录不得被错窗改写 ----
        seed_good(8'hA5);
        drive_frame(8'hA5, 1'b1, ~(^8'hA5), 1'b0, 1'b1);   // 一帧错窗
        begin : neighbor
            reg [7:0] keep;
            keep = dout;
            // 错窗之后来一帧干净的邻签字节 0x77，收字须回到 0x77
            drive_frame(8'h77, 1'b0, 1'b0, 1'b0, 1'b1);
            if (dout !== 8'h77 || ferr || perr) begin
                $display("ERRWIN_FAIL neighbor got=%h fe=%b pe=%b", dout, ferr, perr);
                errors = errors + 1;
            end else
                $display("ERRWIN_OK neighbor dout=%h", dout);
        end

        // ---- 粘灯旁路钩须与口径同源：hold 保灯，zero 落灯 ----
        begin : sticky_chk
            reg stick_after_err;
            seed_good(8'h5A);
            drive_frame(8'h5A, 1'b1, ~(^8'h5A), 1'b0, 1'b1);  // 一帧错窗
            repeat (DIV*2) @(posedge clk);
            stick_after_err = sticky;
            drive_frame(8'hC3, 1'b0, 1'b0, 1'b0, 1'b1);       // 一帧干净
            repeat (DIV*2) @(posedge clk);
            if (WIN_ZERO) begin
                if (sticky !== 1'b0) begin
                    $display("ERRWIN_FAIL sticky zero stale=%b", sticky);
                    errors = errors + 1;
                end else
                    $display("ERRWIN_OK sticky zero dropped");
            end else begin
                if (sticky !== 1'b1) begin
                    $display("ERRWIN_FAIL sticky hold dropped=%b", sticky);
                    errors = errors + 1;
                end else
                    $display("ERRWIN_OK sticky hold kept");
            end
            // 错窗当拍灯须亮（两种口径都亮在当拍）
            if (!stick_after_err) begin
                $display("ERRWIN_FAIL sticky not lit in window");
                errors = errors + 1;
            end
        end

        if (errors == 0) $display("TB_PASS errwin");
        else             $display("TB_FAIL errwin errors=%0d", errors);
        $finish;
    end

    // 看门狗
    initial begin
        #(DIV*4*400);
        $display("TB_FAIL errwin timeout");
        $finish;
    end
endmodule
