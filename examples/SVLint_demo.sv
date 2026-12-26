// SVLint · SystemVerilog 练习。故意含错，请勿加入工程编译。
// 每一段只需当前文件即可检查。执行 :SVLintList 查看定位和规则编号。

module demo_types;
    typedef struct packed {
        logic valid;
        logic [7:0] data;
    } header_t;
    header_t hdr;
    logic ok;
    assign ok = hdr.vaild;             // E 02.04  改为 valid

    typedef enum logic [1:0] {
        IDLE = 0,
        BUSY = 1,
        DONE = 1                       // E 02.05  与 BUSY 重复
    } state_t;
    state_t state;
    always_comb state = 2'd0;         // E 02.06  用 IDLE

    int a[2], b[3];
    initial a = b;                    // E 02.07  固定数组长度不同
endmodule

module demo_writers(input logic clk, a, b, output logic q);
    always_ff @(posedge clk) begin
        q <= 0;
        if (a) q <= 1;                // 同一过程按顺序覆盖，不报多驱
        if (b) q <= 0;
    end
    always_ff @(posedge clk)
        q <= a;                       // E 05.01  第二个写入过程
endmodule

module demo_time(input logic clk, a, output logic q, y);
    always_comb begin
        #1 y = a;                     // E 06.01  组合过程不能等待
    end
    always_ff @(posedge clk) begin    // E 06.02  两个独立事件控制
        @(posedge clk) q <= a;
    end
endmodule

module demo_decode_sv(input logic [2:0] op, output logic y);
    always_comb begin
        case (op)
            3'b001: y = 1;
            3'd1:   y = 0;            // W 07.03  与上一标签数值相同
            4'd8:   y = 1;            // W 07.04  超出选择量范围
            default: y = 0;
            default: y = 1;           // E S14  同一个 case 只能有一个 default
        endcase
    end
endmodule

module demo_precision(input logic [11:0] a, input logic [7:0] b,
                      output logic [7:0] x, y, z, output logic hit);
    assign x = a;                     // W 04.01  12 位截为 8 位
    assign y = b >> 8;                // W 04.11  原位全部移出
    assign z = b / 0;                 // W R13    常量除零
    assign hit = a == b;              // W 04.06  操作数宽度不同
endmodule

module demo_usage(input logic data, input logic unused_i, // W 05.07
                  output logic unconnected_o, undriven_o, // W 05.05  仅 undriven_o 无驱动
                  output logic y);
    logic spare;                      // W 05.10  无读写
    logic dangling;                   // W 05.04  只读
    logic discarded;                  // W 05.08  只写
    assign discarded = data;
    assign y = dangling;

    dff u_dff0(
        .clk(clk),                    // E P09  当前模块未声明 clk
        .resetn(resetn),              // E P09  当前模块未声明 resetn
        .out(unconnected_o)           // 已声明，连接方向由子模块决定
    );
endmodule

module demo_port_comma(
    input  logic clk                  // E P10  此处漏写逗号
    input  logic resetn,
    output logic q
);
    // 补上逗号后，两个输入都已声明。额外输出可显式悬空。
    dff u_dff1(.clk(clk), .resetn(resetn), .out(q), .out_n());
endmodule

// 对照组。分段互不重叠，异步复位和时钟属于同一个事件控制。
module demo_clean(input logic clk, rst_n, input logic [3:0] d,
                  output logic [3:0] q, output wire [3:0] y);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) q <= '0;
        else q <= d;
    end
    assign y[1:0] = q[1:0];
    assign y[3:2] = q[3:2];
endmodule
