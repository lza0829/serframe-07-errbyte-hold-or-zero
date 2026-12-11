// 粘灯旁路钩：不是直通，随错窗收字口径改变“灯的记忆”。
//   粘末好字口径（hold）→ 错窗后保持亮灯，直到复位（记住发生过错窗）；
//   对外驱零口径（zero）→ 错窗当拍亮一拍即落灯（不挂陈旧告警）。
// 由 uart_params.vh 的 SF_WIN_ZERO 宏选择，与收字成列同源，二者不得各说各话。
module sticky_err (
    input  wire clk,
    input  wire rst_n,
    input  wire err_pulse,
    input  wire clear,
    output reg  sticky
);
`ifdef SF_WIN_ZERO
    // 对外驱零：灯只在出错当拍亮，下一拍落灯
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)         sticky <= 1'b0;
        else if (clear)     sticky <= 1'b0;
        else if (err_pulse) sticky <= 1'b1;
        else                sticky <= 1'b0;
    end
`else
    // 粘末好字：灯在出错后保持，直到 clear 或复位
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)         sticky <= 1'b0;
        else if (clear)     sticky <= 1'b0;
        else if (err_pulse) sticky <= 1'b1;
        else                sticky <= sticky;
    end
`endif
endmodule
