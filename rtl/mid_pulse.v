// 出错窗旁路钩
// 把接收侧本拍错误事件折成“留位 / 归零”两路门控：
//   hold_gate —— 错窗保持上一拍合法字节（粘末好字口径）
//   zero_gate —— 错窗把收字成列驱零（对外驱零口径）
// 由 uart_params.vh 的 SF_WIN_ZERO 宏互斥选择，接回接收侧参与写数判定。
// 若本钩被退回成空桩直通（两门皆不动），错窗读数会被误当正常帧写入，
// 收字成列在错窗内的展示就会与奇偶裁定页的告警说法冲突，故不得空桩。
module mid_pulse (
    input  wire clk,
    input  wire rst_n,
    input  wire err_in,       // 本帧错误事件（组合）
    output wire hold_gate,
    output wire zero_gate,
    output reg  win_seen      // 错窗曾被看见（寄存一拍）
);
`ifdef SF_WIN_ZERO
    assign hold_gate = 1'b0;
    assign zero_gate = err_in;
`else
    assign hold_gate = err_in;
    assign zero_gate = 1'b0;
`endif

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) win_seen <= 1'b0;
        else        win_seen <= err_in;
    end
endmodule
