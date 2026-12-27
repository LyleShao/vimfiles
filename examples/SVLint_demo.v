// SVLint 练习 | Verilog-2001 | 故意保留错误，请勿加入工程编译。
// 打开后执行 :SVLintList 查看全部问题。修复一处并保存，观察标记变化。
// E 表示错误，W 表示需要复核。规则编号和示例说明见 ../plugin/SVLint.md。

// 01  组合逻辑
module demo_mux(input [3:0] a, b, input sel, output [3:0] y);
    wire [3:0] data                // S01  声明末尾缺少分号
    assign data = sel ? a : b;
    assign y = (data ^ 4'hF));    // S02  多了一个右圆括号
endmodule

// 02  分支覆盖
module demo_decode(input [1:0] op, output reg [3:0] y);
    always @* begin
        y = 4'b0000;
        case (op)                 // 07.01  建议补上 default 分支
            2'd0: y = 4'b0001;
            2'd1: y = 4'b0010;
            2'd2: y = 4'b0100;
        endcase
    end
endmodule

// 03  拼接与位选择
module demo_swap(input [7:0] d, output [7:0] q);
    assign q = {d[3:0], d[7:4};   // S02  在右花括号前补上 ]
endmodule

// 04  时序逻辑
module demo_ff(input clk, rst_n, d, output reg q);
    always @(posedge clk or negedge rst_n) begin  // 01.06  在 endmodule 前补上 end
        if (!rst_n)
            q <= 1'b0;
        else
            q <= d                // S01  非阻塞赋值末尾缺少分号
endmodule

// 05  字符串与条件编译
module demo_log;
    // 01.04b  在 hello 后补上结束双引号
    localparam MSG = "hello;
endmodule

`endif  // 01.03  多余的条件编译结束指令，删除本行

// 06  两条 assign 在位 2 重叠。把第一条改为 y[1:0] = a[1:0] 即可。
module demo_drivers(input [2:0] a, input [1:0] b, output [3:0] y);
    assign y[2:0] = a;
    assign y[3:2] = b;           // M03a  W，只标出重叠的 y[2]
endmodule

// 07  进制、常量位宽与事件
module demo_events(input a, b, output reg y);
    localparam BAD_DIGIT = 4'b1021;  // C01–C05  E，二进制中出现 2
    localparam TRUNCATED = 4'd16;    // 04.03  W，至少要 5 位
    always @(a) y = a & b;          // 06.05  W，遗漏 b，可改为 @*
endmodule

// 08  实例连接。两次连接同一输入端口。
module demo_instance(input a, b, output y);
    demo_events u_events (
        .a(a),
        .a(b),                    // 10.02  E，改为 .b(b)
        .y(y)
    );
endmodule

// 09  生成循环必须使用 genvar，普通过程循环仍可使用 integer。
module demo_gen(input [3:0] a, output [3:0] y);
    integer i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : g_bit  // G04  E，修改上一处声明
            assign y[i] = a[i];
        end
    endgenerate
endmodule

// 10  Verilog-95 写法。端口方向和 reg 类型分开声明，q_o 合法。
module demo_names(clk, d_i, q_o);
    input clk, d_i;
    output q_o;
    reg q_o;
    always @(posedge clk) begin
        q_o <= d_i;
        qcc <= d_i && clk;        // D14  E，需在模块内声明 reg qcc
    end
    assign qcm = d_i && q_o;      // D14  E，需在模块内声明 wire qcm
    dff u_dff(.clk(clke),         // P09  E，改为已声明的 clk
              .d(d_i), .q());
endmodule

// 11  改为 module demo_bad_header #(parameter DW = 8) ( ... );
module #()                        // S22  E，模块名应放在 # 前
demo_bad_header(
    parameter DW = 8;             // S23  E，参数不能写在端口列表内
    input wire [DW-1:0] d,
    output wire [DW-1:0] q
);
    assign q = d;
endmodule

// 12  块注释放在最后，避免遮住前面的示例。
/* 01.04a  在本行末尾补上星号和斜杠，结束注释。
