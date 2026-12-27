# automatic.vim 使用与二次开发指南

[automatic.vim](./automatic.vim) 是基于 [HonkW93/automatic-verilog](https://github.com/HonkW93/automatic-verilog) 整合的单文件 Vimscript 插件。它读取 Verilog 源码，在当前缓冲区生成例化、参数和信号声明，也提供层次树、代码模板、注释和字符时序图。本文以 `D:\Vim\vimfiles\plugin\automatic.vim` 开发版为准。

[快速上手](#快速上手) · [自动生成与清除](#自动生成与清除) · [模块搜索与层次树](#模块搜索与层次树) · [编辑工具](#编辑工具) · [配置](#配置) · [故障排查](#故障排查) · [二次开发](#二次开发) · [回归测试](#回归测试) · [更新与发布](#更新与发布)

## 快速上手

插件入口检查 Vim 7.3 及以上版本。本机使用 Windows Vim 9.2。默认功能无需 Python、仿真器或外部模板目录。端口和位宽通过文本分析得到，复杂的宏、接口和表达式需要人工复核。

1. 在 Vim 中执行 `:edit D:/Vim/vimfiles/examples/automatic/automatic_demo.v`，打开[四实例练习](../examples/automatic/automatic_demo.v)。
2. 按 `Esc`、`gg`，输入 `/START` 并回车。光标应落在 A、B 两组之间。
3. 依次按 `Shift+F3`、`Shift+F4`、`Shift+F5`。对照[单个模式结果](../examples/automatic/one.v.txt)，A 组保持原样，B 组第一个实例补齐端口并引用同名参数，第二个实例填入子模块的参数默认值。
4. 只想补齐剩余实例时，执行下面三行。对照[全文模式结果](../examples/automatic/all.v.txt)，四个实例都应连接 `clk`、`rst_n`、`en`，手写的 `din` 和 `dout` 保持原样。

```vim
:call AutoInst(1)
:call AutoPara(1)
:call AutoParaValue(1)
```

**生成和清除都会改动当前缓冲区。** 保存前检查差异。普通模式下用 `u` 逐步撤销。仅在确认可以丢弃当前文件全部未保存修改时才使用 `:edit!`。完整练习见[示例说明](../examples/automatic/README.md)。

## 自动生成与清除

### 快捷键与标记

在普通模式下使用下列快捷键。表中函数可用 `:call 函数名(参数)` 执行。若终端无法区分 Shift 功能键，可直接调用函数或使用 gVim 的 **Verilog** 菜单。

| 快捷键 | 生成函数 | 源码标记 | 清除函数 |
| --- | --- | --- | --- |
| Shift+F2 | `AutoArg()` | `/*autoarg*/` | `KillAutoArg()` |
| Shift+F3 | `AutoInst(0)` | `/*autoinst*/` | `KillAutoInst(0)` |
| Shift+F4 | `AutoPara(0)` | `/*autoinstparam*/` | `KillAutoPara(0)` |
| Shift+F5 | `AutoParaValue(0)` | `/*autoinstparam_value*/` | `KillAutoPara(0)` |
| Shift+F6 | `AutoReg()` | `/*autoreg*/` | `KillAutoReg()` |
| Shift+F7 | `AutoWire()` | `/*autowire*/` | `KillAutoWire()` |
| Shift+F8 | `AutoDef()` | `/*autodef*/` | `KillAutoDef()` |

- **One（0）** 从光标所在行的行首向下找第一个对应标记，不回绕。光标放在实例后面时可能处理下一个实例。重复按键通常会再次更新同一个标记。
- **All（1）** 从文件开头处理当前缓冲区里同类标记。其他文件用于查找模块定义，工作区内的其他例化不会被批量改写。
- **无参数函数** 从文件顶部处理首个对应标记。建议每个练习文件只放一个待生成的顶层模块。
- **清除参数** 由 `KillAutoPara` 统一处理两种参数标记。`KillAutoPara(0)` 会命中向下最近的任一种，`KillAutoPara(1)` 会处理两种标记的全部实例。
- **Shift+F1** 调用 `ToggleAutoVerilogAll()`，依次运行 AutoInst、AutoPara、AutoParaValue、AutoArg、AutoDef、AutoReg、AutoWire。当前切换和清除逻辑有缺陷，且会触发 AutoArg 的 95 模式检查。日常使用建议按上表分别调用，尤其不要依赖再次按键批量撤销。

### 端口连接与参数传递

以 [atv_channel.v](../examples/automatic/atv_channel.v) 为例，把需要保留的连接放在自动标记之前，注意手写项与生成项之间的逗号。

```verilog
atv_channel #(/*autoinstparam*/)
u_named_b (
    .din  (data_b),
    .dout (named_b),
    /*autoinst*/);
```

`AutoInst` 根据子模块端口补全剩余连接，默认按信号同名连接。启用 `keep_chg` 后，重生成时会尝试保留自动区域中已修改的连接。需要固定的映射优先写在标记上方。

| 选项 | 生成片段（省略对齐空格） | 适合场景 |
| --- | --- | --- |
| `AutoPara` | `.RESET_VALUE(RESET_VALUE)` | 上层已有同名参数，希望修改上层时子模块跟随 |
| `AutoParaValue` | `.RESET_VALUE(8'h00)` | 需要把子模块默认表达式显式写入例化 |

**当前没有实现例化注释 `AUTO_TEMPLATE` 的端口映射。** 即使写入该注释，AutoInst 也不会据此把 `clk` 改接到 `sys_clk`。可先手写 `.clk(sys_clk),`，再放 `/*autoinst*/`。下文的 AutoTemplate 用于创建新文件。

### 端口列表与内部声明

**AutoArg 只用于 Verilog-95 风格的分离声明。** 在[端口练习](../examples/automatic/atv_ports.v)中，`input`、`output` 写在模块头之后。先执行 `:let g:atv_autoinst_95_support = 1`，再按 Shift+F2。练习后恢复原值，默认是 `0`。该开关也影响其他功能读取端口的范围。

```verilog
// Verilog-95，AutoArg 将 a、y 填进圆括号
module legacy (/*autoarg*/);
    input a;
    output y;
    assign y = a;
endmodule

// ANSI 风格，端口已声明在圆括号内，无需 AutoArg
module modern (input wire a, output wire y);
    assign y = a;
endmodule
```

| 练习 | 操作 | 检查结果 |
| --- | --- | --- |
| [atv_signals.v](../examples/automatic/atv_signals.v) | Shift+F6 再 Shift+F7 | 根据过程赋值生成 `reg accepted_q`，根据连续赋值生成 `wire accept` |
| [atv_define.v](../examples/automatic/atv_define.v) | Shift+F8 | 同一区域生成 `reg level_q` 和 `wire rising` |

AutoWire 还会分析实例连接。AutoDef 适合把两类声明放在一起，AutoReg 和 AutoWire 适合分区放置。保留插件生成的起止注释，将人工维护的声明放在自动区域外。

## 模块搜索与层次树

### 跨目录搜索

`g:atv_crossdir_mode` 决定例化、参数、线网分析和层次树如何查找子模块。先保存被引用的子模块，插件读取的是磁盘上的源文件。

| 模式 | 设置 | 用法 |
| --- | --- | --- |
| 目录扫描 | `0`（默认） | 未指定目录时从 Vim 当前工作目录递归搜索，可用 `:pwd` 查看 |
| Filelist | `1` | 读取 `.f` 文件。固定文件时设置 `g:atv_crossdir_flist_browse = 0` 和 `g:atv_crossdir_flist_file` |
| Tags | `2` | 读取已有索引。固定文件时设置 `g:atv_crossdir_tags_browse = 0` 和 `g:atv_crossdir_tags_file` |

同目录工程可在顶层文件加入以下两行。`%:p:h` 展开为当前文件所在目录，第二行禁止递归，避免扫描无关文件。

```verilog
// verilog-library-directories:("%:p:h")
// verilog-library-directories-recursive:0
```

也可通过 `verilog-library-files` 指定文件，或通过 `verilog-library-flags` 提供 `-y`、`-v`、`+incdir+`、`-I`、`+libext+` 等选项。相同文件名可能只保留先扫描到的文件。遇到错连时，先缩小搜索目录，再核对模块定义。

### RtlTree

用 `:RtlTree` 切换当前文件的层次树，用 `:RtlTree top.v` 指定顶层文件。打开主练习时应能看到四个 `atv_channel` 实例。

| 树窗口操作 | 作用 |
| --- | --- |
| `Enter` | 折叠或展开当前节点 |
| `i` / 鼠标单击 | 跳到父模块中的例化位置 |
| `o` / `s` | 打开模块定义 / 分屏打开定义 |
| 鼠标双击 | 折叠或展开并打开定义 |
| `r` / `?` / `q` | 刷新 / 切换帮助 / 关闭 |

## 编辑工具

以下按键使用默认 `<Leader>`，即反斜杠 `\`。已设置 `mapleader` 时替换第一个字符。在 [atv_edit.v](../examples/automatic/atv_edit.v) 中可逐项练习。

### 文件头、注释与模板

| 按键或入口 | 功能 |
| --- | --- |
| `\hd` | 插入文件头，包含项目信息、作者、时间、文件名、说明和修改记录 |
| 普通模式 `\//` | 切换当前行带作者和日期的注释 |
| 可视模式 `\//` | 给选区添加或移除多行注释边界 |
| `\/e` | 在当前行末追加作者、日期和注释前缀 |
| `\/b` | 本地新增的 AddCommentBlock。在下一行插入三行注释，上下各 60 个等号，中间保留 `// `，光标落在第 3 列 |
| `\al` | 在当前行前插入时钟上升沿、复位上升沿的 always 模板 |
| **Verilog → Code → Always@** | 可选下面六种 always 模板 |

| 模板键 | 敏感列表 | 模板键 | 敏感列表 |
| --- | --- | --- | --- |
| `albpp` | `posedge clk or posedge rst` | `albpn` | `posedge clk or negedge rst_n` |
| `albnn` | `negedge clk or negedge rst_n` | `albp` | `posedge clk` |
| `albn` | `negedge clk` | `alb` | `*` |

- 保存 `.v` 或 `.sv` 时，插件会检查前 10 行并更新首个匹配 `// Last Modified` 的时间。另有保存 `*.vim` 时检查第 5 行修改时间的自动命令。
- **AutoTemplate** 默认关闭。开启 `g:atv_snippet_att_en` 后，新建 `.v` 文件会插入文件头、时间单位和模块骨架。内嵌模板首行的 `$header` 触发文件头生成，`$module_name` 替换为模块名。带目录的路径存在已知问题，见[故障排查](#故障排查)。
- 内嵌模板可以单独替换。例如 `g:atv_snippet_albpn_file` 指向外部模板，`g:atv_snippet_albpn_pos` 用 `'4,13'` 指定模板内的落点。文件路径留空时使用内嵌模板。

### 字符时序图

在普通模式下用 `\clk` 添加时钟，再用 `\sig` 添加单比特信号，或用 `\bus` 添加总线。移到波形区域，按 `\inv` 编辑当前周期的信号状态或总线边界。`\neg` 为信号增加下降沿参考标记，`\blk` 插入一行空白注释。相同操作也可从 **Verilog → Wave** 进入。

### 可选格式化

`g:atv_personal_keys = 1` 启用插入模式 F2 插入日期。再设置 `g:atv_enable_format = 1` 后，`:call FormatAdjust()` 会对齐 always、端口、reg、wire、parameter 和 localparam，并清理多余空白。两项默认均关闭。启用后普通模式的 Shift+F1 会被格式化功能占用，首次使用请在副本中检查差异。

## 配置

将长期配置放在 [D:\Vim\_vimrc](../../_vimrc) 中，重启 Vim 后生效。下面各项可单独选用。文件头默认使用上游作者和公司的信息，使用前请按实际项目修改，留空可省略相应字段。

```vim
let g:atv_snippet_author  = ''
let g:atv_snippet_company = ''
let g:atv_snippet_project = ''
let g:atv_snippet_device  = ''
let g:atv_snippet_email   = ''
let g:atv_snippet_website = ''

" 可选。开启新建 .v 文件的模块模板，空路径使用内嵌版本
let g:atv_snippet_att_en   = 1
let g:atv_snippet_att_file = ''
```

常用选项如下。完整默认值可在源码中搜索 `_ATV_` 与 `_DEFAULTS`，或在 Vim 中执行 `:echo g:_ATV_AUTOINST_DEFAULTS`。默认值字典与当前实际值可能不同，查看当前值用 `:echo g:atv_autoinst_95_support` 等命令。

| 变量名 | 默认值 | 作用 |
| --- | --- | --- |
| `g:atv_autoinst_95_support` / `g:atv_autoinst_itf_support` | `0` / `0` | 解析旧式端口 / 尝试解析 interface |
| `g:atv_autoinst_keep_chg` / `g:atv_autopara_keep_chg` | `1` / `1` | 尝试保留修改过的端口连接 / 同名参数连接 |
| `g:atv_autoinst_incl_width` / `g:atv_autoinst_io_dir` | `1` / `1` | 包含位宽 / 端口方向注释 |
| `g:atv_autoinst_incl_cmnt` / `g:atv_autoinst_incl_ifdef` | `1` / `1` | 带入注释 / 条件编译行 |
| `g:atv_autopara_only_port` | `0` | 设为 `1` 时只取参数端口列表中的参数 |
| `g:atv_autoarg_mode` / `g:atv_autoarg_io_clsf` | `1` / `1` | 端口列表换行 / 按方向分组 |
| `g:atv_autodef_logic` / `g:atv_autodef_unresolved_flag` | `0` / `0` | 生成 logic 声明 / 标记未解析信号 |
| `g:atv_timewave_clk_num` / `g:atv_timewave_clk_period` | `16` / `8` | 时钟周期数 / 每周期的字符宽度 |

AutoInst、AutoPara 和 AutoDef 均有 `st_pos`、`name_pos`、`sym_pos` 三个布局选项，默认分别为 `4`、`32`、`64`。例如 `let g:atv_autoinst_name_pos = 24`。部分间距会在加载时缓存，改完后用新进程验证。

## 故障排查

### 确认实际加载的版本

本地约定将 `vimfiles\plugin` 用于开发，`vim92\plugin` 用于部署。两个目录都在运行路径上，文件名相同也不会自动隔离。当前默认启动时开发版排在前面，后加载的副本会被 `g:loaded_automatic_verilog_plugin` 拦截。

```vim
:echo $MYVIMRC
:scriptnames
:verbose function AutoInst
:verbose nmap <S-F3>
:verbose nmap <Leader>/b
:echo exists(':RtlTree')
```

`:scriptnames` 可能列出两份脚本。以 `:verbose function AutoInst` 的 `Last set from` 路径判断定义来源。`:echo exists(':RtlTree')` 返回 `2` 表示命令存在。修改文件后重启一个 Vim 进程，在同一进程内重复 `:source` 会触发加载保护。

### 常见问题

| 现象 | 原因与处理 |
| --- | --- |
| AutoArg 提示 `95_support not open`，随后出现 E684、E116 | 关闭 95 支持时，插件提示后仍继续运行，空列表访问 `lines[-1]` 失败。它可能已经清空原列表。先按回车，检查差异并用 `u` 恢复。旧式声明先开启 95 支持，ANSI 声明跳过 AutoArg |
| 开启 95 支持后仍找不到端口 | 检查模块内部是否有可解析的 `input`、`output` 或 `inout`，以及标记和括号是否完整。不要反复执行生成命令覆盖现场 |
| 模块找不到或指向错误文件 | 先检查 `:pwd`、搜索模式和重复文件名。目录模式可用 `:echo AutoVerilog_GetModuleFileDirDic()[1]` 查看模块到文件的映射 |
| AutoTemplate 生成了目录名或没有触发 | 当前使用 `expand('%')` 的首段单词，带路径时可能取错。可在目标目录用文件名新建，例如 `:edit fifo.v`。当前只匹配 `*.v`，不匹配 `*.sv` |
| 菜单显示的快捷键无效 | 多行注释和行尾注释的菜单提示有误。实际使用可视模式 `\//` 和普通模式 `\/e`。用 `:verbose vmap <Leader>//`、`:verbose nmap <Leader>/e` 确认 |
| Shift+F1 无法切换清除 | `s:kill` 没有正常翻转，批量清除还调用了未定义的 `KillAutoParaValue`。请分别调用表中的清除函数 |

## 二次开发

### 源码入口

以下行号对应当前[开发版](./automatic.vim)，后续编辑以函数名为准。公开函数使用 `g:`，内部函数和状态使用 `s:`，在菜单和映射中通过 `<SID>` 调用脚本局部函数。

| 区域 | 搜索入口 | 修改时关注 |
| --- | --- | --- |
| [启动与批处理](./automatic.vim#L64) | `ToggleAutoVerilogAll`、`s:AutoVerilogAll` | 加载保护、调用顺序、失败后是否继续 |
| [端口列表](./automatic.vim#L171) | `AutoArg`、`s:DrawArg`、`s:KillAutoArg` | 解析结果为空时必须保留原文 |
| [内部声明](./automatic.vim#L790) | `AutoReg`、`AutoWire`、`AutoDef`、`s:GetReg`、`s:GetWire` | 位宽、已有声明、生成区边界 |
| [端口例化](./automatic.vim#L4150) | `AutoInst`、`AutoVerilog_GetIO`、`s:GetChangedInstIO`、`s:DrawIO` | 手写连接、增删端口、条件编译 |
| [参数例化](./automatic.vim#L5481) | `AutoPara`、`AutoParaValue`、`s:GetPara`、`s:DrawParaValue` | 参数名与默认表达式的区别 |
| [文件搜索](./automatic.vim#L6934) | `AutoVerilog_GetModuleFileDirDic`、`s:GetVerilogLib` | 三种搜索模式、目录展开、同名文件 |
| [层次树](./automatic.vim#L7910) | `s:RtlTree`、`s:GetModuleInst`、`s:SetRtlBufKey` | 树节点、缓冲区映射和跳转 |
| [模板与菜单](./automatic.vim#L8518) | `s:atv_templates`、`s:AtvTemplate`、`s:AutoTemplate` | 内嵌与外部模板、光标位置、文件名 |
| [注释](./automatic.vim#L8784) | `s:AutoComment`、`s:AutoComment2`、`s:AddCommentBlock` | 普通与可视模式、注释边界、撤销 |
| [时序图](./automatic.vim#L8856) | `s:AddClk`、`s:Invert`、`s:GetPosedge` | 周期宽度、边沿与光标位置 |
| [格式化](./automatic.vim#L9235) | `FormatAdjust`、`AlignAlways`、`AlignPara` | 启用条件、映射冲突和空白修改范围 |

### 如何追踪一次 AutoInst

1. `AutoVerilog_GetModuleFileDirDic()` 返回 `[files, modules]`。用 `modules[模块名]` 得文件名，再用 `files[文件名]` 得目录。
2. `AutoInst(mode)` 搜索标记，`AutoVerilog_GetInstModuleName()` 获取模块名、实例名和范围。`s:GetInstIO()` 区分标记上方的手写项与下方的待更新项。
3. `readfile()` 读取源文件，`AutoVerilog_RsvModuleLine()` 选出目标模块，`AutoVerilog_GetIO()` 分别构造按顺序和按名称索引的端口信息。
4. `s:GetChangedInstIO()` 识别已改连接和注释。过滤手写端口后，当前实现调用 `s:KillAutoInst()` 清理旧区域，再由 `s:DrawIO()` 生成新行并写回。

改解析或渲染时，优先在内存中验证新结果，再替换旧区域。不要在无法识别模块、端口或括号时先删除用户代码。处理失败时应恢复光标，并给出包含实例名的提示。

### 如何增加一个编辑功能

以本地新增的 [AddCommentBlock](./automatic.vim#L8824) 为例，新增同类功能时同步检查四个位置。

1. **实现**。用 `s:` 函数封装编辑操作。当前实现以 `'//' . repeat('=', 60)` 生成边框，调用一次 `append()` 插入三行，再用 `cursor()` 定位到中间行。
2. **入口**。在 [Code 菜单和映射区](./automatic.vim#L8587) 添加菜单、快捷键和 `<Plug>` 映射。已有 `<Plug>Atv_Snippet_AddCommentBlock;` 名称末尾的分号属于映射名。检查 `maparg()`，避免覆盖用户已有快捷键。
3. **配置**。若需可配置长度，在 `g:_ATV_SNIPPET_DEFAULTS` 加入独立键，并通过 `g:atv_snippet_` 前缀读取。保留 60 作为默认值。当前版本的长度是固定值。
4. **验收**。在文件中间和末行分别调用，检查原文顺序、边框长度、光标落点和一次撤销的结果。同步更新练习和使用说明。

### 后续开发建议

以下均为待实施事项，按影响范围排序。

| 优先级 | 改动 | 验收条件 |
| --- | --- | --- |
| 高 | 在 AutoArg、KillAutoArg 中提前检查 95 模式，生成前检查端口集合和渲染结果 | 关闭支持或解析为空时，原文与光标不变，无 E684/E116。合法旧式声明仍可生成 |
| 高 | 修复批处理状态，移除无效的 `KillAutoParaValue` 调用，跳过不适用的 AutoArg | 连续执行生成与清除可预测，两种参数都被正确处理，切换缓冲区不会误清除 |
| 中 | 用 `expand('%:t:r')` 提取文件名，单独决定是否扩展到 `*.sv` | 相对路径和绝对路径下模块名一致，已有文件不重复插入模板 |
| 中 | 修正菜单提示，分离格式化和批处理快捷键 | 菜单与实际映射一致，开启格式化后仍能访问批处理 |
| 扩展 | 为 AutoInst 加入 `AUTO_TEMPLATE` 精确端口映射 | 先定义冲突顺序，建议按手写连接、已修改连接、模板、默认同名连接的顺序处理。覆盖单个、全文及重复生成 |

## 回归测试

### 隔离测试开发版

在 PowerShell 中运行下列脚本。测试脚本使用相对路径 `source automatic.vim`，因此工作目录决定被测版本。`-Nu NONE` 排除用户配置和自动加载的插件，避免另一份脚本抢先定义函数。

```powershell
Push-Location 'D:\Vim\vimfiles\plugin'
try {
    & 'D:\Vim\vim92\vim.exe' -Nu NONE -i NONE -n -es -S 'D:\Vim\Download\automatic-verilog-single\test.vimscript'
    if ($LASTEXITCODE -ne 0) { throw "automatic.vim 测试失败，退出码 $LASTEXITCODE" }
} finally {
    Pop-Location
}
```

[现有测试脚本](../../Download/automatic-verilog-single/test.vimscript) 覆盖重复加载、函数和命令注册、内嵌与外部模板、旧式端口和跨文件例化。失败时可在 `-S` 前加 `-V1` 查看报错。它没有覆盖全部本地改动，特别是新增注释块和批量操作。

### 使用真实配置复核

| 场景 | 方法与通过标准 |
| --- | --- |
| 单个与全文 | 分别从原始主练习开始。按快速上手操作，与两个 `.v.txt` 文件对比。再生成一次，确认没有重复端口 |
| 人工连接 | 对主练习执行 `:call KillAutoInst(1)` 和 `:call KillAutoPara(1)`，确认手写的 `din`、`dout` 仍在 |
| 声明与层次树 | 跑完两个声明练习，检查位宽、重复声明。`:RtlTree` 中检查四个实例和定义跳转 |
| 本地注释块 | 按 `\/b` 后检查上下两行各为两个斜杠加 60 个等号，中间行只有两个斜杠和一个空格 |
| 故障保护 | 在副本中测试空端口、找不到子模块、缺失右括号和关闭 95 模式。记录执行前后差异，当前版本的已知失败见上文 |

## 更新与发布

- **开发**。维护 [vimfiles/plugin/automatic.vim](./automatic.vim)。本地定制以该文件为准。单文件中的原模块共享脚本作用域，添加局部名称前先搜索是否重名。不要在某个内嵌模块的入口随意使用 `finish`，它会终止整份脚本。
- **上游更新**。[build.ps1](../../Download/automatic-verilog-single/build.ps1) 读取 [上游 plugin 目录](../../Download/automatic-verilog-master/plugin)，重建 `Download\automatic-verilog-single\automatic.vim`。脚本会处理局部名称、加载保护和模板内嵌，但不会自动收集开发版中的新功能。重建前保存旧基线，比较旧基线、新生成文件和开发版，合并上游变化并保留本地修改。不要用生成文件直接覆盖开发版。
- **部署**。仅在明确发布时将已通过测试的开发版同步到 [vim92/plugin/automatic.vim](../../vim92/plugin/automatic.vim)。先备份运行版，发布后将测试工作目录换成 `D:\Vim\vim92\plugin` 再跑同一套隔离测试，并核实实际启动路径。若要求日常使用只加载运行版，需要另外安排开发版的加载路径。
- **来源**。保留上游作者信息、[GPL-3.0 许可证](../../Download/automatic-verilog-master/LICENSE)和本地修改说明。当前本地功能差异包括 `AddCommentBlock` 及对应菜单和快捷键。
