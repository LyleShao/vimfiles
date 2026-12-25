# SVLint.vim 使用说明

[SVLint.vim](./SVLint.vim) 是一个纯 VimScript 的 Verilog / SystemVerilog 单文件检查插件。默认在打开已有文件和保存后自动检查，支持 `.v`、`.vh`、`.sv`、`.svh`，无需安装外部工具。已在 Windows Vim 9.2 上测试。

## 快速上手

将 `SVLint.vim` 放到 `D:\Vim\vimfiles\plugin\` 并重启 gVim。已安装时无需重复复制。运行 `:echo exists(':SVLint')`，返回 `2` 表示命令可用。

新建 `demo.vh`，写入以下内容并执行 `:w`。

```verilog
`ifndef DEMO_VH
`define DEMO_VH
`define DATA_WIDTH 32
```

第一行左侧应出现红底白字 **E**。在普通模式下将光标移到第一行的任意位置，即可看到“条件编译缺少 endif”。在文件末尾另起一行补上 `` `endif ``，再次保存，确认标记消失。

## 查看检查结果

- **红底白字 E** 表示发现疑似语法错误，例如括号未配对或漏写分号。**黄底黑字 W** 表示需要人工确认，例如 case 缺少 default 分支。
- 同一行有多条问题时，左侧优先显示 E，光标移到该行可查看全部原因。无需点击图标。
- 编辑时保留上次检查结果。插入或删除上方的行时，标记和提示随代码行移动。插入模式下暂时隐藏弹窗，回到普通模式后可查看。
- 即使已经修复问题，原标记也可能保留到下次保存。保存后统一刷新，或执行 `:SVLint` 立即检查未保存的改动。新建空文件时，首次自动检查在第一次保存后执行。
- 执行 `:SVLintList` 按标记的当前位置生成并打开位置列表，按回车跳到对应代码行。用 `:lnext` 和 `:lprevious` 前后跳转，`:lclose` 关闭列表。列表保留生成时的结果，重新检查后需再次执行 `:SVLintList` 刷新。

## 命令

| 命令 | 作用 |
| --- | --- |
| `:SVLint` | 立即检查当前缓冲区，包含未保存的修改 |
| `:SVLintList` | 列出最近一次检查发现的问题 |
| `:SVLintClear` | 清除当前缓冲区的标记和提示，保留自动检查设置 |
| `:SVLintDisable` | 关闭当前缓冲区的自动检查并清除标记，仍可手动检查 |
| `:SVLintEnable` | 启用当前缓冲区的检查并立即检查一次 |

## 检查规则

所有规则默认开启。第一列的名称可直接用于 `g:svlint_rules`。

| 规则名 | 级别 | 检查内容 |
| --- | --- | --- |
| `bracket_match` | E | 圆括号、方括号、花括号是否配对 |
| `block_match` | E | `module/endmodule`、`begin/end`、`case/endcase`、`generate/endgenerate`、函数和任务等结构是否配对 |
| `ifdef` | E | 条件编译指令是否缺少对应的开始或结束指令 |
| `comment` | E | 块注释是否缺少 `*/` |
| `string` | E | 字符串是否缺少结束双引号 |
| `missing_semicolon` | E | 简单赋值或声明等语句是否可能漏写分号 |
| `blocking_in_ff` | W | `always_ff` 中是否使用阻塞赋值 `=` |
| `nonblocking_comb` | W | `always_comb` 中是否使用非阻塞赋值 `<=` |
| `case_default` | W | `case`、`casex`、`casez` 是否缺少 `default` 分支 |

## 可选配置

默认配置即可使用。需要调整时，将相应设置写入 `D:\Vim\_vimrc`，重启 gVim 生效。

```vim
" 以下三个开关默认均为 1，设为 0 可关闭
let g:svlint_enable = 1
let g:svlint_check_on_save = 1
let g:svlint_show_popup = 1

" 示例：仅关闭 case 缺少 default 的警告，其他规则保持开启
let g:svlint_rules = {'case_default': 0}
```

`g:svlint_enable` 控制各缓冲区默认是否启用自动检查，当前缓冲区的启用或禁用命令可覆盖它。若将 `g:svlint_check_on_save` 设为 `0`，即使执行 `:SVLintEnable`，后续保存也不会自动检查。此设置不影响打开文件时的检查。关闭弹窗或 Vim 不支持弹窗时，原因会显示在底部命令行。

## 检查范围与排查

插件按文件扩展名筛选，只扫描当前缓冲区。它不展开宏、不读取被包含的头文件，也不解析跨文件依赖。复杂条件编译、跨行语句和特殊语法可能误报或漏报。位宽、端口连接和多驱动等问题仍需用工程编译或专用检查工具确认。

如果有检查结果却看不到行号左侧的标记，可执行 `:setlocal signcolumn=auto`。如果更新后行为未变，可执行 `:verbose command SVLint` 查看实际加载的脚本路径。插件有重复加载保护，多个目录中存在同名副本时，先加载的版本生效。
