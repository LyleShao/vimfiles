// SVLint 练习 | Verilog-2001 | 故意保留错误，请勿加入工程编译。
// 打开后执行 :SVLintList 查看全部问题。修复一处并保存，观察标记变化。
// E 表示语法错误，W 表示需要检查的写法。每个模块可独立练习。

// 01  组合逻辑
module demo_mux(input [3:0] a, b, input sel, output [3:0] y);
    wire [3:0] data                // E1  声明末尾缺少分号
    assign data = sel ? a : b;
    assign y = (data ^ 4'hF));    // E2  多了一个右圆括号
endmodule

// 02  分支覆盖
module demo_decode(input [1:0] op, output reg [3:0] y);
    always @* begin
        y = 4'b0000;
        case (op)                 // W1  建议补上 default 分支
            2'd0: y = 4'b0001;
            2'd1: y = 4'b0010;
            2'd2: y = 4'b0100;
        endcase
    end
endmodule

// 03  拼接与位选择
module demo_swap(input [7:0] d, output [7:0] q);
    assign q = {d[3:0], d[7:4};   // E3  在右花括号前补上 ]
endmodule

// 04  时序逻辑
module demo_ff(input clk, rst_n, d, output reg q);
    always @(posedge clk or negedge rst_n) begin  // E4  在 endmodule 前补上 end
        if (!rst_n)
            q <= 1'b0;
        else
            q <= d                // E5  非阻塞赋值末尾缺少分号
endmodule

// 05  字符串与条件编译
module demo_log;
    // E6  在 hello 后补上结束双引号
    localparam MSG = "hello;
endmodule

`endif  // E7  多余的条件编译结束指令，删除本行

// 06  块注释放在最后，避免遮住前面的示例。
/* E8  在本行末尾补上星号和斜杠，结束注释。
