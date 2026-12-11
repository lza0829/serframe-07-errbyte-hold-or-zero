`include "uart_params.vh"
// 接收采样：找下降起位后中位采样
//
// 收字成列口径（对外唯一可观测的 data）：
//   正常无错帧 —— 一律写回本拍字节，不受任何口径开关影响；
//   出错帧     —— 由出错窗旁路钩 mid_pulse 折出的两门决定：
//                  hold_gate 有效 → 保留出错前最后一拍合法字节（粘末好字，不得清零）；
//                  zero_gate 有效 → 本拍读数归零（对外驱零，不得挂旧字节冒充成功）。
// 两门互斥，由 uart_params.vh 的宏选择；钩若被退回成直通（两门皆不动），
// 出错帧会被误当正常帧写坏字节，故钩必须实装并接回此处。
module uart_rx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tick,
    input  wire       line_in,
    input  wire       use_parity,
    input  wire       expect_odd,
    output reg        busy,
    output reg [7:0]  data,
    output reg        frame_err,
    output reg        parity_err,
    output reg        done
);
    reg [3:0] state;
    reg [7:0] shift;
    reg [3:0] bit_idx;
    reg       sample_par;

    localparam S_IDLE  = 4'd0;
    localparam S_START = 4'd1;
    localparam S_DATA  = 4'd2;
    localparam S_PAR   = 4'd3;
    localparam S_STOP  = 4'd4;

    wire calc_par = expect_odd ? ~(^shift) : ^(shift);

    wire stop_bad  = (line_in != 1'b1);
    wire par_bad   = use_parity & (sample_par != calc_par);
    wire start_bad = (state == S_START) && tick && line_in;
    wire stop_evt  = (state == S_STOP)  && tick;
    wire frame_bad = stop_evt && (stop_bad | par_bad);
    wire err_evt   = start_bad | frame_bad;

    wire hold_gate, zero_gate, win_seen;

    // 出错窗旁路钩：实装折返，非空桩直通（口径由 uart_params.vh 的宏决定）
    mid_pulse u_mid (
        .clk(clk), .rst_n(rst_n),
        .err_in(err_evt), .hold_gate(hold_gate),
        .zero_gate(zero_gate), .win_seen(win_seen)
    );

    wire in_win = hold_gate | zero_gate;
    wire kill   = zero_gate & ~hold_gate;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            busy       <= 1'b0;
            data       <= 8'h00;
            frame_err  <= 1'b0;
            parity_err <= 1'b0;
            done       <= 1'b0;
            shift      <= 8'h00;
            bit_idx    <= 4'd0;
            sample_par <= 1'b0;
        end else begin
            done <= 1'b0;
            case (state)
                S_IDLE: begin
                    busy <= 1'b0;
                    if (!line_in) begin
                        busy    <= 1'b1;
                        bit_idx <= 4'd0;
                        state   <= S_START;
                    end
                end
                S_START: if (tick) begin
                    // 中位应仍为低
                    if (line_in) begin
                        frame_err <= 1'b1;
                        // 起位采样错：同一套口径，留旧字节或驱零
                        if (in_win) data <= kill ? 8'h00 : data;
                        busy      <= 1'b0;
                        state     <= S_IDLE;
                    end else state <= S_DATA;
                end
                S_DATA: if (tick) begin
                    shift <= {line_in, shift[7:1]};
                    if (bit_idx == 4'd7) begin
                        bit_idx <= 4'd0;
                        state   <= use_parity ? S_PAR : S_STOP;
                    end else bit_idx <= bit_idx + 1'b1;
                end
                S_PAR: if (tick) begin
                    sample_par <= line_in;
                    state      <= S_STOP;
                end
                S_STOP: if (tick) begin
                    frame_err  <= stop_bad;
                    parity_err <= par_bad;
                    // 错窗：按钩门控留旧/驱零；无错：写本拍字节
                    if (in_win) data <= kill ? 8'h00 : data;
                    else        data <= shift;
                    done  <= 1'b1;
                    busy  <= 1'b0;
                    state <= S_IDLE;
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
