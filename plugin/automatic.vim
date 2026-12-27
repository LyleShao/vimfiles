" Single-file adaptation of https://github.com/HonkW93/automatic-verilog (GPL-3.0)
" Changes: isolated local names, inline modules and templates, optional format helper.
scriptencoding utf-8
"-----------------------------------------------------------------------------
" Vim Plugin for Verilog Code Automactic Generation 
" Author:         HonkW
" Website:        https://honk.wang
" Last Modified:  2022/09/04 00:06
" File:           automatic.vim
" Note:           1. Auto function based on zhangguo's vimscript, heavily modified
"                 2. Rtl Tree based on zhangguo's vimscript, slightly modified
"                    https://www.vim.org/scripts/script.php?script_id=4067 
"------------------------------------------------------------------------------
" Modification History:
" Date          By              Version                 Change Description
"------------------------------------------------------------------------------
" 2021/3/26     HonkW           1.0.0                   First copy from zhangguo's vimscript
" 2021/4/5      HonkW           1.0.1                   Finish AutoInst & Autopara
" 2021/5/28     HonkW           1.1.0                   Optimize AutoInst & AutoPara
" 2021/6/12     HonkW           1.1.2                   Prototype of AutoReg
" 2021/8/1      HonkW           1.1.6                   Add modified verision of RtlTree
" 2021/9/14     HonkW           1.2.4                   Prototype of AutoDef
" 2021/11/20    HonkW           1.2.5                   Prototype of AutoArg
" 2022/2/15     HonkW           1.2.6                   Prototype of filelist & tags support
" 2022/05/18    HonkW           1.5                     Divide Auto Function into several .vim file
" 2022/09/04    HonkW           1.5.x                   Add AutoAll and KillAutoAll
" For vim version 7.x or above
"-----------------------------------------------------------------------------

"Sanity checks 启动判断{{{1
if exists("g:loaded_automatic_verilog_plugin")
    finish
endif
let g:loaded_automatic_verilog_plugin = 1

if v:version < 703        "如果vim版本低于7.3则无效,写法为 if v:version < 704,代表版本低于7.4
    echohl ErrorMsg | echo "automatic-verilog: this plugin requires vim >= 7.3. "| echohl None
    finish
endif

"Record update 记录脚本更新
autocmd BufWrite *.vim call s:UpdateVimscriptLastModifyTime()
function s:UpdateVimscriptLastModifyTime()
    let line = getline(5)
    if line =~ '\" Last Modified'
        call setline(5,"\" Last Modified:  " . strftime("%Y/%m/%d %H:%M"))
    endif
endfunction
"}}}1

"{{{1 Personal Keys
let g:atv_personal_keys = get(g:,'atv_personal_keys',0)
if g:atv_personal_keys == 1
    imap <F2> <C-R>=strftime("%Y/%m/%d")<CR>
endif
"}}}1

"{{{1 AutoAll KillAutoAll

if !hasmapto(':call g:ToggleAutoVerilogAll()<ESC>')
    map <S-F1>      :call g:ToggleAutoVerilogAll()<ESC>
endif

function g:ToggleAutoVerilogAll()
    if exists("s:kill")
        if s:kill == 1
            call s:AutoVerilogAll()
        else
            call s:KillAutoVerilogAll()
        endif
    else
        let s:kill = 1
        call s:AutoVerilogAll()
    endif
endfunction

function! s:AutoVerilogAll()
    call g:AutoInst(1)
    call g:AutoPara(1)
    call g:AutoParaValue(1)
    call g:AutoArg()
    call g:AutoDef()
    call g:AutoReg()
    call g:AutoWire()
endfunction

function! s:KillAutoVerilogAll()
    call g:KillAutoInst(1)
    call g:KillAutoPara(1)
    call g:KillAutoParaValue(1)
    call g:KillAutoArg()
    call g:KillAutoDef()
    call g:KillAutoReg()
    call g:KillAutoWire()
endfunction

"}}}1




"-----------------------------------------------------------------------------
" Vim Plugin for Verilog Code Automactic Generation 
" Author:         HonkW
" Website:        https://honk.wang
" Last Modified:  2022/09/03 23:37
" File:           autoarg.vim
" Note:           AutoArg function self-made
"------------------------------------------------------------------------------

"Sanity checks 启动判断{{{1
if !exists("g:loaded_automatic_verilog_autoarg")
let g:loaded_automatic_verilog_autoarg = 1
"}}}1

"Defaults 默认配置{{{1

"AutoArg Config 自动声明配置
"+--------------+-----------------------------------------+
"|    st_pos    |             start position              |
"+--------------+-----------------------------------------+
"|   sym_pos    |          symbol name position           |
"+--------------+-----------------------------------------+
"|     mode     |   mode 0,no wrap; mode 1 wrap around    |
"+--------------+-----------------------------------------+
"|   io_clsf    |      input/output/inout classified      |
"+--------------+-----------------------------------------+
"| tail_nalign  | don't do alignment in tail when autoarg |
"+--------------+-----------------------------------------+
let g:_ATV_AUTOARG_DEFAULTS = {
            \'st_pos':      4,
            \'sym_pos':     32,
            \'mode':        1,
            \'io_clsf':     1,
            \'tail_nalign': 1
            \}
for s:autoarg_key in keys(g:_ATV_AUTOARG_DEFAULTS)
    if !exists('g:atv_autoarg_' . s:autoarg_key)
        let g:atv_autoarg_{s:autoarg_key} = copy(g:_ATV_AUTOARG_DEFAULTS[s:autoarg_key])
    endif
endfor
let g:atv_autoarg_tail_nalign = g:atv_autoarg_mode ? 1 : g:atv_autoarg_tail_nalign
let s:autoarg_st_prefix = repeat(' ',g:atv_autoarg_st_pos)
"}}}1

"Keys 快捷键{{{1
amenu 9998.1.1 &Verilog.AutoArg.AutoArg()<TAB>                          :call g:AutoArg()<CR>
amenu 9998.1.2 &Verilog.AutoArg.KillAutoArg()<TAB>                      :call g:KillAutoArg()<CR>

if !hasmapto(':call g:AutoArg()<ESC>')
    map <S-F2>      :call g:AutoArg()<ESC>
endif
"}}}1

"AutoArg 自动声明{{{1
"--------------------------------------------------
" Function: AutoArg
" Input: 
"   N/A
" Description:
"   auto argument for input/output/inout
" Output:
"   Formatted autoarg code
" Note:
"   list of port sequences
"            0     1        2       3       4       5            6          7
"   value = [type, sequence,io_dir, width1, width2, signal_name, last_port, line ]
"   io_seqs = {seq : value }
"   io_names = {signal_name : value }
"---------------------------------------------------
function! g:AutoArg() abort
    "AutoArg must open 95_support
    if g:atv_autoinst_95_support == 0
        echohl ErrorMsg | echo "Error because AutoArg must be used in verilog-95 but atv_autoinst_95_support not open! " | echohl None
    endif

    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')

    "AutoArg all start from top line
    call cursor(1,1)

    while 1
        "Put cursor to /*autoarg*/ line
        if search('\/\*autoarg\*\/','W') == 0
            break
        endif

        "Skip comment line //
        if getline('.') =~ '^\s*\/\/'
            continue
        endif

        "Get io sequences {sequence : value} from current buffer
        let lines = getline(1,line('$'))
        let io_seqs = g:AutoVerilog_GetIO(lines,'seq')
        let io_names = g:AutoVerilog_GetIO(lines,'name')

        "Kill all contents under /*autoarg*/
        "Current position must be at /*autoarg*/ line
        call s:KillAutoArg()

        "Draw io argument, use io_seqs
        let lines = s:DrawArg(io_seqs)

        "Delete current line );
        let line = substitute(getline(line('.')),')\s*;','','')
        call setline(line('.'),line)
        "Append io port and );
        call add(lines,');')
        call append(line('.'),lines)

        "only autoarg once
        break

    endwhile

    "cursor back
    call cursor(orig_idx,orig_col)

endfunction
"}}}1

"KillAutoArg Kill自动声明{{{1
"--------------------------------------------------
" Function: KillAutoArg
" Input: 
"   N/A
" Description:
"   kill auto argument
" Output:
"   Killed autoarg code
"---------------------------------------------------
function! g:KillAutoArg() abort

    "AutoArg must open 95_support
    if g:atv_autoinst_95_support == 0
        echohl ErrorMsg | echo "Error because KillAutoArg must be used in verilog-95 but atv_autoinst_95_support not open! " | echohl None
    endif

    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')

    "AutoArg all start from top line
    call cursor(1,1)

    while 1
        "Put cursor to /*autoarg*/ line
        if search('\/\*autoarg\*\/','W') == 0
            break
        endif

        "Skip comment line //
        if getline('.') =~ '^\s*\/\/'
            continue
        endif

        "Kill all contents under /*autoarg*/
        "Current position must be at /*autoarg*/ line
        call s:KillAutoArg()

        "only autoarg once
        break
    endwhile

    "cursor back
    call cursor(orig_idx,orig_col)

endfunction
"}}}1

"Sub Function 辅助函数{{{1

"AutoArg-Get (Refer to GetIO)

"AutoArg-Kill
"KillAutoArg 删除所有声明{{{2
"--------------------------------------------------
" Function: KillAutoArg
" Input: 
"   Must put cursor to /*autoarg*/ position
" Description:
" e.g kill all declaration after /*autoarg*/
"    
"   module_name
"   (   
"       /*autoarg*/
"       //Input
"       port_a,port_b,
"       //Input
"       port_c,port_d
"   );
"   
"   --------------> after KillAutoArg
"
"   module_name
"   (   
"       /*autoarg*/);
"
" Output:
"   line after kill
"---------------------------------------------------
function s:KillAutoArg() 
    let orig_idx = line('.')
    let orig_col = col('.')
    let idx = line('.')
    let line = getline(idx)
    if line =~ '/\*\<autoarg\>'
        "if current line end with ');', one line
        if line =~');\s*$'
            return
        else
            "keep current line
            let line = substitute(line,'\*/.*$','\*/);','')
            call setline(idx,line)
            "if current line not end with ');', multi-line
            let idx = idx + 1
            while 1
                let line = getline(idx)
                "end of inst
                if line =~ ');\s*$'
                    "call deletebufline('%',idx)
                    execute ':'.idx.'d'
                    break
                "abnormal end
                elseif line =~ 'endmodule' || idx == line('$')
                    echohl ErrorMsg | echo "Error running KillAutoArg! Kill abnormally till the end!"| echohl None
                    break
                "middle
                else
                    "call deletebufline('%',idx)
                    execute ':'.idx.'d'
                endif
            endwhile
        endif
    else
        echohl ErrorMsg | echo "Error running KillAutoArg! Kill line not match /*autoarg*/ !"| echohl None
    endif
    "cursor back
    call cursor(orig_idx,orig_col)
endfunction
"}}}2

"AutoArg-Draw
"DrawArg 按格式输出例化声明{{{2
"--------------------------------------------------
" Function: DrawArg
" Input: 
"   io_seqs : new inst io sequences for align
"
" Description:
" e.g draw io argument sequences
"   [wire,1,input,'c0','c0',clk,0,'       input       clk,']
"   [reg,5,output,31,0,port_b,0,'    output reg [31:0] port_b']
"   module_name
"   (
"       clk,
"       port_b
"   );
"
" Output:
"   line that's aligned(in different ways)
"---------------------------------------------------
function s:DrawArg(io_seqs)
    let prefix = s:autoarg_st_prefix

    "guarantee spaces width{{{3
    let max_comma_len = 0
    for seq in sort(map(keys(a:io_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = a:io_seqs[seq]
        let type = value[0]
        if type != 'keep' 
            let name = value[5]
            "calculate maximum len of position to Draw
            "prefix.name.name2comma
            let max_comma_len = max([max_comma_len,len(prefix)+len(name)+4,g:atv_autoarg_sym_pos])
        endif
    endfor
    "}}}3

    "draw io argument{{{3

    "input/output/inout not classified{{{4
    if g:atv_autoarg_io_clsf == 0

        "get io first{{{5
        let io_lines = []
        for seq in sort(map(keys(a:io_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
            let value = a:io_seqs[seq]
            let type = value[0]
            let line = value[7]
            if type != 'keep' 
                "Format IO sequences
                "   [type, sequence, io_dir, width1, width2, signal_name, last_port, line ]
                "name
                let name = value[5]

                "name2comma
                "don't align tail if config
                if g:atv_autoarg_tail_nalign == 1
                    let name2comma= ''
                else
                    let name2comma = repeat(' ',max_comma_len-len(prefix)-len(name))
                endif

                "comma
                let last_port = value[6]
                if last_port == 1
                    let comma = ' '      "space
                else
                    let comma = ','      "comma exists
                endif

                "get line
                let line = name.name2comma.comma
                call add(io_lines,line)
            endif
        endfor
        "}}}5

        "draw io{{{5
        let lines = []
        let max_len = g:atv_autoarg_sym_pos
        let cur_len = 0
        let wrap_line = prefix
        "mode 0, no wrap
        if g:atv_autoarg_mode == 0
            for line in io_lines
                call add(lines,prefix.line)
            endfor
        endif
        "mode 1, wrap around
        if g:atv_autoarg_mode == 1
            for line in io_lines
                if cur_len + len(line.' ') < max_len
                    let wrap_line = wrap_line.line.' '
                    let cur_len = cur_len + len(line.' ')
                else
                    call add(lines,wrap_line)
                    let wrap_line = prefix.line.' '
                    let cur_len = len(prefix.line.' ')
                endif
            endfor
            call add(lines,wrap_line)
        endif
        "}}}5

        let lines[-1] = substitute(lines[-1],',\s*$','','') 

    endif
    "}}}4
    
    "input/output/inout classified{{{4
    if g:atv_autoarg_io_clsf == 1
        "get inputs/outputs/inouts first{{{5
        let inputs = []
        let outputs = []
        let inouts = []
        for seq in sort(map(keys(a:io_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
            let value = a:io_seqs[seq]
            let type = value[0]
            let line = value[7]
            let io_dir = value[2]
            if type != 'keep' 
                "Format IO sequences
                "   [type, sequence, io_dir, width1, width2, signal_name, last_port, line ]
                "name
                let name = value[5]

                "name2comma
                "don't align tail if config
                if g:atv_autoarg_tail_nalign == 1
                    let name2comma= ''
                else
                    let name2comma = repeat(' ',max_comma_len-len(prefix)-len(name))
                endif

                "comma
                let comma = ','      "comma exists

                "get line
                let line = name.name2comma.comma

                if io_dir == 'input'
                    call add(inputs,line)
                endif
                if io_dir == 'output'
                    call add(outputs,line)
                endif
                if io_dir == 'inout'
                    call add(inouts,line)
                endif

            endif
        endfor
        "}}}5

        "draw input{{{5
        let lines = []
        let max_len = g:atv_autoarg_sym_pos

        let cur_len = 0
        let wrap_line = prefix
        if inputs != []
            call add(lines,prefix.'//Inputs')
            "mode 0, no wrap
            if g:atv_autoarg_mode == 0
                for input in inputs
                    call add(lines,prefix.input)
                endfor
            endif
            "mode 1, wrap around
            if g:atv_autoarg_mode == 1
                for input in inputs
                    if cur_len + len(input.' ') < max_len
                        let wrap_line = wrap_line.input.' '
                        let cur_len = cur_len + len(input.' ')
                    else
                        call add(lines,wrap_line)
                        let wrap_line = prefix.input.' '
                        let cur_len = len(prefix.input.' ')
                    endif
                endfor
                call add(lines,wrap_line)
            endif
        endif
        "}}}4

        "draw output{{{5
        let cur_len = 0
        let wrap_line = prefix
        if outputs != []
            call add(lines,prefix.'//Outputs')
            "mode 0, no wrap
            if g:atv_autoarg_mode == 0
                for output in outputs
                    call add(lines,prefix.output)
                endfor
            endif
            "mode 1, wrap around
            if g:atv_autoarg_mode == 1
                for output in outputs
                    if cur_len + len(output.' ') < max_len
                        let wrap_line = wrap_line.output.' '
                        let cur_len = cur_len + len(output.' ')
                    else
                        call add(lines,wrap_line)
                        let wrap_line = prefix.output.' '
                        let cur_len = len(prefix.output.' ')
                    endif
                endfor
                call add(lines,wrap_line)
            endif
        endif
        "}}}5
        
        "draw inout{{{5
        let cur_len = 0
        let wrap_line = prefix
        if inouts != []
            call add(lines,prefix.'//Inouts')
            "mode 0, no wrap
            if g:atv_autoarg_mode == 0
                for inout in inouts
                    call add(lines,prefix.inout)
                endfor
            endif
            "mode 1, wrap around
            if g:atv_autoarg_mode == 1
                for inout in inouts
                    if cur_len + len(inout.' ') < max_len
                        let wrap_line = wrap_line.inout.' '
                        let cur_len = cur_len + len(inout.' ')
                    else
                        call add(lines,wrap_line)
                        let wrap_line = prefix.inout.' '
                        let cur_len = len(prefix.inout.' ')
                    endif
                endfor
                call add(lines,wrap_line)
            endif
        endif
        "}}}5

        let lines[-1] = substitute(lines[-1],',\s*$','','') 
    endif
    "}}}4

    "}}}3

    if lines == []
        echohl ErrorMsg | echo "Error io_seqs input for function DrawArg! io_seqs has no input/output definition! Possibly written in verilog-95 but atv_autoinst_95_support not open " | echohl None
    endif

    return lines

endfunction
"}}}2

"}}}1


endif
"-----------------------------------------------------------------------------
" Vim Plugin for Verilog Code Automactic Generation 
" Author:         HonkW
" Website:        https://honk.wang
" Last Modified:  2023/06/29 23:13
" File:           autodef.vim
" Note:           AutoDef function partly from zhangguo's vimscript
"                 Progress bar based off code from "progressbar widget" plugin by
"                 Andreas Politz, slightly modified:
"                 http://www.vim.org/scripts/script.php?script_id=2006
"------------------------------------------------------------------------------

"Sanity checks 启动判断{{{1
if !exists("g:loaded_automatic_verilog_autodef")
let g:loaded_automatic_verilog_autodef = 1
"}}}1

"Defaults 默认配置{{{1

" Verilog Type 定义Verilog变量类型{{{2

"Port 端口类型
let s:autodef_VlogTypePort =                  '\<input\>\|'
let s:autodef_VlogTypePort = s:autodef_VlogTypePort . '\<output\>\|'
let s:autodef_VlogTypePort = s:autodef_VlogTypePort . '\<inout\>'

"Data 数据类型
let s:autodef_VlogTypeData =                  '\<wire\>\|'
let s:autodef_VlogTypeData = s:autodef_VlogTypeData . '\<reg\>\|'
let s:autodef_VlogTypeData = s:autodef_VlogTypeData . '\<parameter\>\|'
let s:autodef_VlogTypeData = s:autodef_VlogTypeData . '\<localparam\>\|'
let s:autodef_VlogTypeData = s:autodef_VlogTypeData . '\<defparam\>\|'
let s:autodef_VlogTypeData = s:autodef_VlogTypeData . '\<genvar\>\|'
let s:autodef_VlogTypeData = s:autodef_VlogTypeData . '\<integer\>'

"Calculation 计算类型
let s:autodef_VlogTypeCalc =                  '\<assign\>\|'
let s:autodef_VlogTypeCalc = s:autodef_VlogTypeCalc . '\<always\>'

"Structure 结构类型
let s:autodef_VlogTypeStru =                  '\<module\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<endmodule\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<function\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<endfunction\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<task\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<endtask\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<generate\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<endgenerate\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<begin\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<end\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<case\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<casex\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<casez\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<endcase\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<default\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<for\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<if\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<define\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<ifdef\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<ifndef\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<elsif\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<else\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<endif\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<celldefine\>\|'
let s:autodef_VlogTypeStru = s:autodef_VlogTypeStru . '\<endcelldefine\>'

"Others 其他类型
let s:autodef_VlogTypeOthe =                  '\<posedge\>\|'
let s:autodef_VlogTypeOthe = s:autodef_VlogTypeOthe . '\<negedge\>\|'
let s:autodef_VlogTypeOthe = s:autodef_VlogTypeOthe . '\<timescale\>\|'
let s:autodef_VlogTypeOthe = s:autodef_VlogTypeOthe . '\<initial\>\|'
let s:autodef_VlogTypeOthe = s:autodef_VlogTypeOthe . '\<forever\>\|'
let s:autodef_VlogTypeOthe = s:autodef_VlogTypeOthe . '\<specify\>\|'
let s:autodef_VlogTypeOthe = s:autodef_VlogTypeOthe . '\<endspecify\>\|'
let s:autodef_VlogTypeOthe = s:autodef_VlogTypeOthe . '\<include\>\|'
let s:autodef_VlogTypeOthe = s:autodef_VlogTypeOthe . '\<or\>'

"() 括号包含
let s:autodef_VlogTypePre  = '\('
let s:autodef_VlogTypePost = '\)'
let s:autodef_VlogTypeConn = '\|'

let s:autodef_VlogTypePorts = s:autodef_VlogTypePre . s:autodef_VlogTypePort . s:autodef_VlogTypePost
let s:autodef_VlogTypeDatas = s:autodef_VlogTypePre . s:autodef_VlogTypeData . s:autodef_VlogTypePost
let s:autodef_VlogTypeCalcs = s:autodef_VlogTypePre . s:autodef_VlogTypeCalc . s:autodef_VlogTypePost
let s:autodef_VlogTypeStrus = s:autodef_VlogTypePre . s:autodef_VlogTypeStru . s:autodef_VlogTypePost
let s:autodef_VlogTypeOthes = s:autodef_VlogTypePre . s:autodef_VlogTypeOthe . s:autodef_VlogTypePost

"Keywords 关键词类型
let s:autodef_VlogKeyWords  = s:autodef_VlogTypePre . s:autodef_VlogTypePort . s:autodef_VlogTypeConn .  s:autodef_VlogTypeData . s:autodef_VlogTypeConn. s:autodef_VlogTypeCalc . s:autodef_VlogTypeConn. s:autodef_VlogTypeStru . s:autodef_VlogTypeConn. s:autodef_VlogTypeOthe . s:autodef_VlogTypePost

"Not Keywords 非关键词类型
let s:autodef_not_keywords_pattern = s:autodef_VlogKeyWords . '\@!\(\<\w\+\>\)'

"}}}2

"AutoDef/AutoWire/AutoReg Config 自动定义/线网/寄存器配置
"+-----------------+--------------------------------------------------------------+
"|     st_pos      |                        start position                        |
"+-----------------+--------------------------------------------------------------+
"|    name_pos     |                     signal name position                     |
"+-----------------+--------------------------------------------------------------+
"|     sym_pos     |                     symbol name position                     |
"+-----------------+--------------------------------------------------------------+
"|     reg_new     | add //REG_NEW if register has been newly added to the module |
"+-----------------+--------------------------------------------------------------+
"|     reg_del     |  add //REG_DEL if register has been deleted from the module  |
"+-----------------+--------------------------------------------------------------+
"|    wire_new     |  add //WIRE_NEW if wire has been newly added to the module   |
"+-----------------+--------------------------------------------------------------+
"|    wire_del     |   add //WIRE_DEL if wire has been deleted from the module    |
"+-----------------+--------------------------------------------------------------+
"| unresolved_flag |            add //unresolved if wire is unresolved            |
"+-----------------+--------------------------------------------------------------+
"|   reg_rmv_io    |               remove declared io from autoreg                |
"+-----------------+--------------------------------------------------------------+
"|   wire_rmv_io   |               remove declared io from autowire               |
"+-----------------+--------------------------------------------------------------+
"|       mv        |     move declared define(reg/wire) to down below autodef     |
"+-----------------+--------------------------------------------------------------+
"|   tail_nalign   |   don't do alignment in tail when autoreg/autowire/autodef   |
"+-----------------+--------------------------------------------------------------+
"|      logic      |                use logic instead of reg&wire                 |
"+-----------------+--------------------------------------------------------------+
let g:_ATV_AUTODEF_DEFAULTS = {
            \'st_pos':          4,
            \'name_pos':        32,
            \'sym_pos':         64,
            \'reg_new':         1,
            \'reg_del':         1,
            \'wire_new':        1,
            \'wire_del':        1,
            \'unresolved_flag': 0,
            \'reg_rmv_io':      1,        
            \'wire_rmv_io':     1,
            \'mv':              0,        
            \'tail_nalign':     0,
            \'logic':           0    
            \}
for s:autodef_key in keys(g:_ATV_AUTODEF_DEFAULTS)
    if !exists('g:atv_autodef_' . s:autodef_key)
        let g:atv_autodef_{s:autodef_key} = copy(g:_ATV_AUTODEF_DEFAULTS[s:autodef_key])
    endif
endfor
let s:autodef_st_prefix = repeat(' ',g:atv_autodef_st_pos)

"Progressbar 进度条支持
let s:atv_pb_en = 0

"}}}1

"Keys 快捷键{{{1
amenu 9998.4.1 &Verilog.AutoDef.AutoDef()<TAB>                                   :call g:AutoDef()<CR>
amenu 9998.4.2 &Verilog.AutoDef.AutoReg()<TAB>                                   :call g:AutoReg()<CR>
amenu 9998.4.3 &Verilog.AutoDef.AutoWire()<TAB>                                  :call g:AutoWire()<CR>
amenu 9998.4.4 &Verilog.AutoDef.KillAutoDef()<TAB>                               :call g:KillAutoDef()<CR>
amenu 9998.4.5 &Verilog.AutoDef.KillAutoReg()<TAB>                               :call g:KillAutoReg()<CR>
amenu 9998.4.6 &Verilog.AutoDef.KillAutoWire()<TAB>                              :call g:KillAutoWire()<CR>

if !hasmapto(':call g:AutoReg()<ESC>')
    map <S-F6>      :call g:AutoReg()<ESC>
endif
if !hasmapto(':call g:AutoWire()<ESC>')
    map <S-F7>      :call g:AutoWire()<ESC>
endif
if !hasmapto(':call g:AutoDef()<ESC>')
    map <S-F8>      :call g:AutoDef()<ESC>
endif
"}}}1

"AutoReg 自动寄存器{{{1
"--------------------------------------------------
" Function: AutoReg
" Input: 
"   N/A
" Description:
"   autoreg all register
" Output:
"   Formatted autoreg code
" Note:
"   list of signal sequences
"    0      1             2      3            4         5
"   ['reg', specify type, width, signal_name, resolved, seq]
"---------------------------------------------------
function! g:AutoReg() abort
    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')

    "AutoReg all start from top line
    call cursor(1,1)

    while 1
        "Put cursor to /*autoreg*/ line
        if search('\/\*autoreg\*\/','W') == 0
            break
        endif

        "read from current buffer
        let lines = getline(1,line('$'))

        "Get keep register & update register list
        let [keep_reg_list,upd_reg_list] = s:GetDeclReg(lines)

        "Get reg names {name : value}
        let reg_names = s:GetReg(lines)

        "Remove reg from reg_names that want to be keep when autoreg
        "   reg_names = {signal_name : value }
        for name in keep_reg_list
            if has_key(reg_names,name)
                call remove(reg_names,name)
            endif
        endfor

        "Kill all contents between //Start of automatic reg and //End of automatic reg
        "Current position must be at /*autoreg*/ line
        call s:KillAutoReg()

        "Draw register, use reg_names to cover update register list
        "if reg_names has new reg_name that's never in upd_reg_list, add //REG_NEW
        "if reg_names has same reg_name that's in upd_reg_list, cover
        "if reg_names doesn't have reg_name that's in upd_reg_list, add //REG_DEL
        let lines = s:DrawReg(reg_names,upd_reg_list)

        "Append registers definition
        call append(line('.'),lines)

        "Only autoreg once
        break

    endwhile

    "cursor back
    call cursor(orig_idx,orig_col)
endfunction
"}}}1

"AutoWire 自动线网{{{1
"--------------------------------------------------
" Function: AutoWire
" Input: 
"   N/A
" Description:
"   autowire all wire
" Output:
"   Formatted autowire code
" Note:
"   list of signal sequences
"    0      1             2      3            4         5
"   ['wire', specify type, width, signal_name, resolved, seq]
"---------------------------------------------------
function g:AutoWire() abort
    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')

    "AutoWire all start from top line
    call cursor(1,1)

    while 1
        "Put cursor to /*autowire*/ line
        if search('\/\*autowire\*\/','W') == 0
            break
        endif

        "read from current buffer
        let lines = getline(1,line('$'))

        "Get keep wire & update wire list
        let [keep_wire_list,upd_wire_list] = s:GetDeclWire(lines)

        "Get wire names {name : value}
        let wire_names = s:GetWire(lines)

        "Remove wire from wire_names that want to be keep when autowire
        "   wire_names = {signal_name : value }
        for name in keep_wire_list
            if has_key(wire_names,name)
                call remove(wire_names,name)
            endif
        endfor

        "Kill all contents between //Start of automatic wire and //End of automatic wire 
        "Current position must be at /*autowire*/ line
        call s:KillAutoWire()

        "Draw wire, use wire_names to cover update wire list
        "if wire_names has new wire_name that's never in upd_wire_list, add //WIRE_NEW
        "if wire_names has same wire_name that's in upd_wire_list, cover
        "if wire_names doesn't have wire_name that's in upd_wire_list, add //WIRE_DEL
        let lines = s:DrawWire(wire_names,upd_wire_list)

        "Append wires definition
        call append(line('.'),lines)

        "Only autowire once
        break

    endwhile

    "cursor back
    call cursor(orig_idx,orig_col)
endfunction
"}}}1

"AutoDef 自动定义所有信号{{{1
"--------------------------------------------------
" Function: AutoDef
" Input: 
"   N/A
" Description:
"   autodef all signals
"   namely, autodef = autoreg + autowire
" Output:
"   Formatted autodef code
"---------------------------------------------------
function g:AutoDef() abort
    let prefix = s:autodef_st_prefix

    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')
    let save_foldenable = &foldenable
    execute ':'.'let &foldenable=0'

    "AutoDef all start from top line
    call cursor(1,1)

    while 1
        "Put cursor to /*autodef*/ line
        if search('\/\*autodef\*\/','W') == 0
            break
        endif

        "Kill all contents between //Start of automatic define and //End of automatic define 
        "Current position must be at /*autodef*/ line
        "call s:KillAutoDef()

        "darw //Start of automatic define
        if search('\/\/Start of automatic define','W') != 0
        else
            call append(line('.'),prefix.'//Start of automatic define')
            call cursor(line('.')+1,1)
        endif

        "AutoReg(){{{2
        "add /*autoreg*/
        call append(line('.'),'/*autoreg*/')
        "cursor + 1
        call cursor(line('.')+1,1)
        "AutoReg
        call g:AutoReg()
        "delete /*autoreg*/
        execute ':'.line('.').'d'
        "cursor to end
        call search('\/\/End of automatic reg','W')
        "}}}2

        "AutoWire(){{{2
        "add /*autowire*/
        call append(line('.'),'/*autowire*/')
        "cursor + 1
        call cursor(line('.')+1,1)
        "AutoReg
        call g:AutoWire()
        "delete /*autowire*/
        execute ':'.line('.').'d'
        "cursor to end
        call search('\/\/End of automatic wire','W')
        "}}}2

        if search('\/\/End of automatic define','W')
        else
            call append(line('.'),prefix.'//End of automatic define')
        endif

        "Only autodef once
        break

    endwhile

    "Put cursor back to original position
    let &foldenable = save_foldenable
    call cursor(orig_idx,orig_col)

    "Move other define down below //End of automatic define
    if g:atv_autodef_mv == 1
        call s:DefMove()
    endif

endfunction
"}}}1

"KillAutoReg Kill自动寄存器{{{1
"--------------------------------------------------
" Function: KillAutoReg
" Input: 
"   N/A
" Output:
"   Killed autoreg code
"---------------------------------------------------
function! g:KillAutoReg() abort

    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')

    "KillAutoReg all start from top line
    call cursor(1,1)

    while 1
        "Put cursor to /*autoreg*/ line
        if search('\/\*autoreg\*\/','W') == 0
            break
        endif

        "Kill all contents between //Start of automatic reg and //End of automatic reg
        "Current position must be at /*autoreg*/ line
        call s:KillAutoReg()

        "only kill autoreg once
        break
    endwhile

    "cursor back
    call cursor(orig_idx,orig_col)

endfunction
"}}}1

"KillAutoWire Kill自动线网{{{1
"--------------------------------------------------
" Function: KillAutoWire
" Input: 
"   N/A
" Output:
"   Killed autowire code
"---------------------------------------------------
function g:KillAutoWire() abort

    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')

    "AutoWire all start from top line
    call cursor(1,1)

    while 1
        "Put cursor to /*autowire*/ line
        if search('\/\*autowire\*\/','W') == 0
            break
        endif

        "Kill all contents between //Start of automatic wire and //End of automatic wire 
        "Current position must be at /*autowire*/ line
        call s:KillAutoWire()

        "only autowire once
        break
    endwhile

    "cursor back
    call cursor(orig_idx,orig_col)

endfunction
"}}}1

"KillAutoDef Kill自动定义所有信号{{{1
"--------------------------------------------------
" Function: KillAutoDef
" Input: 
"   N/A
" Output:
"   Killed autodef code
"---------------------------------------------------
function g:KillAutoDef() abort
    let prefix = s:autodef_st_prefix

    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')

    "AutoDef all start from top line
    call cursor(1,1)

    while 1
        "Put cursor to /*autodef*/ line
        if search('\/\*autodef\*\/','W') == 0
            break
        endif

        "Kill all contents between //Start of automatic define and //End of automatic define 
        "Current position must be at /*autodef*/ line
        call s:KillAutoDef()

        "only autodef once
        break
    endwhile

    "cursor back
    call cursor(orig_idx,orig_col)

endfunction
"}}}1

"Sub Function 辅助函数{{{1

"-------------------------------------------------------------------
"                             AutoReg
"-------------------------------------------------------------------
"AutoReg-Get
"GetReg 获取reg{{{2
"--------------------------------------------------
" Function: GetReg
" Input: 
"   lines : all lines to get reg
" Description:
"   Get reg info from declaration and always block
"   e.g
"   module_name
"   (
"       input       clk,
"       input       rst,
"       input       port_m,
"       output reg  c,
"       output reg [31:0] port_n,
"       output reg  port_n_valid
"   );
"
"   always@(posedge clk or posedge rst)
"   begin
"       if(rst)begin
"           a <= 0;
"       end
"       else begin
"           a <= a + 1;
"       end
"   end
"
"   always@(*)
"   begin
"       if(rst)begin
"           b = 0;
"           c <= 0;
"       end
"       else begin
"           b = 10'd9;
"           c <= 10'd122;
"       end
"   end
"
"   e.g reg sequences
"   ['reg', 'freg', width, 'a', 1, sequence]
"   ['reg', 'creg', width, 'b', 1, sequence]
"   reg c is ommited because it exists in port io
"
" Output:
"   list of signal sequences
"    0     1             2      3            4         5
"   [type, specify type, width, signal_name, resolved, seq]
"---------------------------------------------------
function s:GetReg(lines)
    let lines = copy(a:lines)
    let reg_names = s:GetAllSig(a:lines,'reg')
    return reg_names
endfunction
"}}}2

"GetfReg 获取非阻塞类型reg{{{2
"--------------------------------------------------
" Function: GetfReg
" Input: 
"   lines : all lines to get freg
" Description:
"   Get freg info from always block
" Output:
"   width_names    
"    0     1            2      3               4            5                6             7
"   [seqs, signal_name, lines, left_width_nrs, left_widths, right_width_nrs, right_widths, right_signal_link]
"---------------------------------------------------
function s:GetfReg(lines)
    let idx = 1
    let seq = 0
    let width_names = {}

    while idx < len(a:lines)
        "skip comment line
        let idx = g:AutoVerilog_SkipCommentLine(0,idx,a:lines)
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        let line = a:lines[idx-1]
        "find flip-flop reg
        if line =~ '^\s*\<always\>\s*@\s*(\s*\<\(posedge\|negedge\)\>'
            let idx_inblock = idx + 1
            "find signals in block
            while 1
                "skip comment line
                let idx_inblock = g:AutoVerilog_SkipCommentLine(0,idx_inblock,a:lines)
                if idx_inblock == -1
                    echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
                endif
                let line = a:lines[idx_inblock-1]
                "delete comment in line
                let line = substitute(line,'\/\/.*$','','')
                "meet another always block, assign statement, wire/reg or instance, break
                if line =~ '^\s*'.s:autodef_VlogTypeCalcs || line =~ '^\s*'.s:autodef_VlogTypeDatas
\               || line =~ '/\*\<autoinst\>\*/' || line =~ '\s*\.\w\+(.*)' 
\               || idx_inblock == len(a:lines) || line =~ '^\s*\<endmodule\>' 
                    break
                else
                    "match a <= ...; or {a,b[1:0],c} <= ...;
                    "exception:
                    "1. for (i=0;i<=30;i=i+1)
                    "2. if(a<=30)begin
                    "3. defparam info_fifo.lpm_width = 4;
                    if (line =~ '\v((for\s*\(.*)|((else\s*)?if\s*\(.*))@<!\w+\s*(\[.*\])?\s*\<\=' ||
                      \ line =~ '{.*}\s*<=')
                        let left = matchstr(line,'\v\s*\zs((\w+\s*(\[.*\])?)|(\{.*\}))\ze\s*\<\=')
                        let right = matchstr(line,'<=\s*\zs.*\ze\s*')
                        let match_flag = 1
                    elseif (line =~ '\v((for\s*\(.*))@<!\w+\s*(\[.*\])?\s*\=[^=]' ||
                          \ line =~ '{.*}\s*=[^=]')
                        let left = matchstr(line,'\v\s*\zs((\w+\s*(\[.*\])?)|(\{.*\}))\ze\s*\=[^=]')
                        let right = matchstr(line,'[^=]=\s*\zs.*\ze\s*')
                        let match_flag = 1
                    else
                        let match_flag = 0
                    endif
                    if match_flag == 1
                        "get name first
                        let reg_name_list = s:GetSigName(left)

                        "width_names    
                        "    0     1            2      3               4            5                6             7
                        "   [seqs, signal_name, lines, left_width_nrs, left_widths, right_width_nrs, right_widths, right_signal_link]

                        "sigle signal, find its signal width 
                        if len(reg_name_list) == 1
                            let seq = seq + 1
                            let reg_name = reg_name_list[0]
                            "find width from left side, e.g. reg_a[4:0] (same time initialize width_names)
                            let width_names = s:GetLeftWidth(left,seq,reg_name,line,width_names)

                            "find width from right side. e.g. 3'd5 reg_b[4:3]
                            let width_names = s:GetRightWidth(right,reg_name,width_names)

                        "multi signal concatenation, don't calculate signal width anymore. e.g. {reg_a,reg_b,reg_c[2:0]}
                        else
                            for reg_name in reg_name_list
                                let seq = seq + 1
                                let width_names = s:GetLeftWidth(reg_name,seq,reg_name,line,width_names)
                            endfor
                        endif
                    endif
                endif
                let idx_inblock = idx_inblock + 1
            endwhile
        endif
        let idx = idx + 1
    endwhile

    return width_names

endfunction
"}}}2

"GetcReg 获取阻塞类型reg{{{2
"--------------------------------------------------
" Function: GetcReg
" Almost same logic as GetfReg
" Refer to GetfReg for function Description
"---------------------------------------------------
function s:GetcReg(lines)
    let idx = 1
    let seq = 0
    let width_names = {}

    while idx < len(a:lines)
        "skip comment line
        let idx = g:AutoVerilog_SkipCommentLine(0,idx,a:lines)
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        let line = a:lines[idx-1]
        "ignore flip-flop reg
        if line =~ '^\s*\<always\>\s*@\s*(\s*\<\(posedge\|negedge\)\>'

        "find combination reg
        elseif line =~ '^\s*\<always\>'
            let idx_inblock = idx + 1
            "find signals in block
            while 1
                "skip comment line
                let idx_inblock = g:AutoVerilog_SkipCommentLine(0,idx_inblock,a:lines)
                if idx_inblock == -1
                    echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
                endif
                let line = a:lines[idx_inblock-1]
                "delete comment in line
                let line = substitute(line,'\/\/.*$','','')
                "meet another always block, assign statement, wire/reg or instance, break
                if line =~ '^\s*'.s:autodef_VlogTypeCalcs || line =~ '^\s*'.s:autodef_VlogTypeDatas
\               || line =~ '/\*\<autoinst\>\*/' || line =~ '\s*\.\w\+(.*)' 
\               || idx_inblock == len(a:lines) || line =~ '^\s*\<endmodule\>' 
                    break
                else
                    "match a <= ...; or {a,b[1:0],c} <= ...;
                    "exception:
                    "1. for (i=0;i<=30;i=i+1)
                    "2. if(a<=30)begin
                    if (line =~ '\v((for\s*\(.*)|((else\s*)?if\s*\(.*))@<!\w+\s*(\[.*\])?\s*\<\=' ||
                      \ line =~ '{.*}\s*<=')
                        let left = matchstr(line,'\v\s*\zs((\w+\s*(\[.*\])?)|(\{.*\}))\ze\s*\<\=')
                        let right = matchstr(line,'<=\s*\zs.*\ze\s*')
                        let match_flag = 1
                    elseif (line =~ '\v((for\s*\(.*))@<!\w+\s*(\[.*\])?\s*\=[^=]' ||
                          \ line =~ '{.*}\s*=[^=]')
                        let left = matchstr(line,'\v\s*\zs((\w+\s*(\[.*\])?)|(\{.*\}))\ze\s*\=[^=]')
                        let right = matchstr(line,'[^=]=\s*\zs.*\ze\s*')
                        let match_flag = 1
                    else
                        let match_flag = 0
                    endif
                    if match_flag == 1
                        "get name first
                        let reg_name_list = s:GetSigName(left)

                        "width_names    
                        "    0     1            2      3               4            5                6             7
                        "   [seqs, signal_name, lines, left_width_nrs, left_widths, right_width_nrs, right_widths, right_signal_link]

                        "sigle signal, find its signal width 
                        if len(reg_name_list) == 1
                            let seq = seq + 1
                            let reg_name = reg_name_list[0]
                            "find width from left side, e.g. reg_a[4:0] (same time initialize width_names)
                            let width_names = s:GetLeftWidth(left,seq,reg_name,line,width_names)

                            "find width from right side. e.g. 3'd5 reg_b[4:3]
                            let width_names = s:GetRightWidth(right,reg_name,width_names)

                        "multi signal concatenation, don't calculate signal width anymore. e.g. {reg_a,reg_b,reg_c[2:0]}
                        else
                            for reg_name in reg_name_list
                                let seq = seq + 1
                                let width_names = s:GetLeftWidth(reg_name,seq,reg_name,line,width_names)
                            endfor
                        endif
                    endif
                endif
                let idx_inblock = idx_inblock + 1
            endwhile
        endif
        let idx = idx + 1
    endwhile

    return width_names

endfunction
"}}}2

"GetDeclReg 获取已经声明的reg{{{2
"--------------------------------------------------
" Function: GetDeclReg
" Input: 
"   N/A
" Description:
"   lines : lines to get declared register
"
" e.g. get decl_reg and auto_reg
"
"    reg  [3:0]                  m                               ;
"    reg  [4:0]                  n                               ;
"    /*autoreg*/
"    //Start of automatic reg
"    //Define flip-flop registers here
"    reg  [3:0]                  a                               ;
"    reg  [WIDTH-1:0]            qqq                             ;
"    //Define combination registers here
"    reg  [5:0]                  creg;
"    //End of automatic reg
"
" Output:
"   decl_reg : register declared outside /*autoreg*/
"   auto_reg : register declared inside /*autoreg*/
" e.g.
"   decl_reg = [m,n]
"   auto_reg = [a,qqq,creg]
"---------------------------------------------------
function s:GetDeclReg(lines)
    let decl_reg = []
    let auto_reg = []
    let idx = 1

    while idx < len(a:lines)
        "skip comment line
        let idx = g:AutoVerilog_SkipCommentLine(2,idx,a:lines)
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        let line = a:lines[idx-1]

        "comment detect,judege if it's start
        if line =~ '\/\/.*$'
            if line =~ '\/\/Start of automatic reg'
                "start of autoreg
                while 1
                    let idx = idx + 1
                    let line = getline(idx)
                    "end of autoreg
                    if line =~ '\/\/End of automatic reg'
                        break
                    "abnormal end
                    elseif line =~ 'endmodule' || idx == line('$')
                        echohl ErrorMsg | echo "Error running GetDeclReg! Get //Start of automatic reg but abonormally quit!"| echohl None
                        break
                    "middle
                    elseif line =~ '^\s*reg'
                        let name = matchstr(line,'^\s*reg\s\+\(\[.*\]\)\?\s*\zs\w\+\ze')
                        call add(auto_reg,name)
                    endif
                endwhile
            else
                "delete comment
                let line = substitute(line,'\/\/.*$','','')
            endif
        endif

        "match reg[1:0]a; or reg b;
        let reg_pattern = '^\s*reg\s*\(\[.\{-\}\]\)\s*.\{-\}\s*;\s*'.'\|'.'^\s*reg\s\+.\{-\}\s*;\s*'
        let match_pattern = '^\s*reg\s*\(\[.\{-\}\]\)\s*\zs.\{-\}\ze\s*;\s*'.'\|'.'^\s*reg\s\+\zs.\{-\}\ze\s*;\s*'

        while line =~ reg_pattern
            "delete abnormal
            if line =~ '\<signed\>\|\<unsigned\>'
                let line = substitute(line,'\<signed\>\|\<unsigned\>','','')
            endif
            let names = matchstr(line,match_pattern)
            "in case style of reg a = {b,c,d};
            let names = substitute(names,'\(\/\/\)\@<!=.*$','','')
            "in case style of reg [1:0] a,b,c;
            for name in split(names,',')
                let name = matchstr(name,'\w\+')
                call add(decl_reg,name)
            endfor
            let line = substitute(line,reg_pattern,'','')
        endwhile

        let idx = idx + 1
    endwhile

    return [decl_reg,auto_reg] 
endfunction
"}}}2

"AutoReg-Kill
"KillAutoReg 删除所有自动寄存器声明"{{{2
"--------------------------------------------------
" Function: KillAutoReg
" Input: 
"   Must put cursor to /*autoreg*/ position
" Description:
" e.g kill all declaration after /*autoreg*/
"    /*autoreg*/
"    //Start of automatic reg
"    //Define flip-flop registers here
"    reg  [3:0]                  a                               ;
"    reg  [WIDTH-1:0]            qqq                             ;
"    //Define combination registers here
"    reg  [5:0]                  creg;
"    //End of automatic reg
"
"   --------------> after KillAutoReg
"
"    /*autoreg*/
"
" Output:
"   line after kill
"   kill all between //Start of automatic reg & //End of automatic reg
"---------------------------------------------------
function s:KillAutoReg() 
    let orig_idx = line('.')
    let orig_col = col('.')
    let idx = line('.')
    let line = getline(idx)
    let kill_busy = 0
    if line =~ '/\*\<autoreg\>'
        "keep current line
        let idx = idx + 1
        while 1
            let line = getline(idx)
            "start of autoreg
            if line =~ '\/\/Start of automatic reg'
                execute ':'.idx.'d'
                let kill_busy = 1
            elseif kill_busy == 1
                "end of autoreg
                if line =~ '\/\/End of automatic reg'
                    "call deletebufline('%',idx)
                    execute ':'.idx.'d'
                    break
                "abnormal end
                elseif line =~ 'endmodule' || idx == line('$')
                    echohl ErrorMsg | echo "Error running KillAutoReg! Kill abnormally till the end!"| echohl None
                    break
                "middle
                else
                    "call deletebufline('%',idx)
                    execute ':'.idx.'d'
                endif
            else
                let idx = idx + 1
                "never start, normal end 
                if line =~ 'endmodule' || idx == line('$')
                    break
                endif
            endif 
        endwhile
    else
        echohl ErrorMsg | echo "Error running KillAutoReg! Kill line not match /*autoreg*/ !"| echohl None
    endif

    "cursor back
    call cursor(orig_idx,orig_col)
endfunction 
"}}}2

"AutoReg-Draw
"DrawReg 按格式输出例化register{{{2
"--------------------------------------------------
" Function: DrawReg
" Input: 
"   reg_names : new reg names for align
"   reg_list : old reg name list
"
" Description:
" e.g draw reg sequences
"    0     1             2      3            4         5
"   [type, specify type, width, signal_name, resolved, seq]
"   ['reg', 'freg', '', 'a', 1, sequence]
"   ['reg', 'creg', '[10:0]', 'b', 1, sequence]
"       reg             a;
"       reg  [10:0]     b;
"
" Output:
"   line that's aligned
"   e.g
"       reg  [WIDTH1:WIDTH2]     reg_name;
"---------------------------------------------------
function s:DrawReg(reg_names,reg_list)
    let prefix = s:autodef_st_prefix
    let reg_list = copy(a:reg_list)

    "guarantee spaces width{{{3
    let max_lname_len = 0
    let max_rsemicol_len = 0
    for name in keys(a:reg_names)
        "    0     1             2      3            4         5
        "   [type, specify type, width, signal_name, resolved, seq]
        let value = a:reg_names[name]
        let type = value[0]
        if type == 'reg'
            let name = value[3]
            let width = value[2]
            "calculate maximum len of position to Draw
            "let line = prefix.'reg'.'  '.width.width2name.name.name2semicol.semicol
            if g:atv_autodef_logic == 1
                let max_lname_len = max([max_lname_len,len(prefix)+len('logic ')+len(width)+4,g:atv_autodef_name_pos])
            else 
                let max_lname_len = max([max_lname_len,len(prefix)+len('reg  ')+len(width)+4,g:atv_autodef_name_pos])
            endif
            let max_rsemicol_len = max([max_rsemicol_len,max_lname_len+len(name)+4,g:atv_autodef_sym_pos])
        endif
    endfor
    "}}}3

    "draw reg{{{3
    let lines = []

    "reg_list can be changed in function, therefore record if it's empty first
    if reg_list == []
        let reg_list_empty = 1
    else
        let reg_list_empty = 0
    endif

    "recover freg_seqs & creg_seqs{{{4
    let freg_seqs = {}
    let creg_seqs = {}
    for name in keys(a:reg_names)
        "Format reg sequences
        "    0     1             2      3            4         5
        "   [type, specify type, width, signal_name, resolved, seq]
        let value = a:reg_names[name]
        let stype = value[1]
        let seq = value[5]
        if stype == 'freg'
            call extend(freg_seqs,{seq : value})
        endif
        if stype == 'creg'
            call extend(creg_seqs,{seq : value})
        endif
    endfor
    "}}}4

    "darw //Start of automatic reg{{{4
    call add(lines,prefix.'//Start of automatic reg')
    "}}}4

    "darw //Define flip-flop registers here{{{4
    call add(lines,prefix.'//Define flip-flop registers here')
    "}}}4

    "draw freg{{{4
    for seq in sort(map(keys(freg_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = freg_seqs[seq]
        "Format reg sequences
        "    0     1             2      3            4         5
        "   [type, specify type, width, signal_name, resolved, seq]

        "width
        let width = value[2]

        "width2name
        let width2name = repeat(' ',max_lname_len-len(prefix)-len(width)-len('reg  '))

        "name
        let name = value[3]

        "name2semicol
        "don't align tail if config
        if g:atv_autodef_tail_nalign == 1
            let name2semicol = ''
        else
            let name2semicol = repeat(' ',max_rsemicol_len-max_lname_len-len(name))
        endif

        "semicol
        let semicol = ';'

        "Draw reg by config
        "empty list, default
        if reg_list_empty == 1
            if g:atv_autodef_logic == 1
                let line = prefix.'logic'.' '.width.width2name.name.name2semicol.semicol
            else
                let line = prefix.'reg'.'  '.width.width2name.name.name2semicol.semicol
            endif
        "update list,draw reg by config
        else
            if g:atv_autodef_logic == 1
                let line = prefix.'logic'.' '.width.width2name.name.name2semicol.semicol
            else
                let line = prefix.'reg'.'  '.width.width2name.name.name2semicol.semicol
            endif
            "process //REG_NEW
            let reg_idx = index(reg_list,name) 
            "name not exist in old reg_list, add //REG_NEW
            if reg_idx == -1
                if g:atv_autodef_reg_new == 1
                    let line = line . ' // REG_NEW'
                else
                    let line = line
                endif
            "name already exist in old reg_list,cover
            else
                let line = line
                call remove(reg_list,reg_idx)
            endif
        endif
        "process //unresolved
        if g:atv_autodef_unresolved_flag == 1
            let resolved = value[4]
            if resolved == 0
                let line = line.'// unresolved'
            else
                let line = line
            endif
        endif

        call add(lines,line)

    endfor
    "}}}4

    "darw //Define combination registers here{{{4
    call add(lines,prefix.'//Define combination registers here')
    "}}}4

    "draw creg{{{4
    for seq in sort(map(keys(creg_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = creg_seqs[seq]
        "Format reg sequences
        "    0       1         2       3       4            5 
        "   [type, sequence, width1, width2, signal_name, lines]

        "width
        let width = value[2]

        "width2name
        let width2name = repeat(' ',max_lname_len-len(prefix)-len(width)-len('reg  '))

        "name
        let name = value[3]

        "name2semicol
        "don't align tail if config
        if g:atv_autodef_tail_nalign == 1
            let name2semicol = ''
        else
            let name2semicol = repeat(' ',max_rsemicol_len-max_lname_len-len(name))
        endif

        "semicol
        let semicol = ';'

        "Draw reg by config
        "empty list, default
        if reg_list_empty == 1
            if g:atv_autodef_logic == 1
                let line = prefix.'logic'.' '.width.width2name.name.name2semicol.semicol
            else
                let line = prefix.'reg'.'  '.width.width2name.name.name2semicol.semicol
            endif
        "update list,draw reg by config
        else
            if g:atv_autodef_logic == 1
                let line = prefix.'logic'.' '.width.width2name.name.name2semicol.semicol
            else
                let line = prefix.'reg'.'  '.width.width2name.name.name2semicol.semicol
            endif
            "process //REG_NEW
            let reg_idx = index(reg_list,name) 
            "name not exist in old reg_list, add //REG_NEW
            if reg_idx == -1
                if g:atv_autodef_reg_new == 1
                    let line = line . ' // REG_NEW'
                else
                    let line = line
                endif
            "name already exist in old reg_list,cover
            else
                let line = line
                call remove(reg_list,reg_idx)
            endif
        endif
        "process //unresolved
        if g:atv_autodef_unresolved_flag == 1
            let resolved = value[4]
            if resolved == 0
                let line = line.'// unresolved'
            else
                let line = line
            endif
        endif

        call add(lines,line)

    endfor
    "}}}4

    if reg_list == []
    "remain register in reg_list
    else
        if g:atv_autodef_reg_del == 1
            for name in reg_list
                let line = prefix.'//REG_DEL: Register '.name.' has been deleted.'
                call add(lines,line)
            endfor
        endif
    endif

    "draw //End of automatic reg{{{4
    call add(lines,prefix.'//End of automatic reg')
    "}}}4

    "}}}3

    if lines == []
        echohl ErrorMsg | echo "Error reg_names input for function DrawReg! reg_names is empty!" | echohl None
    endif

    return lines

endfunction
"}}}2

"-------------------------------------------------------------------
"                             AutoWire
"-------------------------------------------------------------------
"AutoWire-Get
"GetWire 获取wire{{{2
"--------------------------------------------------
" Function: GetWire
" Input: 
"   lines : all lines to get wire
" Description:
"   Get wire info from instantce and assign block
"   e.g
"   module_name
"   inst_name
"   (
"       .clk(clk),
"       .rst(rst),
"       .port_m(port_m),
"       .c(c),
"       .port_n(port_n),
"       .port_n_valid(port_n_valid)
"   );
"
"   assign d = c_i + a_i;
"
"   e.g wire sequences
"   ['awire', seq, 'c0', 'c0', 'd', lines]
"   ['iwire', seq, 9,    0, 'c', lines]
"
" Output:
"   list of wire sequences
"    0       1         2       3       4            5 
"   [type, sequence, width1, width2, signal_name, lines]
"---------------------------------------------------
function s:GetWire(lines)
    let lines = copy(a:lines)
    let wire_names = s:GetAllSig(a:lines,'wire')
    return wire_names
endfunction
"}}}2

"GetaWire 获取assign类型wire{{{2
"--------------------------------------------------
" Function: GetaWire
" Input: 
"   lines : all lines to assign wire
" Description:
"   Get awire info from assign block
" Output:
"   width_names    
"    0     1            2      3               4            5                6             7
"   [seqs, signal_name, lines, left_width_nrs, left_widths, right_width_nrs, right_widths, right_signal_link]
"---------------------------------------------------
function s:GetaWire(lines)
    let idx = 1
    let seq = 0
    let width_names = {}
    let reg_names = {}

    while idx < len(a:lines)
        "skip comment line
        let idx = g:AutoVerilog_SkipCommentLine(0,idx,a:lines)
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        let line = a:lines[idx-1]
        "delete // comment
        let line = substitute(line,'\/\/.*$','','')

        let assign_flag = 0
        "find assign wire
        if line =~ '^\s*\<assign\>\s*.*[^=]=[^=].*;\s*$'
            let assign_flag = 1
        elseif line =~ '^\s*\<assign\>\s*.*[^=]=[^=][^;]*$'
            let assign_flag = 1
            let idx_inblock = idx + 1
            let multi_line = line
            "find signals in block
            while 1
                "skip comment line
                let idx_inblock = g:AutoVerilog_SkipCommentLine(0,idx_inblock,a:lines)
                if idx_inblock == -1
                    echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
                endif
                let line = a:lines[idx_inblock-1]
                let line = substitute(line,'\/\/.*$','','')
                "meet end break
                if line =~ ';\s*$'
                    let multi_line = multi_line.line
                    break
                "meet another always block, assign statement, wire/reg or instance, break
                elseif line =~ '^\s*'.s:autodef_VlogTypeCalcs || line =~ '^\s*'.s:autodef_VlogTypeDatas
\               || line =~ '/\*\<autoinst\>\*/' || line =~ '\s*\.\w\+(.*)' 
\               || idx_inblock == len(a:lines) || line =~ '^\s*\<endmodule\>' 
                    break
                else
                    let multi_line = multi_line.line
                endif
                let idx_inblock = idx_inblock + 1
            endwhile
            let line = multi_line
        else
            let assign_flag = 0
        endif

        if assign_flag == 1
            "match assign a[2:0] = ...; or assign {a,b[1:0],c} = ...;
            "exception:
            "1. for (i=0;i<30;i=i+1)
            if line =~ '^\s*\<assign\>\s*\w\+\s*\(\[.*\]\)\?\s*[^=]=[^=]' || line =~ '^\s*\<assign\>\s*{.*}'
                let left = matchstr(line,'\<assign\>\s*\zs.\{-\}\ze\s*=[^=]')
                let right = matchstr(line,'\<assign\>\s*.\{-\}\s*=\zs[^=].*\ze\s*')

                "get name first
                let reg_name_list = s:GetSigName(left)

                "width_names    
                "    0     1            2      3               4            5                6             7
                "   [seqs, signal_name, lines, left_width_nrs, left_widths, right_width_nrs, right_widths, right_signal_link]

                "sigle signal, find its signal width 
                if len(reg_name_list) == 1
                    let seq = seq + 1
                    let reg_name = reg_name_list[0]
                    "find width from left side, e.g. reg_a[4:0] (same time initialize width_names)
                    let width_names = s:GetLeftWidth(left,seq,reg_name,line,width_names)

                    "find width from right side. e.g. 3'd5 reg_b[4:3]
                    let width_names = s:GetRightWidth(right,reg_name,width_names)

                "multi signal concatenation, don't calculate signal width anymore. e.g. {reg_a,reg_b,reg_c[2:0]}
                else
                    for reg_name in reg_name_list
                        let seq = seq + 1
                        let width_names = s:GetLeftWidth(reg_name,seq,reg_name,line,width_names)
                    endfor
                endif
            endif
        endif
        let idx = idx + 1
    endwhile

    return width_names

endfunction
"}}}2

"GetiWire 获取inst类型wire{{{2
"--------------------------------------------------
" Function: GetiWire
" Input: 
"   lines : lines to get inst io wire
" Description:
"   Get inst io wire info from lines
"   e.g
"   module_name #(
"       .A_PARAMETER (A_PARAMETER)
"       .B_PARAMETER (B_PARAMETER)
"   )
"   inst_name
"   (
"       .clk(s_clk),
"       .rst(s_rst),
"       .in_test(10'd0),
"       /*autoinst*/
"       .port_a(port_a_o[4:0]),
"       .port_b_valid(port_b_valid),
"       .port_b(port_b)
"   );
"
" Output:
"   width_names    
"    0     1            2      3             4            5         6
"   [seqs, signal_name, lines, module_names, conn_widths, resolved, stype]
"---------------------------------------------------
function s:GetiWire(lines,files,modules,reg_width_names,decl_reg,io_names)
    let width_names = {}

    "Get current module io
    let module_io_names = copy(a:io_names)

    "Delete Inst Parameter lines
    let lines = s:GetiWire_DelPara(a:lines)

    let idx = 0
    let seq = 0
    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')
    "Progressbar
    if s:atv_pb_en == 1
        let pb = NewSimpleProgressBar("Getting inst wire :",len(lines)) 
    endif
    while idx < len(lines)
        let idx = idx + 1
        if s:atv_pb_en == 1
            call pb.incr(1)
        endif

        "Skip Comment{{{3
        let idx = g:AutoVerilog_SkipCommentLine(2,idx,lines)  "skip pair comment line
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        let line = lines[idx-1]
        "delete // comment
        let line = substitute(line,'\/\/.*$','','')
        "}}}3

        "Get module_name & inst_io_names{{{3
        "find instance line e.g. .inst_a(conn_b),
        let idx2 = 0
        if line =~ '\.\s*\w\+\s*(.\{-\})'
            "
            "Put cursor to /*autoinst*/ line
            call cursor(idx,1)
            try
                "Get module_name & inst_name
                let [module_name,inst_name,idx1,idx2,idx3] = g:AutoVerilog_GetInstModuleName()

                "Get io names {name: value}
                if has_key(a:modules,module_name)
                    let file = a:modules[module_name]
                    let dir = a:files[file]
                    let inst_io_names = g:AutoVerilog_GetIO(readfile(dir.'/'.file),'name')
                else
                    echohl ErrorMsg | echo "file: ".module_name.".v does not exist in cur dir ".getcwd() | echohl None
                    let inst_io_names = {}
                endif
            endtry
        endif
        "}}}3
        
        "Get inst wire{{{3
        "
        "  .port_a  (   connection_b[10:0]  )
        "    |              |          |
        "   port           conn       conn_width
        "  
        "  port_width can be found in the instance file's io declaration
        "
        "in case abnormal get module_name, idx2 must be bigger than idx
        if idx2 >= idx
            "echo 'module_name = '.module_name
            for idx in range(idx1,idx2)
                let line = lines[idx-1]
                "delete comment
                let line = substitute(line,'\/\/.*$','','')
                " [^.] is used to find only one inst
                " * is used to avoid bracket inside braket
                "e.g. .do(r_tx_data_12[(2+3-1:0)]));
                while line =~ '\.\s*\w\+\s*([^.]*)'
                    let seq = seq + 1
                    let port = matchstr(line,'\.\s*\zs\w\+\ze\s*([^.]*)')
                    let conn = matchstr(line,'\.\s*\w\+\s*(\s*\zs[^.]*\ze\s*)')    "connection
                    "there might exist double bracket for this kind of match,delete them
                    "e.g. .do(r_tx_data_12)); match conn will be r_tx_data_12)
                    while conn =~ ')\s*$'
                        let conn = substitute(conn,')\s*$','','')
                    endwhile
                    let conn_name = matchstr(conn,'\w\+')                           "connection name
                    let conn_width = matchstr(conn,'\[.*\]')                        "connection width

                    "record inst line here
                    let inst_line = line

                    "delete match pattern for next loop
                    "used for multi inst in the same line e.g. .wire_a(wire_a), .wire_b(wire_b)
                    let line = substitute(line,'\.\s*\w\+\s*([^.]*)','','')

                    "only find wire,omit useless pattern 
                    "e.g.   .wire_a(1'b1) .wire_b() .wire_c(0)
                    if (substitute(conn,'\w\+\s*\(\[.*\]\)\?\s*','','') != '') || (substitute(conn,'\s*','','') == '') || (substitute(conn,'\s*\d\+\s*','','') == '')
                        continue
                    endif

                    "find wire status from several aspects:
                    "  ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
                    "  | status |     definition      |             type             |  result   |  resolved  |
                    "  ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
                    "  |   -1   | error get from inst |              /               |   wire    | unresolved |
                    "  +--------+---------------------+------------------------------+-----------+------------+
                    "  |   0    |  besides all below  |              /               |   wire    | unresolved |
                    "  +--------+---------------------+------------------------------+-----------+------------+
                    "  |   1    |   define in inst    |         output/inout         |   wire    |  resolved  |
                    "  +--------+---------------------+------------------------------+-----------+------------+
                    "  |   2    |   define in inst    |            input             | undefined |  resolved  |
                    "  +--------+---------------------+------------------------------+-----------+------------+
                    "  |   3    |  define in current  |             reg              | not wire  |     /      |
                    "  +--------+---------------------+------------------------------+-----------+------------+
                    "  |   4    |  define in current  | output/inout/input(reg/wire) |  defined  |     /      |
                    "  +--------+---------------------+------------------------------+-----------+------------+
                    "  status priority 4=3 > 2=1 > 0
                    "
                    let wire_status = 0
                    let stype = 'iwire'

                    "if it's not input(output/inout), it must be wire
                    if has_key(inst_io_names,port)
                        "    0     1         2       3       4       5            6          7
                        "   [type, sequence, io_dir, width1, width2, signal_name, last_port, line ]
                        let value = inst_io_names[port] 
                        let io_dir = value[2]
                        if io_dir != 'input'
                            let wire_status = 1
                        else
                            let wire_status = 2
                        endif
                        "specify type to substitute iwire
                        let type = value[0]
                        if type == 'logic' || type == 'real'
                            let stype = type
                        else
                            let stype = 'iwire'
                        endif
                    else
                        let wire_status = -1
                        echohl ErrorMsg | echo "Error when get ".port." from ".module_name| echohl None
                    endif

                    "if it's reg, it can't be wire
                    if ( has_key(a:reg_width_names,conn_name) ) || ( index(a:decl_reg,conn_name) != -1 )
                        let wire_status = 3
                    endif

                    "if it's io, it can't be used to declare wire
                    if has_key(module_io_names,conn_name) 
                        let wire_status = 4
                    endif

                    "use only signal that can be wire
                    if wire_status <= 2
                        "if error get inst wire from inst file, unresolved
                        if wire_status == -1
                            let conn_width = conn_width
                        else
                            "if connection width not exist, use port_width
                            if conn_width == '' 
                                if value[3] == 'c0' || value[4] == 'c0'
                                    let port_width = ''
                                else
                                    let port_width = '['.value[3].':'.value[4].']'
                                endif
                                let conn_width = port_width
                            "if conneciton width exist, use connection width
                            else
                                let conn_width = conn_width
                            endif
                        endif

                        "inst wire
                        "       .port_a (port_a_o [4:0]),
                        if has_key(width_names,conn_name)
                            let old_value = width_names[conn_name]
                            let seqs = add(old_value[0],seq)
                            let inst_lines = add(old_value[2],inst_line)
                            let module_names = add(old_value[3],module_name)
                            let conn_widths = add(old_value[4],conn_width)
                        else
                            let seqs = [seq]
                            let inst_lines = [inst_line]
                            let module_names = [module_name]
                            let conn_widths = [conn_width]
                        endif

                        "resolved
                        if wire_status <= 0
                            let resolved = 0
                        else
                            let resolved = 1
                        endif

                                "   width_names
                                "    0     1            2           3             4            5         6
                                "   [seqs, signal_name, lines,      module_names, conn_widths, resolved, type]
                        let value = [seqs, conn_name,   inst_lines, module_names, conn_widths, resolved, stype]
                        
                        call extend(width_names,{conn_name : value})
                        "echo 'name = '.conn_name.join(conn_widths)
                        "if wire_status != -1
                        "    echo 'inst = '.port.port_width
                        "else
                        "    echo 'inst = '.port.''
                        "endif

                    endif
                endwhile
            endfor
            if s:atv_pb_en == 1
                call pb.incr(idx2-idx)
            endif
            let idx = idx2
        endif
        "}}}3
        
    endwhile
    "Put cursor back to original position
    call cursor(orig_idx,orig_col)
    "Progressbar restore
    if s:atv_pb_en == 1
        call pb.restore()
    endif

    return width_names

endfunction
"}}}2

"GetiWire_DelPara 删除inst parameter避免阻碍获取inst类型wire{{{2
"--------------------------------------------------
" Function: GetiWire_DelPara
" Input: 
"   lines : lines to delete
" Description:
"   Delete only inst parameter lines
"   e.g
"   module_name #(
"       .A_PARAMETER (A_PARAMETER),
"       .B_PARAMETER (B_PARAMETER)
"   )
"   inst_name
"   ( ...  );
"
"   after deleteion: 
"
"   module_name #(
"       
"       
"   )
"   inst_name
"   ( ...  );
"
"   Delete // comments by the way
" Output:
"   lines after deletion
"---------------------------------------------------
function s:GetiWire_DelPara(lines)
    let idx = 0
    let flag_num = 0
    let flag_lbracket = 0
    let flag_rbracket = 0
    let pdel_lines = []
    let multi_line = ''
    while idx < len(a:lines)
        let idx = idx + 1
        let line = a:lines[idx-1]
        "delete comment
        let line = substitute(line,'\/\/.*$','','')
        "record #
        if line =~ '#'
            let multi_line = ''
            let flag_num = 1
            let flag_rbracket = 0
            let flag_lbracket = 0
        endif
        "find #(
        if flag_num == 1 
            let multi_line = multi_line.line
            "still find
            if multi_line =~ '#\s*$' 
            "find line
            elseif multi_line =~ '#\s*(' 
                let flag_lbracket = 1
            "abonormal end
            else
                let flag_num = 0
            endif
        endif
        "find inst parameter
        if flag_num == 1 && flag_lbracket == 1 && flag_rbracket == 0 
            while line =~ '\.\s*\w\+\s*([^.]*)'
                "when match, first delete multiple inner bracket
                "e.g. .ADDR_CFG_LAST ( 32*(ROOT_CHN_NUM) )
                let inner_bracket = matchstr(line,'([^()]*)')
                if line =~ '\V'.matchstr(line,'\.s*\w\+\s*').inner_bracket
                    let line = substitute(line,'\V'.matchstr(line,'\.s*\w\+\s*').inner_bracket,'','')
                else
                    let line = substitute(line,'([^()]*)','','')
                    continue
                endif
            endwhile
        endif
        "end
        if flag_num == 1 && flag_lbracket == 1 && line =~ ')' 
            let flag_rbracket = 1
            let flag_lbracket = 0
            let flag_num = 0
        endif
        call add(pdel_lines,line)
    endwhile
    return pdel_lines
endfunction
"}}}2

"GetDeclWire 获取已经声明的wire{{{2
"--------------------------------------------------
" Function: GetDeclWire
" Input: 
"   N/A
" Description:
"   lines : lines to get declared wire
"
" e.g. get decl_wire and auto_wire
"
"    wire [3:0]                  m                               ;
"    wire [4:0]                  n                               ;
"    /*autowire*/
"    //Start of automatic wire
"    //Define assign wires here
"    wire [3:0]                  a                               ;
"    wire [WIDTH-1:0]            qqq                             ;
"    //Define instance wires here
"    wire [5:0]                  iwire;
"    //End of automatic wire
"
" Output:
"   decl_wire : wire declared outside /*autowire*/
"   auto_wire : wire declared inside /*autowire*/
" e.g.
"   decl_wire = [m,n]
"   auto_wire = [a,qqq,iwire]
"---------------------------------------------------
function s:GetDeclWire(lines)
    let decl_wire = []
    let auto_wire = []
    let idx = 1

    while idx < len(a:lines)
        "skip comment line
        let idx = g:AutoVerilog_SkipCommentLine(2,idx,a:lines)
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        let line = a:lines[idx-1]

        "comment detect,judege if it's start
        if line =~ '\/\/.*$'
            if line =~ '\/\/Start of automatic wire'
                "start of autowire
                while 1
                    let idx = idx + 1
                    let line = getline(idx)
                    "end of autowire
                    if line =~ '\/\/End of automatic wire'
                        break
                    "abnormal end
                    elseif line =~ 'endmodule' || idx == line('$')
                        echohl ErrorMsg | echo "Error running GetDeclWire! Get //Start of automatic wire but abonormally quit!"| echohl None
                        break
                    "middle
                    elseif line =~ '^\s*wire'
                        let name = matchstr(line,'^\s*wire\s\+\(\[.*\]\)\?\s*\zs\w\+\ze')
                        call add(auto_wire,name)
                    endif
                endwhile
            else
                "delete comment
                let line = substitute(line,'\/\/.*$','','')
            endif
        endif

        "match wire[1:0]a; or wire b;
        let wire_pattern = '^\s*wire\s*\(\[.\{-\}\]\)\s*.\{-\}\s*;\s*'.'\|'.'^\s*wire\s\+.\{-\}\s*;\s*'
        let match_pattern = '^\s*wire\s*\(\[.\{-\}\]\)\s*\zs.\{-\}\ze\s*;\s*'.'\|'.'^\s*wire\s\+\zs.\{-\}\ze\s*;\s*'

        while line =~ wire_pattern
            "delete abnormal
            if line =~ '\<signed\>\|\<unsigned\>'
                let line = substitute(line,'\<signed\>\|\<unsigned\>','','')
            endif
            let names = matchstr(line,match_pattern)
            "in case style of wire a = {b,c,d};
            let names = substitute(names,'\(\/\/\)\@<!=.*$','','')
            "in case style of wire [1:0] a,b,c;
            for name in split(names,',')
                let name = matchstr(name,'\w\+')
                call add(decl_wire,name)
            endfor
            let line = substitute(line,wire_pattern,'','')
        endwhile

        let idx = idx + 1
    endwhile

    return [decl_wire,auto_wire] 
endfunction
"}}}2

"AutoWire-Kill
"KillAutoWire 删除所有自动线网声明"{{{2
"--------------------------------------------------
" Function: KillAutoWire
" Input: 
"   Must put cursor to /*autowire*/ position
" Description:
" e.g kill all declaration after /*autowire*/
"    /*autowire*/
"    //Start of automatic wire
"    //Define assign wires here
"    wire [3:0]                  a                               ;
"    wire [WIDTH-1:0]            qqq                             ;
"    //Define instance wires here
"    wire [5:0]                  iwire;
"    //End of automatic wire
"
"   --------------> after KillAutoWire
"
"    /*autowire*/
"
" Output:
"   line after kill
"   kill all between //Start of automatic wire & //End of automatic wire
"---------------------------------------------------
function s:KillAutoWire() 
    let orig_idx = line('.')
    let orig_col = col('.')
    let idx = line('.')
    let line = getline(idx)
    let kill_busy = 0
    if line =~ '/\*\<autowire\>'
        "keep current line
        let idx = idx + 1
        while 1
            let line = getline(idx)
            "start of autowire
            if line =~ '\/\/Start of automatic wire'
                execute ':'.idx.'d'
                let kill_busy = 1
            elseif kill_busy == 1
                "end of autowire
                if line =~ '\/\/End of automatic wire'
                    "call deletebufline('%',idx)
                    execute ':'.idx.'d'
                    break
                "abnormal end
                elseif line =~ 'endmodule' || idx == line('$')
                    echohl ErrorMsg | echo "Error running KillAutoWire! Kill abnormally till the end!"| echohl None
                    break
                "middle
                else
                    "call deletebufline('%',idx)
                    execute ':'.idx.'d'
                endif
            else
                let idx = idx + 1
                "never start, normal end 
                if line =~ 'endmodule' || idx == line('$')
                    break
                endif
            endif 
        endwhile
    else
        echohl ErrorMsg | echo "Error running KillAutoWire! Kill line not match /*autowire*/ !"| echohl None
    endif

    "cursor back
    call cursor(orig_idx,orig_col)
endfunction 
"}}}2

"AutoWire-Draw
"DrawWire 按格式输出例化wire{{{2
"--------------------------------------------------
" Function: DrawWire
" Input: 
"   wire_names : new wire names for align
"   wire_list : old wire name list
"
" Description:
" e.g draw wire sequences
"    0     1             2      3            4         5
"   [type, specify type, width, signal_name, resolved, seq]
"   ['wire', 'awire', '', 'a', 1, sequence]
"   ['wire', 'iwire', '[10:0]', 'b', 1, sequence]
"       wire            a;
"       wire [10:0]     b;
"
" Output:
"   line that's aligned
"   e.g
"       wire  [WIDTH1:WIDTH2]     wire_name;
"---------------------------------------------------
function s:DrawWire(wire_names,wire_list)
    let prefix = s:autodef_st_prefix
    let wire_list = copy(a:wire_list)

    "guarantee spaces width{{{3
    let max_lname_len = 0
    let max_rsemicol_len = 0
    for name in keys(a:wire_names)
        "    0     1             2      3            4         5
        "   [type, specify type, width, signal_name, resolved, seq]
        let value = a:wire_names[name]
        let type = value[0]
        let stype = value[1]
        if type == 'wire'
            let name = value[3]
            let width = value[2]
            "calculate maximum len of position to Draw
            "let line = prefix.'wire'.' '.width.width2name.name.name2semicol.semicol
            if stype == 'iwire' || stype == 'awire'
                let stype = 'wire'
            else
                "logic & real
            endif
            if g:atv_autodef_logic == 1
                let max_lname_len = max([max_lname_len,len(prefix)+len('logic ')+len(width)+4,g:atv_autodef_name_pos])
            else 
                let max_lname_len = max([max_lname_len,len(prefix)+len(stype)+len(' ')+len(width)+4,g:atv_autodef_name_pos])
            endif
            let max_rsemicol_len = max([max_rsemicol_len,max_lname_len+len(name)+4,g:atv_autodef_sym_pos])
        endif
    endfor
    "}}}3

    "draw wire{{{3
    let lines = []

    "wire_list can be changed in function, therefore record if it's empty first
    if wire_list == []
        let wire_list_empty = 1
    else
        let wire_list_empty = 0
    endif

    "recover awire_seqs & iwire_seqs{{{4
    let awire_seqs = {}
    let iwire_seqs = {}
    for name in keys(a:wire_names)
        "Format wire sequences
        "    0     1             2      3            4         5
        "   [type, specify type, width, signal_name, resolved, seq]
        let value = a:wire_names[name]
        let stype = value[1]
        let seq = value[5]
        if stype == 'awire'
            call extend(awire_seqs,{seq : value})
        endif
        if stype == 'iwire' || stype == 'logic' || stype == 'real'
            call extend(iwire_seqs,{seq : value})
        endif
    endfor
    "}}}4

    "darw //Start of automatic wire{{{4
    call add(lines,prefix.'//Start of automatic wire')
    "}}}4

    "darw //Define assign wires here{{{4
    call add(lines,prefix.'//Define assign wires here')
    "}}}4

    "draw awire{{{4
    for seq in sort(map(keys(awire_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = awire_seqs[seq]
        "Format wire sequences
        "    0     1             2      3            4         5
        "   [type, specify type, width, signal_name, resolved, seq]

        "width
        let width = value[2]

        "width2name
        let width2name = repeat(' ',max_lname_len-len(prefix)-len(width)-len('wire '))

        "name
        let name = value[3]

        "name2semicol
        "don't align tail if config
        if g:atv_autodef_tail_nalign == 1
            let name2semicol = ''
        else
            let name2semicol = repeat(' ',max_rsemicol_len-max_lname_len-len(name))
        endif

        "semicol
        let semicol = ';'

        "Draw wire by config
        "empty list, default
        if wire_list_empty == 1
            if g:atv_autodef_logic == 1
                let line = prefix.'logic'.' '.width.width2name.name.name2semicol.semicol
            else
                let line = prefix.'wire'.' '.width.width2name.name.name2semicol.semicol
            endif
        "update list,draw wire by config
        else
            if g:atv_autodef_logic == 1
                let line = prefix.'logic'.' '.width.width2name.name.name2semicol.semicol
            else
                let line = prefix.'wire'.' '.width.width2name.name.name2semicol.semicol
            endif
            "process //WIRE_NEW
            let wire_idx = index(wire_list,name) 
            "name not exist in old wire_list, add //WIRE_NEW
            if wire_idx == -1
                if g:atv_autodef_wire_new == 1
                    let line = line . ' // WIRE_NEW'
                else
                    let line = line
                endif
            "name already exist in old wire_list,cover
            else
                let line = line
                call remove(wire_list,wire_idx)
            endif
        endif
        "process //unresolved
        if g:atv_autodef_unresolved_flag == 1
            let resolved = value[4]
            if resolved == 0
                let line = line.'// unresolved'
            else
                let line = line
            endif
        endif

        call add(lines,line)

    endfor
    "}}}4

    "darw //Define instance wires here{{{4
    call add(lines,prefix.'//Define instance wires here')
    "}}}4

    "draw iwire{{{4
    for seq in sort(map(keys(iwire_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = iwire_seqs[seq]
        "Format wire sequences
        "    0     1             2      3            4         5
        "   [type, specify type, width, signal_name, resolved, seq]

        "width
        let width = value[2]

        "width2name
        let stype = value[1]
        if stype == 'iwire' || stype == 'awire'
            let stype = 'wire'
        else
            "logic & real
        endif
        let width2name = repeat(' ',max_lname_len-len(prefix)-len(width)-len(stype)-len(' '))

        "name
        let name = value[3]

        "name2semicol
        "don't align tail if config
        if g:atv_autodef_tail_nalign == 1
            let name2semicol = ''
        else
            let name2semicol = repeat(' ',max_rsemicol_len-max_lname_len-len(name))
        endif

        "semicol
        let semicol = ';'

        "Draw wire by config
        "empty list, default
        if wire_list_empty == 1
            if g:atv_autodef_logic == 1
                let line = prefix.'logic'.' '.width.width2name.name.name2semicol.semicol
            else
                let line = prefix.stype.' '.width.width2name.name.name2semicol.semicol
            endif
        "update list,draw wire by config
        else
            if g:atv_autodef_logic == 1
                let line = prefix.'logic'.' '.width.width2name.name.name2semicol.semicol
            else
                let line = prefix.stype.' '.width.width2name.name.name2semicol.semicol
            endif
            "process //WIRE_NEW
            let wire_idx = index(wire_list,name) 
            "name not exist in old wire_list, add //WIRE_NEW
            if wire_idx == -1
                if g:atv_autodef_wire_new == 1
                    let line = line . ' // WIRE_NEW'
                else
                    let line = line
                endif
            "name already exist in old wire_list,cover
            else
                let line = line
                call remove(wire_list,wire_idx)
            endif
        endif
        "process //unresolved
        if g:atv_autodef_unresolved_flag == 1
            let resolved = value[4]
            if resolved == 0
                let line = line.'// unresolved'
            else
                let line = line
            endif
        endif

        call add(lines,line)

    endfor
    "}}}4

    if wire_list == []
    "remain wire in wire_list
    else
        if g:atv_autodef_wire_del == 1
            for name in wire_list
                let line = prefix.'//WIRE_DEL: Wire '.name.' has been deleted.'
                call add(lines,line)
            endfor
        endif
    endif

    "draw //End of automatic wire{{{4
    call add(lines,prefix.'//End of automatic wire')
    "}}}4

    "}}}3

    if lines == []
        echohl ErrorMsg | echo "Error wire_names input for function DrawWire! wire_names is empty!" | echohl None
    endif

    return lines

endfunction
"}}}2

"-------------------------------------------------------------------
"                             AutoDef
"-------------------------------------------------------------------
"AutoDef-Kill
"KillAutoDef 删除所有自动线网声明"{{{2
"--------------------------------------------------
" Function: KillAutoDef
" Input: 
"   Must put cursor to /*autodef*/ position
" Description:
" e.g kill all declaration after /*autodef*/
"    /*autodef*/
"    //Start of automatic define
"    ...
"    //End of automatic define
"
"   --------------> after KillAutoDef
"
"    /*autodef*/
"
" Output:
"   line after kill
"   kill all between //Start of automatic define & //End of automatic define
"---------------------------------------------------
function s:KillAutoDef() 
    let orig_idx = line('.')
    let orig_col = col('.')
    let idx = line('.')
    let line = getline(idx)
    let kill_busy = 0
    if line =~ '/\*\<autodef\>'
        "keep current line
        let idx = idx + 1
        while 1
            let line = getline(idx)
            "start of autodef
            if line =~ '\/\/Start of automatic define'
                execute ':'.idx.'d'
                let kill_busy = 1
            elseif kill_busy == 1
                "end of autowire
                if line =~ '\/\/End of automatic define'
                    "call deletebufline('%',idx)
                    execute ':'.idx.'d'
                    break
                "abnormal end
                elseif line =~ 'endmodule' || idx == line('$')
                    echohl ErrorMsg | echo "Error running KillAutoDef! Kill abnormally till the end!"| echohl None
                    break
                "middle
                else
                    "call deletebufline('%',idx)
                    execute ':'.idx.'d'
                endif
            else
                let idx = idx + 1
                "never start, normal end 
                if line =~ 'endmodule' || idx == line('$')
                    break
                endif
            endif 
        endwhile
    else
        echohl ErrorMsg | echo "Error running KillAutoDef! Kill line not match /*autodef*/ !"| echohl None
    endif

    "cursor back
    call cursor(orig_idx,orig_col)
endfunction 
"}}}2

"AutoDef-Move 
"DefMove 移动所有自动线网声明"{{{2
"--------------------------------------------------
" Function: DefMove
" Input: 
"   
" Description:
"   Move all declaration outside
"   //Start of automatic define 
"   &
"   //End of automatic define
"   to the position below
"   //End of automatic define
"
" e.g.
"   reg [2:0]   a;
"   .....
"   //Start of automatic define
"   ....
"   reg [2:0]   b;
"   //End of automatic define
"   .....
"   reg [2:0]   c;
"
"   --------------> after DefMove
"
"   //Start of automatic define
"   ....
"   reg [2:0]   b;
"   //End of automatic define
"   reg [2:0]   a;
"   reg [2:0]   c;
"   .....
"
" Output:
"   line after move
"---------------------------------------------------
function s:DefMove() 
    let lines = getline(1,line('$'))
    let [keep_reg_list,upd_reg_list] = s:GetDeclReg(lines)
    let [keep_wire_list,upd_wire_list] = s:GetDeclWire(lines)
    let orig_idx = line('.')
    let orig_col = col('.')
    let idx = 0
    let keep_lines = []
    "mark all definie outside automatic define
    while idx < len(lines)
        let idx = idx + 1
        let idx = g:AutoVerilog_SkipCommentLine(2,idx,lines)  "skip pair comment line
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        let line = lines[idx-1]
        let orig_line = line
        if line =~ '\<signed\>\|\<unsigned\>'
            let line = substitute(line,'\<signed\>\|\<unsigned\>','','')
        elseif line =~ '\/\/.*$'
            let line = substitute(line,'\/\/.*$','','')
        endif
        for reg in keep_reg_list
            if line !~ '^\s*\/\/' && line =~ '^\s*reg\s\+\(\[.\{-\}\]\)\?\s*'.'\<'.reg.'\>'
                call add(keep_lines,orig_line)
                call remove(keep_reg_list,index(keep_reg_list,reg))
                execute ':'.idx.'normal A//keep_reg'
                break
            endif
        endfor
        for wire in keep_wire_list
            if line !~ '^\s*\/\/' && line =~ '^\s*wire\s\+\(\[.\{-\}\]\)\?\s*'.'\<'.wire.'\>'
                call add(keep_lines,orig_line)
                call remove(keep_wire_list,index(keep_wire_list,wire))
                execute ':'.idx.'normal A//keep_wire'
                break
            endif
        endfor
    endwhile
    call cursor(orig_idx,orig_col)
    "append all define
    call cursor(1,1)
    call search('\/\/End of automatic define','W')
    call append(line('.'),keep_lines)
    "delete all scattered define
    execute ':silent! '.'g/^\s*reg.*\/\/keep_reg/d'
    execute ':silent! '.'g/^\s*wire.*\/\/keep_wire/d'
    "cursor back
    call cursor(1,1)
    call search('\/\*autodef\*\/','W')
endfunction
"}}}2

"Only for test use!!!!!!!!!!
function TestAutoVerilog() "{{{2

"    let lines = getline(1,line('$'))
"    let [sig_names,io_names,reg_width_names,awire_width_names,iwire_width_names] = s:GetAllSig(lines,'all')
"
"    "test wire use {{{3
"
"    let lines = getline(1,line('$'))
"
"    "gather all signals together
"
"    let io_names = g:AutoVerilog_GetIO(lines,'name')
"    
"    let reg_names = reg_width_names
"
"    "test reg {{{4
"    let cnt0 = 0
"    for name in keys(reg_names)
"        let cnt0 += 1
"    endfor
"    "echo cnt0
"
"    let cnt1 = 0
"    for line in lines
"        if line =~ '^\s*reg\s.*;\s*.*$'
"            let name = matchstr(line,'^\s*reg\s*\(\[.*\]\)\?\s*\zs\w\+\ze\s*;\s*.*$')
"            let cnt1 += 1
"            "echo name
"            if has_key(reg_names,name)
"                call remove(reg_names,name)
"            else
"                "call append(line('$'),name)
"            endif
"        endif
"    endfor
"    "echo cnt1
"
"    let err_flag = 0
"    let err_regs = []
"    if cnt0 != cnt1
"        for reg in keys (reg_names)
"            let err_flag = 1
"            call add(err_regs,reg)
"        endfor
"        if err_flag == 1
"            echo 'err!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!'
"            echo cnt0
"            echo cnt1
"            call append(line('$'),'reg remain-----')
"            call append(line('$'),err_regs)
"        else
"            echo 'reg match right!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!'
"        endif
"    else
"        echo 'reg match right!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!'
"    endif
"    "}}}4
"    
"    "test wire {{{4
"    
"    "io wire
"    let iowire_names = {}
"    for name in keys(io_names)
"        "   [type, sequence, io_dir, width1, width2, signal_name, last_port, line ]
"        let value = io_names[name]
"        let type = value[0]
"        if type == 'wire' || type == 'none'
"            call extend(iowire_names, {name : value})
"        endif
"    endfor
"
"    "iwire and awire
"    let awire_width_names = copy(awire_width_names)
"    let iwire_width_names = copy(iwire_width_names)
"    let orig_awire_width_names = copy(awire_width_names)
"    let orig_iwire_width_names = copy(iwire_width_names)
"
"    "iwire{{{5
"    let cnt_iwire = 0
"    for wire in keys(iwire_width_names)
"        let cnt_iwire += 1
"    endfor
"
"    let cnt_assign_iwire = 0
"    let cnt_assign_wire = 0
"    for wire in keys (awire_width_names)
"        let cnt_assign_wire += 1
"        if has_key(iwire_width_names,wire)
"            let cnt_assign_iwire += 1
"            call remove(iwire_width_names,wire)
"            continue
"        endif
"    endfor
"
"    "declared wire in iwire
"    let cnt_decl_iwire = 0
"    let decl_wire = {}
"    for line in lines
"        if line =~ '^\s*wire.*;\s*.*$'
"            "let name = matchstr(line,'^\s*wire\s*\(\[.*\]\)\?\s*\zs\w\+\ze.*;\s*\(\/\/.*\)\?\s*$')
"            while line =~ '^\s*wire\s\+\(\[.\{-\}\]\)\?\s*.\{-\}\s*;\s*'
"                "delete abnormal
"                if line =~ '\<signed\>\|\<unsigned\>'
"                    let line = substitute(line,'\<signed\>\|\<unsigned\>','','')
"                elseif line =~ '\/\/.*$'
"                    let line = substitute(line,'\/\/.*$','','')
"                endif
"                let names = matchstr(line,'^\s*wire\s\+\(\[.\{-\}\]\)\?\s*\zs.\{-\}\ze\s*;\s*')
"                "in case style of wire a = {b,c,d};
"                let names = substitute(names,'\(\/\/\)\@<!=.*$','','')
"                "in case style of wire [1:0] a,b,c;
"                for name in split(names,',')
"                    let name = matchstr(name,'\w\+')
"                    call extend(decl_wire,{name : ""})
"                    if has_key(iwire_width_names,name)
"                        let cnt_decl_iwire += 1
"                        call remove(iwire_width_names,name)
"                    endif
"                endfor
"                let line = substitute(line,'^\s*wire\s\+\(\[.\{-\}\]\)\?\s*.\{-\}\s*;\s*','','')
"            endwhile
"        endif
"    endfor
"
"    if len(iwire_width_names) == 0
"        echo 'iwire match right!!!!!!!!!!!!!!!!!!!!!'
"    else
"        echo 'iwire not all match'
"        call append(line('$'),'iwire remain-----')
"        for name in keys ( iwire_width_names )
"            call append(line('$'),name)
"        endfor
"    endif
"    "}}}5
"    
"    "all wire {{{5
"    let all_wire_names = {}
"    let awire_width_names = orig_awire_width_names
"    let iwire_width_names = orig_iwire_width_names
"
"    for wire in keys(iwire_width_names)
"        call extend(all_wire_names,{wire : ""})
"    endfor
"
"    for wire in keys(awire_width_names)
"        call extend(all_wire_names,{wire : ""})
"    endfor
"
"    for wire in keys(iowire_names)
"        call extend(all_wire_names,{wire : ""})
"    endfor
"
"    for name in keys(decl_wire)
"        if has_key(all_wire_names,name)
"            call remove(decl_wire,name)
"        endif
"    endfor
"
"    if len(decl_wire) == 0
"        echo 'decl wire match right!!!!!!!!!!!!!!!!!!!!!'
"    else
"        echo 'decl wire not all match'
"        call append(line('$'),'decl wire remain-----')
"        for name in keys ( decl_wire)
"            call append(line('$'),name)
"        endfor
"    endif
"    "}}}5
"    
"    "}}}4
"
"   "}}}3
"
"    call AutoWire()

     let file = s:GetFileList()
     "let file = s:GetTags()
    
endfunction "}}}2

"-------------------------------------------------------------------
"                            Universal
"-------------------------------------------------------------------
"Universal-GetSigName
"{{{2 GetSigName 获取信号名称
"--------------------------------------------------
" Function: GetSigName
" Input: 
"   str : input string
" Description:
" e.g1
"   data[7:0]
"
" e.g2
"   {data1[7:0],data2[5:1],data3}
"
" Output:
"   list of names
"
" e.g1
"   [data]
"
" e.g2
"   [data1,data2,data3]
"---------------------------------------------------
function s:GetSigName(str)
    let name_list = []
    if a:str =~ '{.*}'
        let str = matchstr(a:str,'{\zs.*\ze}') 
        let str = substitute(str,'\s*','','g')        "delete redundant space
        let str_list = split(str,',')
        for str in str_list
            let name = matchstr(str,'\w\+')
            call add(name_list,name)
        endfor
    else
        let name_list = [matchstr(a:str,'\w\+')]
    endif
    return name_list
endfunction
"}}}2

"Universal-GetLeftWidth 
"GetLeftWidth 获取左半部分信号宽度{{{2
"--------------------------------------------------
" Function: GetLeftWidth
" Input:
"   left : left side of the sentence
"   seq : sequences of the signal
"   line : orginal line
"   width_names = {signal_name : value} 
" Description:
" e.g1
"   signal_a[3:0]
" e.g2
"   signal_a[WIDTH-1:0]
" e.g3
"   signal_a[2*3-1:0] signal_b[4/2-1:0]
" e.g4
"   signal_a[1]
"
"   seqs : record sequence list
"   lines : record orginal line list
"   left_width_nrs : record width list that's pure number
"   left_widths : record width list that's not a pure number, like WIDTH-1 or 2*3-1
"
" Output:
"   list of signal widths
"   value = 
"    0     1            2      3               4            5                6             7
"   [seqs, signal_name, lines, left_width_nrs, left_widths, right_width_nrs, right_widths, right_signal_link]
"---------------------------------------------------
function s:GetLeftWidth(left,seq,name,line,width_names)

    "    0     1            2      3               4
    "   [seqs, signal_name, lines, left_width_nrs, left_widths ......]

    "get value already exist in width_names
    if has_key(a:width_names,a:name)
        let old_value = a:width_names[a:name]
        let seqs = add(old_value[0],a:seq)
        let lines = add(old_value[2],a:line)
        let left_width_nrs = old_value[3]
        let left_widths = old_value[4]
        let right_width_nrs = old_value[5]
        let right_widths = old_value[6]
        let right_signal_link = old_value[7]
    else
        let seqs = [a:seq]
        let lines = [a:line]
        let left_width_nrs = []
        let left_widths = []
        let right_width_nrs = []
        let right_widths = []
        let right_signal_link = {}
    endif

    "get width
    "left have width
    if a:left =~ '\[.*\]'
        let width = matchstr(a:left,'\[.*\]')                 
        let width = substitute(width,'\s*','','g')          "delete redundant space
        "left have two width e.g. signal_t[2:0] signal_a[WIDTH-1:0]
        if width =~ '[.*:.*]'
            let width1 = matchstr(width,'\v\[\zs\S+\ze:.*\]')   
            let width2 = matchstr(width,'\v\[.*:\zs\S+\ze\]')
            "pure number width e.g. signal_a[3:0]
            if substitute(width1,'\d\+','','g') == '' && substitute(width2,'\d\+','','g') == ''
                call add(left_width_nrs,str2nr(width1))
                call add(left_width_nrs,str2nr(width2))
            "parameter type input width e.g. signal_a[WIDTH-1:0]
            "calculation type e.g. signal_a[2*3-1:0] signal_b[4/2-1:0]
            else
                call add(left_widths,[width1,width2])
            endif
        "left have one width of pure number e.g. [1]
        elseif width =~ '\[\d\]'
            call add(left_width_nrs,str2nr(matchstr(width,'\[\zs\d\ze\]')))
        "keep original  e.g. reg_a[cnt]
        else
            let width1 = matchstr(width,'\[\zs.*\ze\]')
            let width2 = ''
            call add(left_widths,[width1,width2])
        endif
    "left don't have width e.g. signal_a, add nothing
    else

    endif
    

    "pair up width_names
            "    0     1            2      3               4
            "   [seqs, signal_name, lines, left_width_nrs, left_widths ......]
    let value = [seqs, a:name,      lines, left_width_nrs, left_widths, right_width_nrs, right_widths, right_signal_link]

    call extend(a:width_names,{a:name : value})

    return a:width_names

endfunction
"}}}2

"Universal-GetRightWidth
"GetRightWidth 获取右半部分信号宽度{{{2
"--------------------------------------------------
" Function: GetRightWidth
" Input:
"   right : right side of the sentence
"   width_names = {signal_name : value} 
" Description:
" e.g1                                  
"   16'hffff;                           --------> right_width_nrs
"   `WIDTH'hffff;                       --------> right_widths
" e.g2
"   signal_a[3];                        --------> right_width_nrs
" e.g3
"   signal_a[WIDTH-1:0];                --------> right_widths
" e.g4
"   signal_a[2*3-1:0];signal_b[4/2-1:0];--------> right_widths
" e.g5
"   signal_a[5:0];                      --------> right_width_nrs
" e.g6                                  
"   signal_a; or ~signal_a; or !signal_a; --------> right_signal_link
" e.g7                                  
"   {signal_a,signal_b,signal_c[2:0]};    --------> right_signal_link
" e.g8                                  
"   signal_a&signal_b&signal_c[2:0];      --------> right_signal_link
" e.g9                                  
"   en ? signal_b : signal_c[2:0];        --------> right_signal_link
"
"   right_width_nrs : record width list that's pure number
"   right_widths : record width list that's not a pure number, like WIDTH-1 or 2*3-1
"   right_signal_link : record width that's link to a signal or a few signals
"
" Output:
"   list of signal widths
"   value = 
"    0     1            2      3               4            5                6             7
"   [seqs, signal_name, lines, left_width_nrs, left_widths, right_width_nrs, right_widths, right_signal_link]
"---------------------------------------------------
function s:GetRightWidth(right,name,width_names)

    "    0     1                    5                6             7
    "   [seqs, signal_name, ......, right_width_nrs, right_widths, right_signal_link]

    "value already exist in width_names
    let old_value = a:width_names[a:name]
    let right_width_nrs = old_value[5]
    let right_widths = old_value[6]
    let right_signal_link = old_value[7]

    "get width
    let right = substitute(a:right,'#`\?\w\+\(\.\w\+\)\?','','')  "for delay like #0.1
    let right = substitute(right,'\s*','','g')                    "delete redundant space

    "match M'bN or M'hN or M'dN
    "M may be `define or parameter or number
    "Note: only match once, don't match pattern like 3'd3+4'd1
    if right =~ '^\(`\?\w\+\|\d\+\)' . "'" . '[bhd].*;' && substitute(right,'^\(`\?\w\+\|\d\+\)'."'".'[bhd]\w*','','')==';'
        "pure number width e.g. 5'd0 -> signal_a[4:0]
        if right =~ '^\d\+' . "'" . '[bhd].*'
            let width = matchstr(right,'\d\+')   
            call add(right_width_nrs,str2nr(width)-1)
            call add(right_width_nrs,0)
        "parameter type input width e.g. WIDTH'hff -> signal_a[WIDTH-1:0]
        elseif right =~ '^`\?\w\+\' . "'" . '[bhd].*'
            let width1 = matchstr(right,'`\?\w\+').'-1'
            let width2 = '0'
            call add(right_widths,[width1,width2])
        endif

    "match {WIDTH{1'b1}}
    elseif right =~ '^{'.'\(`\?\w\+\|\d\+\)'.'{'.'\(`\?\w\+\|\d\+\)'."'".'[bhd]'.'\w*'.'}'.'}'
        "detect 1'b 1'd 1'h
        let nr = matchstr(right,'^{'.'\(`\?\w\+\|\d\+\)'.'{'.'\zs'.'\(`\?\w\+\|\d\+\)'."'".'[bhd]'.'\w*'.'\ze')
        if nr =~ '^1'."'".'[bhd]'.'[01]'
            let width1 = matchstr(right,'\(`\?\w\+\|\d\+\)').'-1'
            let width2 = '0'
            call add(right_widths,[width1,width2])
        endif


    "match signal[N], N may be `define or parameter or number
    "Note: only match once, don't match pattern like a[7]+b[17] && a[7:0]
    elseif right =~ '^\~\?\w\+\[[^:]*\];' && substitute(right,'^\~\?\w\+\[[^:]\{-}\]','','') == ';'
        let width1 = matchstr(right,'\v\[\zs.*\ze\]')   
        let width2 = ''
        "pure number width e.g. signal_a[4]
        if substitute(width1,'\d\+','','g') == ''
            call add(right_width_nrs,0)
        "parameter type input width e.g. signal_a[WIDTH]
        else
            call add(right_widths,[width1,width2])
        endif
        
    "match signal[M:N] or ~signal[M:N], M and N may be `define or parameter or number
    "Note: only match once, don't match pattern like a[7:0]+b[7:0]
    elseif right =~ '^\~\?\w\+\[.\{-}:.\{-}\];' && substitute(right,'^\~\?\w\+\[.\{-}:.\{-}\]','','') == ';' 
            let width1 = matchstr(right,'\v\[\zs.{-}\ze:.{-}\]')   
            let width2 = matchstr(right,'\v\[.{-}:\zs.{-}\ze\]')
            "pure number width e.g. signal_a[3:0]
            if substitute(width1,'\d\+','','g') == '' && substitute(width2,'\d\+','','g') == ''
                call add(right_width_nrs,str2nr(width1))
                call add(right_width_nrs,str2nr(width2))
            "parameter type input width e.g. signal_a[WIDTH-1:0]
            "calculation type e.g. signal_a[2*3-1:0] signal_b[4/2-1:0]
            else
                call add(right_widths,[width1,width2])
            endif

    "match signal0 == signa11 or signal0 != signal1
    elseif right =~ '^(\?\w\+\(\[.*\]\)\?==\w\+\(\[.*\]\)\?)\?;' || right =~ '^(\?\w\+\(\[.*\]\)\?!=\w\+\(\[.*\]\)\?)\?;' 
        call add(right_width_nrs,0)

    "match &signal0 |signal0 or ^signal0
    elseif right =~ '^[\^&|]\w\+\(\[.*\]\)\?;'
        call add(right_width_nrs,0)

    "match pure signal0 or ~signal0
    elseif right =~ '^\~\?\w\+;'
        "pure number, ignore
        if right =~ '^\~\?\d\+;'
        else
            let s0 = matchstr(right,'^\~\?\zs\w\+\ze;')
            call extend(right_signal_link,{s0 : ['max','']})  "get maximum signal
        endif

    "match sel ? signal0 : signal1
    elseif right =~ '^.*?\w\+\(\[.*\]\)\?:\w\+\(\[.*\]\)\?;'
        let s0 = matchstr(right,'^.*?\zs\w\+\ze\(\[.*\]\)\?:\w\+\(\[.*\]\)\?;')
        let width0 = matchstr(right,'^.*?\w\+\zs\(\[.*\]\)\?\ze:\w\+\(\[.*\]\)\?;')
        let s1 = matchstr(right,'^.*?\w\+\(\[.*\]\)\?:\zs\w\+\ze\(\[.*\]\)\?;')
        let width1 = matchstr(right,'^.*?\w\+\(\[.*\]\)\?:\w\+\zs\(\[.*\]\)\?\ze;')
        call extend(right_signal_link,{s0 : ['max',width0]})  "get maximum signal
        call extend(right_signal_link,{s1 : ['max',width1]})

    "match {signal0,signal1[1:0],signal2......}
    elseif right =~ '^{.*}'
        "while 1
        "    if right =~ '\w\+\[.\{-\}\]'
        "        let s0 = matchstr(right,'\w\+')
        "        let width = matchstr(right,'\[.\{-\}\]')
        "        let right = substitute(right,'\w\+\[.\{-\}\]','','')
        "    else
        "        let s0 = matchstr(right,'\w\+')
        "        let width = ''
        "        let right = substitute(right,'\w\+','','')
        "    endif

        "    if s0 == ''
        "        break
        "    else
        "        call extend(right_signal_link,{s0 : ['add',width]}) "get width addtion
        "    endif
        "endwhile
        let content = matchstr(right,'^{\zs.*\ze}')
        let signals = split(content,',')
        for signal in signals
            if substitute(signal,'\w\+\[.\{-\}\]','','') == ''
                let s0 = matchstr(signal,'\w\+')
                let width = matchstr(signal,'\[.\{-\}\]')
            elseif substitute(signal,'\w\+','','') == ''
                let s0 = matchstr(signal,'\w\+')
                let width = ''
            else
                let s0 = signal
                let width = ''
            endif
            call extend(right_signal_link,{s0 : ['add',width]}) "get width addtion
        endfor

    "match signal0 & signal1 | signal2 ^ signal3
    elseif right =~ '^\~\?\w\+\(\[.\{-\}\]\)\?\([\&\|\^]\~\?\w\+\(\[.\{-\}\]\)\?\)\+;'
        while 1
            let s0 = matchstr(right,'\w\+')
            let width = matchstr(right,'\w\+\zs[.\{-\}\]\ze')
            if s0 == ''
                break
            else
                let right = substitute(right,'\w\+\(\[.\{-\}\]\)\?','','')
                call extend(right_signal_link,{s0 : ['max',width]}) "get maximum signal
            endif
        endwhile

    "match signal0 + signal1 + signal2
    elseif right =~ '^(\?\w\+\(\[.*\]\)\?'.'+'.'\w\+\(\[.*\]\)\?'.'.*;'
        "remove ()
        let right = substitute(right,'(','','')
        let right = substitute(right,')','','')
        "find signal
        let signals = split(right,'+')
        for signal in signals
            if substitute(signal,'\w\+\[.\{-\}\]','','') == ''
                let s0 = matchstr(signal,'\w\+')
                let width = matchstr(signal,'\[.\{-\}\]')
            elseif substitute(signal,'\w\+','','') == ''
                let s0 = matchstr(signal,'\w\+')
                let width = ''
            else
                let s0 = signal
                let width = ''
            endif
            call extend(right_signal_link,{s0 : ['max+1',width]}) "get  maximum signal,width add 1
        endfor
    else
    "can't recognize right side of 'd4
    "
    "Unresolved

    endif

    "pair up width_names
    "    0     1                    5                6             7
    "   [seqs, signal_name, ......, right_width_nrs, right_widths, right_signal_link]
    let value = old_value
    let value[5] = right_width_nrs
    let value[6] = right_widths
    let value[7] = right_signal_link

    call extend(a:width_names,{a:name : value})

    return a:width_names

endfunction

"}}}2

"Universal-GetSig
"GetAllSig 获取所有信号{{{2
"--------------------------------------------------
" Function: GetAllSig
" Input:
"   lines : all lines to get IO port
"   mode : mode for signals getting
"          reg  -> mode for GetReg
"          wire -> mode for GetWire 
"           -> ......
"           
" Description:
"   +------+--------------------+
"   | type | specify type       |
"   +------+--------------------+
"   | io   | input output inout |
"   +------+--------------------+
"   | reg  | creg freg          |
"   +------+--------------------+
"   | wire | iwire awire        |
"   +------+--------------------+
"
" Output:
"   list of signal sequences
"    0     1             2      3            4         5
"   [type, specify type, width, signal_name, resolved, seq]
"---------------------------------------------------
function s:GetAllSig(lines,mode)
    let sig_names = {}

    "io{{{3
    "   list of port sequences(including comment lines)
    "    0     1         2       3       4       5            6          7
    "   [type, sequence, io_dir, width1, width2, signal_name, last_port, line ]
    let io_names = g:AutoVerilog_GetIO(a:lines,'name')
    for name in keys(io_names)
        let value = io_names[name]
        let type = value[0]
        let seq = value[1]
        if type != 'keep'
            let io_dir = value[2]
            if value[3] == 'c0' || value[4] == 'c0'
                let width = ''
            else
                let width = '['.value[3].':'.value[4].']'
            endif
            "   io always resolved
            "   list of signal sequences
            "    0     1             2      3            4         5
            "   [type, specify type, width, signal_name, resolved, seq]
            let value = ['io',io_dir,width,name,1,seq]
            call extend(sig_names,{name : value})
        endif
    endfor
    "}}}3

    "reg{{{3
    let reg_names = {}
    "   list of width_names    
    "    0     1            2      3               4            5                6             7
    "   [seqs, signal_name, lines, left_width_nrs, left_widths, right_width_nrs, right_widths, right_signal_link]
    let freg_width_names = s:GetfReg(a:lines) 
    let creg_width_names = s:GetcReg(a:lines) 
    let reg_width_names = copy(freg_width_names)
    call extend(reg_width_names,creg_width_names,"error")

    "remove reg exists in io
    if g:atv_autodef_reg_rmv_io == 1
        for name in keys(reg_width_names)
            if has_key(io_names,name)
                call remove(reg_width_names,name)
            endif
        endfor
    endif

    "record reg
    for name in keys(reg_width_names)
        if has_key(freg_width_names,name)
            let type = 'freg'
        else
            let type = 'creg'
        endif
        let value = reg_width_names[name]
        let seqs = value[0]
        let left_width_nrs = value[3]
        let left_widths = value[4]
        let right_width_nrs = value[5]
        let right_widths = value[6]
        let right_signal_link = value[7]
        let resolved = 1
        if left_widths != []
            let [width1,width2] = left_widths[0]
            if width1 != ''
                if width2 != ''
                    let width = '['.width1.':'.width2.']'
                else
                    let width = '['.width1.']'
                endif
            else
                let width == ''
            endif
        elseif left_width_nrs != []
            let width1 = max(left_width_nrs)
            let width2 = min(left_width_nrs)
            if width1 == 0 && width2 == 0
                let width = ''
            else
                let width = '['.width1.':'.width2.']'
            endif
        elseif right_widths != []
            let [width1,width2] = right_widths[0]
            if width1 != ''
                if width2 != ''
                    let width = '['.width1.':'.width2.']'
                else
                    let width = '['.width1.']'
                endif
            else
                let width = ''
            endif
        elseif right_width_nrs != []
            let width1 = max(right_width_nrs)
            let width2 = min(right_width_nrs)
            if width1 == 0 && width2 == 0
                let width = ''
            else
                let width = '['.width1.':'.width2.']'
            endif
        elseif right_signal_link != {}
            let width = ''
            let resolved = 0
        else
            let width = ''
            let resolved = 0
        endif

        "   list of signal sequences
        "    0     1             2      3            4         5
        "   [type, specify type, width, signal_name, resolved, seq]
        let value = ['reg',type,width,name,resolved,seqs[0]]
        call extend(reg_names,{name : value})
        call extend(sig_names,{name : value})
    endfor
    "Get declared register
    let [decl_reg,auto_reg] = s:GetDeclReg(a:lines)
    "}}}3

"    "print reg test {{{3
"    for name in keys(reg_names)
"        let value = reg_names[name]
"        "    0     1             2      3            4         5
"        "   [type, specify type, width, signal_name, resolved, seq]
"        let width = value[2]
"        let type = value[1]
"        let resolved = value[4]
"        echo " name==" . name . repeat(" ",32-strlen(name)).
"                    \" width==" . width . repeat(" ",16-strlen(width)).
"                    \" type==" . type . repeat(" ",8-strlen(type)).
"                    \" resolved==" . resolved . repeat(" ",8-strlen(resolved))
"    endfor
"    "}}}3

    if a:mode == 'reg'
        return reg_names
    endif

    "awire{{{3
    "   list of width_names    
    "    0     1            2      3               4            5                6             7
    "   [seqs, signal_name, lines, left_width_nrs, left_widths, right_width_nrs, right_widths, right_signal_link]
    let wire_names = {}
    let awire_width_names = s:GetaWire(a:lines) 
    "remove awire exists in io
    if g:atv_autodef_wire_rmv_io == 1
        for name in keys(awire_width_names)
            if has_key(io_names,name)
                call remove(awire_width_names,name)
            endif
        endfor
    endif
    "record awire
    for name in keys(awire_width_names)
        let type = 'awire'
        let value = awire_width_names[name]
        let seqs = value[0]
        let left_width_nrs = value[3]
        let left_widths = value[4]
        let right_width_nrs = value[5]
        let right_widths = value[6]
        let right_signal_link = value[7]
        let resolved = 1
        if left_widths != []
            let [width1,width2] = left_widths[0]
            if width1 != ''
                if width2 != ''
                    let width = '['.width1.':'.width2.']'
                else
                    let width = '['.width1.']'
                endif
            else
                let width == ''
            endif
        elseif left_width_nrs != []
            let width1 = max(left_width_nrs)
            let width2 = min(left_width_nrs)
            if width1 == 0 && width2 == 0
                let width = ''
            else
                let width = '['.width1.':'.width2.']'
            endif
        elseif right_widths != []
            let [width1,width2] = right_widths[0]
            if width1 != ''
                if width2 != ''
                    let width = '['.width1.':'.width2.']'
                else
                    let width = '['.width1.']'
                endif
            else
                let width = ''
            endif
        elseif right_width_nrs != []
            let width1 = max(right_width_nrs)
            let width2 = min(right_width_nrs)
            if width1 == 0 && width2 == 0
                let width = ''
            else
                let width = '['.width1.':'.width2.']'
            endif
        elseif right_signal_link != {}
            let width = ''
            let resolved = 0
        else
            let width = ''
            let resolved = 0
        endif

        "   list of signal sequences
        "    0     1             2      3            4         5
        "   [type, specify type, width, signal_name, resolved, seq]
        let value = ['wire',type,width,name,resolved,seqs[0]]
        call extend(wire_names,{name : value})
        call extend(sig_names,{name : value})
    endfor
    "}}}3

    "iwire{{{3
    "   list of width_names
    "    0     1            2           3             4            5
    "   [seqs, signal_name, lines,      module_names, conn_widths, resolved]
    "Get module-file-dir dictionary
    let [files,modules] = g:AutoVerilog_GetModuleFileDirDic()

    "Get iwire
    "remove io, declared register and register from them
    let iwire_width_names = s:GetiWire(a:lines,files,modules,reg_width_names,decl_reg,io_names)
    "}}}3

"    "print awire test {{{3
"    for name in keys(sig_names)
"        "    0     1             2      3            4         5
"        "   [type, specify type, width, signal_name, resolved, seq]
"        let value = sig_names[name]
"        if value[1] == 'awire'
"            let width = value[2]
"            let resolved = value[4]
"            echo " name==" . name . repeat(" ",32-strlen(name)).
"                        \" width==" . width . repeat(" ",16-strlen(width)).
"                        \" resolved==" . resolved . repeat(" ",8-strlen(resolved))
"        endif
"    endfor
"    "}}}3
  
"    "print iwire test {{{3
"    for name in keys(iwire_width_names)
"        let value = iwire_width_names[name]
"        let widths = value[4]
"        let resolved = value[5]
"        echo " name==" . name . repeat(" ",32-strlen(name)).
"                    \" width==" . widths[0] . repeat(" ",16-strlen(widths[0])).
"                    \" resolved==" . resolved . repeat(" ",8-strlen(resolved))
"    endfor
"    "}}}3

    "wire{{{3
    for name in keys(iwire_width_names)
        let iwire_value = iwire_width_names[name]
        let iwire_resolved = iwire_value[5]
        let iwire_seqs = iwire_value[0]

        "iwire and awire duplicate
        if has_key(wire_names,name)
            let awire_value = wire_names[name]
            let awire_resolved = awire_value[4] 

            if awire_value[1] != 'awire'
                echohl ErrorMsg | echo "Error signal in inst wire but not an assign wire."| echohl None
            endif

            "use awire
            if awire_resolved == 1 && iwire_resolved == 0
            "use iwire
            else
                let conn_widths = iwire_value[4]
                let stype = iwire_value[6]
                "   list of signal sequences
                "    0     1             2      3            4         5
                "   [type, specify type, width, signal_name, resolved, seq]
                let value = ['wire',stype,conn_widths[-1],name,0,iwire_seqs[0]]
                call extend(sig_names,{name : value})
                call extend(wire_names,{name : value})
            endif
        "only iwire
        else
            let conn_widths = iwire_value[4]
            let stype = iwire_value[6]
            "   list of signal sequences
            "    0     1             2      3            4         5
            "   [type, specify type, width, signal_name, resolved, seq]
            let value = ['wire',stype,conn_widths[-1],name,iwire_resolved,iwire_seqs[0]]
            call extend(sig_names,{name : value})
            call extend(wire_names,{name : value})
        endif
    endfor
    "}}}3

"    "print all signal test {{{3
"    let io_sigs = {}
"    let reg_sigs = {}
"    let wire_sigs = {}
"    for name in keys(sig_names)
"        let value = sig_names[name]
"        let sig_type = value[0]
"        if sig_type == 'io'
"            call extend(io_sigs,{name : value})
"        endif
"        if sig_type == 'reg'
"            call extend(reg_sigs,{name : value})
"        endif
"        if sig_type == 'wire'
"            call extend(wire_sigs,{name : value})
"        endif
"    endfor
"
"    for name in keys(io_sigs)
"        let value = io_sigs[name]
"        let sig_type = value[0]
"        let type = value[1]
"        let width = value[2]
"        let resolved = value[4]
"        echo "type==". sig_type . repeat(" ", 8-strlen(sig_type)) . 
"                    \" name==" . name . repeat(" ",32-strlen(name)).
"                    \" dtype==" . type . repeat(" ",8-strlen(type)).
"                    \" width==" . width . repeat(" ",16-strlen(width)).
"    endfor
"
"    for name in keys(reg_sigs)
"        let value = reg_sigs[name]
"        let sig_type = value[0]
"        let type = value[1]
"        let width = value[2]
"        let resolved = value[4]
"        echo "type==". sig_type . repeat(" ", 8-strlen(sig_type)) . 
"                    \" name==" . name . repeat(" ",32-strlen(name)).
"                    \" dtype==" . type . repeat(" ",8-strlen(type)).
"                    \" width==" . width . repeat(" ",16-strlen(width)).
"                    \" resolved==" . resolved . repeat(" ",8-strlen(resolved))
"    endfor
"
"    for name in keys(wire_sigs)
"        let value = wire_sigs[name]
"        let sig_type = value[0]
"        let type = value[1]
"        let width = value[2]
"        let resolved = value[4]
"        echo "type==". sig_type . repeat(" ", 8-strlen(sig_type)) . 
"                    \" name==" . name . repeat(" ",32-strlen(name)).
"                    \" dtype==" . type . repeat(" ",8-strlen(type)).
"                    \" width==" . width . repeat(" ",16-strlen(width)).
"                    \" resolved==" . resolved . repeat(" ",8-strlen(resolved))
"    endfor
"    "}}}3
    
    if a:mode == 'wire'
        return wire_names
    endif

    return [sig_names,io_names,reg_width_names,awire_width_names,iwire_width_names]

endfunction
"}}}2

"}}}1

"Progressbar in the statusline 进度条显示{{{1
"Author      : politza@fh-trier.de
"Last change : 2007-09-01
"Version     : 1.0
let s:progressbar = {}
let s:cpo=&cpo
set cpo-=C
"Function: NewSimpleProgressBar {{{2
"Create a new progressbar 
"Args: title   : string
"      max_value : int
"      winnr   : int ( optional , default=current_win )
"Returns: new progressbar , if vim version supports it
"         {}              , if not
func! NewSimpleProgressBar(title, max_value, ...)
  if !has("statusline")
    return {}
  endif
  "Optional arg : winnr 
  let winnr = a:0 ? a:1 : winnr()
  let b = copy(s:progressbar)
  let b.title = a:title
  let b.max_value = a:max_value
  let b.cur_value = 0
  let b.winnr = winnr
  let b.items = { 'title' : { 'color' : 'Statusline' }, 'bar' : { 'fillchar' : ' ', 'color' : 'Statusline' , 'fillcolor' : 'DiffDelete' , 'bg' : 'Statusline' } , 'counter' : { 'color' : 'Statusline' } }
  let b.stl_save = getwinvar(winnr,"&statusline")
  let b.lst_save = &laststatus"
  return b
endfun
"}}}2
"Function: progressbar.setStyle {{{2
"Alter colors and the fillchar
"Args: item    : string ( title,bar or counter )
"      style   : hash , e.g. { 'color' : 'Comment' }
"
"valid style values :
"title   => color      : Highlight group
"counter => color      : Highlight group
"bar     => color      : Highlight group for the empty part of the bar,
"                        since it is empty only the bgcolor will be used.
"bar     => fillcolor  : Highlight group for the filled part of the bar.
"bar     => fillchar   : Char to use for the progressing bar, default is <space>.
func! s:progressbar.setStyle( item, style)
  if a:item !~? '^\(title\|bar\|counter\)$'
    throw "progressbar.setStyle : Unknown item -> ".a:item."!"
  elseif type(a:style) != type({})
    throw "progressbar.setStyle : arg#2 must be a hash !"
  endif
  for k in keys(a:style)
    let self.items[a:item][k] = a:style[k]
  endfor
endfun
"}}}2
"Function: progressbar.paint() {{{2
"(Re)paint the statusbar in the coressponding window.
"Note: Will automatically be called after a valid increment.
func! s:progressbar.paint()
  let max_len = winwidth(self.winnr)-1
  let t_len = strlen(self.title)+1+1
  let c_len  = 2*strlen(self.max_value)+1+1+1
  let pb_len = max_len - t_len - c_len - 2
  let cur_pb_len = (pb_len*self.cur_value)/self.max_value

  let t_color = self.items.title.color
  let b_fcolor = self.items.bar.fillcolor
  let b_color = self.items.bar.color
  let c_color = self.items.counter.color
  let fc= strpart(self.items.bar.fillchar." ",0,1)

  let stl =  "%#".t_color."#%-( ".self.title." %)".
            \"%#".b_color."#|".
            \"%#".b_fcolor."#%-(".repeat(fc,cur_pb_len)."%)".
            \"%#".b_color."#".repeat(" ",pb_len-cur_pb_len)."|".
            \"%=%#".c_color."#%( ".repeat(" ",(strlen(self.max_value) - strlen(self.cur_value))).self.cur_value."/".self.max_value."  %)"
  set laststatus=2
  call setwinvar(self.winnr,"&stl",stl)
  redraw
endfun
"}}}2
"Function: progressbar.restore() {{{2
"Restore the statusline to its former value
"Note: Always put this in a finally block,
"      that way the statusline will always
"      be restored.
func! s:progressbar.restore()
  call setwinvar(self.winnr,"&stl",self.stl_save)
  let &laststatus=self.lst_save
  redraw
endfun
"}}}2
"Function: progressbar.incr() {{{2
"Increment the statusbar.
"checks if newvalue > 0 && newvalue < max_value
"and repaints.
"Args: incr    : int ( positive or negative , default = +1 )
func! s:progressbar.incr( ... )
  let i = a:0 ? a:1 : 1
  let i+=self.cur_value
  let i = i < 0 ? 0 : i > self.max_value ?  self.max_value : i
  let self.cur_value = i
  call self.paint()
  return self.cur_value
endfun
"}}}2
let &cpo=s:cpo
unlet s:cpo
"}}}1


endif
"-----------------------------------------------------------------------------
" Vim Plugin for Verilog Code Automactic Generation 
" Author:         HonkW
" Website:        https://honk.wang
" Last Modified:  2023/08/03 18:12
" File:           autoinst.vim
" Note:           AutoInst function partly from zhangguo's vimscript
"------------------------------------------------------------------------------

"Sanity checks 启动判断{{{1
if !exists("g:loaded_automatic_verilog_autoinst")
let g:loaded_automatic_verilog_autoinst = 1
"}}}1

"Defaults 默认配置{{{1

" Verilog Type 定义Verilog变量类型{{{2

"Port 端口类型
let s:autoinst_VlogTypePort =                  '\<input\>\|'
let s:autoinst_VlogTypePort = s:autoinst_VlogTypePort . '\<output\>\|'
let s:autoinst_VlogTypePort = s:autoinst_VlogTypePort . '\<inout\>'

"Data 数据类型
let s:autoinst_VlogTypeData =                  '\<wire\>\|'
let s:autoinst_VlogTypeData = s:autoinst_VlogTypeData . '\<reg\>\|'
let s:autoinst_VlogTypeData = s:autoinst_VlogTypeData . '\<parameter\>\|'
let s:autoinst_VlogTypeData = s:autoinst_VlogTypeData . '\<localparam\>\|'
let s:autoinst_VlogTypeData = s:autoinst_VlogTypeData . '\<defparam\>\|'
let s:autoinst_VlogTypeData = s:autoinst_VlogTypeData . '\<genvar\>\|'
let s:autoinst_VlogTypeData = s:autoinst_VlogTypeData . '\<integer\>'

"Calculation 计算类型
let s:autoinst_VlogTypeCalc =                  '\<assign\>\|'
let s:autoinst_VlogTypeCalc = s:autoinst_VlogTypeCalc . '\<always\>'

"Structure 结构类型
let s:autoinst_VlogTypeStru =                  '\<module\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<endmodule\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<function\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<endfunction\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<task\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<endtask\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<generate\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<endgenerate\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<begin\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<end\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<case\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<casex\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<casez\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<endcase\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<default\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<for\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<if\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<define\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<ifdef\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<ifndef\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<elsif\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<else\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<endif\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<celldefine\>\|'
let s:autoinst_VlogTypeStru = s:autoinst_VlogTypeStru . '\<endcelldefine\>'

"Others 其他类型
let s:autoinst_VlogTypeOthe =                  '\<posedge\>\|'
let s:autoinst_VlogTypeOthe = s:autoinst_VlogTypeOthe . '\<negedge\>\|'
let s:autoinst_VlogTypeOthe = s:autoinst_VlogTypeOthe . '\<timescale\>\|'
let s:autoinst_VlogTypeOthe = s:autoinst_VlogTypeOthe . '\<initial\>\|'
let s:autoinst_VlogTypeOthe = s:autoinst_VlogTypeOthe . '\<forever\>\|'
let s:autoinst_VlogTypeOthe = s:autoinst_VlogTypeOthe . '\<specify\>\|'
let s:autoinst_VlogTypeOthe = s:autoinst_VlogTypeOthe . '\<endspecify\>\|'
let s:autoinst_VlogTypeOthe = s:autoinst_VlogTypeOthe . '\<include\>\|'
let s:autoinst_VlogTypeOthe = s:autoinst_VlogTypeOthe . '\<or\>'

"() 括号包含
let s:autoinst_VlogTypePre  = '\('
let s:autoinst_VlogTypePost = '\)'
let s:autoinst_VlogTypeConn = '\|'

let s:autoinst_VlogTypePorts = s:autoinst_VlogTypePre . s:autoinst_VlogTypePort . s:autoinst_VlogTypePost
let s:autoinst_VlogTypeDatas = s:autoinst_VlogTypePre . s:autoinst_VlogTypeData . s:autoinst_VlogTypePost
let s:autoinst_VlogTypeCalcs = s:autoinst_VlogTypePre . s:autoinst_VlogTypeCalc . s:autoinst_VlogTypePost
let s:autoinst_VlogTypeStrus = s:autoinst_VlogTypePre . s:autoinst_VlogTypeStru . s:autoinst_VlogTypePost
let s:autoinst_VlogTypeOthes = s:autoinst_VlogTypePre . s:autoinst_VlogTypeOthe . s:autoinst_VlogTypePost

"Keywords 关键词类型
let s:autoinst_VlogKeyWords  = s:autoinst_VlogTypePre . s:autoinst_VlogTypePort . s:autoinst_VlogTypeConn .  s:autoinst_VlogTypeData . s:autoinst_VlogTypeConn. s:autoinst_VlogTypeCalc . s:autoinst_VlogTypeConn. s:autoinst_VlogTypeStru . s:autoinst_VlogTypeConn. s:autoinst_VlogTypeOthe . s:autoinst_VlogTypePost

"Not Keywords 非关键词类型
let s:autoinst_not_keywords_pattern = s:autoinst_VlogKeyWords . '\@!\(\<\w\+\>\)'

"}}}2

"AutoInst Config 自动例化配置
"+--------------+---------------------------------------------------------------------------------------+
"|    st_pos    |                                    start position                                     |
"+--------------+---------------------------------------------------------------------------------------+
"|   name_pos   |                                 signal name position                                  |
"+--------------+---------------------------------------------------------------------------------------+
"|   sym_pos    |                                 symbol name position                                  |
"+--------------+---------------------------------------------------------------------------------------+
"|    io_dir    |                    add //input or //output in the end of instance                     |
"+--------------+---------------------------------------------------------------------------------------+
"| io_dir_name  |                    default io_dir name, can be changed to 'I O IO'                    |
"+--------------+---------------------------------------------------------------------------------------+
"|   inst_new   |               add //INST_NEW if port has been newly added to the module               |
"+--------------+---------------------------------------------------------------------------------------+
"|   inst_del   |                add //INST_DEL if port has been deleted from the module                |
"+--------------+---------------------------------------------------------------------------------------+
"|   keep_chg   |                            keep changed inst io by changes                            |
"+--------------+---------------------------------------------------------------------------------------+
"|  keep_name   |                             keep changed inst io by name                              |
"+--------------+---------------------------------------------------------------------------------------+
"|    ls_cnt    |                                add left space after (                                 |
"+--------------+---------------------------------------------------------------------------------------+
"|    rs_cnt    |                               add right space before )                                |
"+--------------+---------------------------------------------------------------------------------------+
"| tail_nalign  |                       don't do alignment in tail when autoinst                        |
"+--------------+---------------------------------------------------------------------------------------+
"|  incl_cmnt   |              include comment line of // (/*...*/ will always be ignored)              |
"+--------------+---------------------------------------------------------------------------------------+
"|  incl_ifdef  |                           include ifdef like `ifdef `endif                            |
"+--------------+---------------------------------------------------------------------------------------+
"|  95_support  |                                 Support Verilog-1995                                  |
"+--------------+---------------------------------------------------------------------------------------+
"|   add_dir    |                            add //Instance ...directory...                             |
"+--------------+---------------------------------------------------------------------------------------+
"| add_dir_keep | add //Instance ...directory... but directory keep original format(ENV VAR like $HOME) |
"+--------------+---------------------------------------------------------------------------------------+
"| itf_support  |                                   iterface support                                    |
"+--------------+---------------------------------------------------------------------------------------+
"|  incl_width  |                             instance signal include width                             |
"+--------------+---------------------------------------------------------------------------------------+
let g:_ATV_AUTOINST_DEFAULTS = {
            \'st_pos':      4,
            \'name_pos':    32,
            \'sym_pos':     64,
            \'style':     0,
            \'ls_cnt':      0,
            \'rs_cnt':      0,
            \'tail_nalign': 0,    
            \'add_dir':     0,    
            \'add_dir_keep':0,
            \'tcmt_delim':  ' //',
            \'io_dir':      1,
            \'io_dir_name': 'input output inout interface',
            \'inst_new':    1,
            \'inst_tstp':   0,
            \'inst_tstp_fmt':"%Y.%m.%d %H:%M",
            \'inst_del':    1,
            \'usr_cmnt':    0,
            \'keep_chg':    1,        
            \'keep_name':   1,        
            \'incl_cmnt':   1,
            \'incl_ifdef':  1,    
            \'95_support':  0,    
            \'itf_support': 0,    
            \'incl_width':  1
            \}
for s:autoinst_key in keys(g:_ATV_AUTOINST_DEFAULTS)
    if !exists('g:atv_autoinst_' . s:autoinst_key)
        let g:atv_autoinst_{s:autoinst_key} = copy(g:_ATV_AUTOINST_DEFAULTS[s:autoinst_key])
    endif
endfor
"cfg pre process
let s:autoinst_st_prefix = repeat(' ',g:atv_autoinst_st_pos)
let s:lspace = repeat(' ',g:atv_autoinst_ls_cnt)
let s:rspace = repeat(' ',g:atv_autoinst_rs_cnt)

if g:atv_autoinst_keep_chg == 0
    let g:atv_autoinst_keep_name = 0
endif

if g:atv_autoinst_tail_nalign == 0 
    let g:atv_autoinst_rs_cnt = 0
endif

"}}}1

"Keys 快捷键{{{1
amenu 9998.2.1 &Verilog.AutoInst.AutoInst(0)<TAB>One                             :call g:AutoInst(0)<CR>
amenu 9998.2.2 &Verilog.AutoInst.AutoInst(1)<TAB>All                             :call g:AutoInst(1)<CR>
amenu 9998.2.3 &Verilog.AutoInst.KillAutoInst(0)<TAB>One                         :call g:KillAutoInst(0)<CR>
amenu 9998.2.4 &Verilog.AutoInst.KillAutoInst(1)<TAB>All                         :call g:KillAutoInst(1)<CR>

if !hasmapto(':call g:AutoInst(0)<ESC>')
    map <S-F3>      :call g:AutoInst(0)<ESC>
endif
"}}}1

"AutoInst 自动例化{{{1
"--------------------------------------------------
" Function: AutoInst
" Input: 
"   mode : mode for autoinst
" Description:
"   autoinst for inst module
"   mode = 1, autoinst all instance
"   mode = 0, autoinst only one instance
" Output:
"   Formatted autoinst code
" Note:
"   list of port sequences
"            0     1         2       3       4       5            6          7     8      9
"   value = [type, sequence, io_dir, width1, width2, signal_name, last_port, line, width, first_port ]
"
"   io_seqs = {seq : value }
"   io_names = {signal_name : value }
"---------------------------------------------------
function! g:AutoInst(mode)
    "Get module-file-dir dictionary
    let [files,modules] = g:AutoVerilog_GetModuleFileDirDic()

    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')

    "AutoInst all start from top line, AutoInst once start from first /*autoinst*/ line
    if a:mode == 1
        call cursor(1,1)
    elseif a:mode == 0
        call cursor(line('.'),1)
    else
        echohl ErrorMsg | echo "Error input for AutoInst(),input mode = ".a:mode| echohl None
        return
    endif

    while 1
        "Put cursor to /*autoinst*/ line
        if search('\/\*autoinst\*\/','W') == 0
            break
        endif

        "Skip comment line //
        if getline('.') =~ '^\s*\/\/'
            continue
        endif

        "Get module_name & inst_name
        let [module_name,inst_name,idx1,idx2,idx3] = g:AutoVerilog_GetInstModuleName()

        "Get keep inst io & update inst io list 
        let keep_io_list = s:GetInstIO(getline(idx1,line('.')))
        let upd_io_list = s:GetInstIO(getline(line('.'),idx2))
        let chg_lines = getline(line('.'),idx2)

        "Get io sequences {sequence : value}
        if has_key(modules,module_name)
            let file = modules[module_name]
            let dir = files[file]
            "read file
            let lines = readfile(dir.'/'.file)
            "reserve only module lines, in case of multiple module in same file
            let lines = g:AutoVerilog_RsvModuleLine(lines,module_name)

            "get add_dir by g:atv_crossdir_dirs e.g. F:/vim/test.v ->$VIM/test.v
            if g:atv_autoinst_add_dir_keep == 1
                for exp_dir in keys(g:atv_crossdir_dirs)
                    if dir =~ escape(exp_dir,'\/')
                        let dir = substitute(dir,escape(exp_dir,'\/'),g:atv_crossdir_dirs[exp_dir],'')
                        break
                    endif
                endfor
            endif
            let add_dir = dir.'/'.file

            "io sequences
            let io_seqs = g:AutoVerilog_GetIO(lines,'seq')
            let io_names = g:AutoVerilog_GetIO(lines,'name')
        else
            echohl ErrorMsg | echo "No file with module name ".module_name." exist in cur dir ".getcwd() | echohl None
            if a:mode == 1
                continue
            elseif a:mode == 0
                return
            else
                echohl ErrorMsg | echo "Error input for AutoInst(),input mode = ".a:mode| echohl None
                return
            endif
        endif

        "Get changed inst io names && comment names
        let [chg_io_names,tcmt_names] = s:GetChangedInstIO(chg_lines,io_names)

        "Remove io from io_seqs that want to be keep when autoinst
        "   value = [type, sequence, io_dir, width1, width2, signal_name, last_port, line, width, first_port ]
        "   io_seqs = {sequence : value }
        "   io_names = {signal_name : value }
        for name in keep_io_list
            if has_key(io_names,name)
                let value = io_names[name]
                let seq = value[1]
                call remove(io_seqs,seq)
            endif
        endfor

        "Kill all contents under /*autoinst*/
        "Current position must be at /*autoinst*/ line
        call s:KillAutoInst()

        "Draw io port, use io_seqs to cover update io list
        "if io_seqs has new signal_name that's never in upd_io_list, add //INST_NEW
        "if io_seqs has same signal_name that's in upd_io_list, cover
        "if io_seqs doesn't have signal_name that's in upd_io_list, add //INST_DEL
        "if io_seqs connection has been changed, keep it
        "if io_seqs connection has comments, keep it
        let lines = s:DrawIO(io_seqs,upd_io_list,chg_io_names,tcmt_names)

        "Delete current line );
        let line = substitute(getline(line('.')),')\s*;','','')
        call setline(line('.'),line)
        "Append io port and );
        call add(lines,s:autoinst_st_prefix.');')
        call append(line('.'),lines)

        "Add instance directory before autoinst
        if g:atv_autoinst_add_dir == 1
            let idx = idx3-1
            if getline(idx) =~ '^\s*/\/\Instance'
                if getline(idx) =~ '//Instance: '.add_dir
                else
                    call append(idx-1,s:autoinst_st_prefix.'//Instance: '.add_dir)
                    let orig_dir_idx = line('.')
                    let orig_dir_col = col('.')
                    execute ':'.idx3.'d'
                    call cursor(orig_dir_idx,orig_dir_col)
                endif
            else
                call append(idx,s:autoinst_st_prefix.'//Instance: '.add_dir)
            endif
        endif

        "mode = 0, only autoinst once
        if a:mode == 0
            break
        "mode = 1, autoinst all
        endif

    endwhile

    "Put cursor back to original position
    call cursor(orig_idx,orig_col)

endfunction
"}}}1

"KillAutoInst Kill自动例化{{{1
"--------------------------------------------------
" Function: KillAutoInst
" Input: 
"   mode : mode for kill autoinst
" Description:
"   autoinst for inst module
"   mode = 1, kill all autoinst instance
"   mode = 0, kill only one autoinst instance
" Output:
"   Killed autoinst code
"---------------------------------------------------
function! g:KillAutoInst(mode) abort

    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')

    "AutoInst all start from top line, AutoInst once start from first /*autoinst*/ line
    if a:mode == 1
        call cursor(1,1)
    elseif a:mode == 0
        call cursor(line('.'),1)
    else
        echohl ErrorMsg | echo "Error input for KillAutoInst(),input mode = ".a:mode| echohl None
        return
    endif

    while 1
        "Put cursor to /*autoinst*/ line
        if search('\/\*autoinst\*\/','W') == 0
            break
        endif

        "Skip comment line //
        if getline('.') =~ '^\s*\/\/'
            continue
        endif

        "Kill all contents under /*autoinst*/
        "Current position must be at /*autoinst*/ line
        call s:KillAutoInst()

        "mode = 0, only kill autoinst once
        if a:mode == 0
            break
        "mode = 1, kill autoinst all
        endif
    endwhile

    "cursor back
    call cursor(orig_idx,orig_col)

endfunction
"}}}1

"Sub Function 辅助函数{{{1

"AutoInst-Get
"AutoVerilog_GetIO 获取输入输出端口{{{2
"--------------------------------------------------
" Function: AutoVerilog_GetIO
" Input: 
"   lines : all lines to get IO port
"   mode : different use of keys
"          seq -> use seq as key
"          name -> use signal_name as key
" Description:
"   Get io port info from declaration
"   e.g
"   module_name #(
"       parameter A = 16 
"       parameter B = 4'd11
"       parameter C = 16'h55
"   )
"   (
"       input       clk,
"       input       rst,
"       input       port_a,
"       output reg  port_b_valid,
"       output reg [31:0] port_b
"   );
"   e.g io port sequences
"   [type, sequence, io_dir, width1, width2, signal_name, last_port, line, width, first_port ]
"   [wire,1,input,'c0','c0',clk,0,'       input       clk,','']
"   [reg,5,output,31,0,port_b,0,'    output reg [31:0] port_b','[31:0]']
" Output:
"   list of port sequences(including comment lines)
"    0     1         2       3       4       5            6          7     8      9
"   [type, sequence, io_dir, width1, width2, signal_name, last_port, line, width, first_port ]
"---------------------------------------------------
function g:AutoVerilog_GetIO(lines,mode)
    let idx = 0
    let seq = 0
    let wait_module = 1
    let wait_port = 1
    let func_flag = 0
    let interface_flag = 1
    let io_seqs = {}

    "get io seqs from line {{{3
    while idx < len(a:lines)
        let idx = idx + 1
        let idx = g:AutoVerilog_SkipCommentLine(2,idx,a:lines)  "skip pair comment line
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        let line = a:lines[idx-1]

        "find module first
        if line =~ '^\s*module'
            let wait_module = 0
        endif

        "until module,skip
        if wait_module == 1
            continue
        endif

        "skip function & endfunction
        if line =~ '^\s*function'
            let func_flag = 1
        endif
        if func_flag == 1
            if line =~ 'endfunction\s*$'
                let func_flag = 0
            else
                continue
            endif
        endif

        "no port definition, never record io_seqs
        if wait_port == 1 && line =~ ')\s*;' && len(io_seqs) > 0
            let seq = 0
            let io_seqs = {}
        endif

        if wait_module == 0
            "null line{{{4
            if line =~ '^\s*$'
                "if two adjacent lines are both null lines, delete last line
                if has_key(io_seqs,seq)
                    let value = io_seqs[seq]
                    if value[0] == 'keep' && value[7] =~ '^\s*$' && line =~ '^\s*$'
                        let idx = idx + 1
                        continue
                    endif
                endif
                "record first null line
                "           [type,  sequence, io_dir, width1, width2, signal_name, last_port, line, width, first_port ]
                let value = ['keep',seq,     '',     'c0',   'c0',   'NULL',       0,         '',   '',    '']
                call extend(io_seqs, {seq : value})
                let seq = seq + 1
            "}}}4

            " `ifdef `ifndef & single comment line {{{5
            elseif line =~ '^\s*\`\(if\|elsif\|else\|endif\)' || (line =~ '^\s*\/\/' && line !~ '^\s*\/\/\s*{{{')
                "           [type,  sequence, io_dir, width1, width2, signal_name, last_port, line, width, first_port ]
                let value = ['keep',seq,     '',     'c0',   'c0',    line,        0,         line, '',    '']
                call extend(io_seqs, {seq : value})
                let seq = seq + 1
            "}}}5
            "}}}4
            
            "input/output/inout ports{{{4
            elseif line =~ '^\s*'. s:autoinst_VlogTypePorts || line =~ '^\s*(\s*'.s:autoinst_VlogTypePorts || line =~ '^\s*,\s*'.s:autoinst_VlogTypePorts
                let wait_port = 0
                "delete abnormal
                if line =~ '\<signed\>\|\<unsigned\>'
                    let line = substitute(line,'\<signed\>\|\<unsigned\>','','')
                elseif line =~ '\/\/.*$'
                    let line = substitute(line,'\/\/.*$','','')
                endif

                "type reg/wire
                let type = 'none'
                if line =~ '\<reg\>'
                    let type = 'reg'
                elseif line =~ '\<wire\>'
                    let type = 'wire'
                elseif line =~ '\<real\>'
                    let type = 'real'
                elseif line =~ '\<logic\>'
                    let type = 'logic'
                endif

                "io direction input/output/inout
                let io_dir = matchstr(line,s:autoinst_VlogTypePorts)

                "width
                let width = matchstr(line,'\[.\{-\}\]')                 
                let width = substitute(width,'\s*','','g')          "delete redundant space
                let width1 = matchstr(width,'\v\[\zs\S+\ze:.*\]')   
                let width2 = matchstr(width,'\v\[.*:\zs\S+\ze\]')   

                if width == ''
                    let width1 = 'c0'
                    let width2 = 'c0'
                else
                    "[`DEFINT_PARA]
                    if width1 == '' && width2 == ''
                        let width1 = matchstr(width,'\[\zs.*\ze\]')
                        let width2 = 'c0'
                    "[5]
                    elseif width1 == ''
                        let width1 = 'c0'
                    elseif width2 == ''
                        let width2 = 'c0'
                    endif
                endif

                "name
                let line = substitute(line,io_dir,'','')
                let line = substitute(line,'\<reg\>\|\<wire\>\|\<real\>\|\<logic\>','','')
                let line = substitute(line,'\[.\{-\}\]','','')

                "ignore list like input [7:0] a[7:0];
                if line =~ '\[.*\]'
                    let width1 = 'c0'
                    let width2 = 'c0'
                    let line = substitute(line,'\[.*\]','','')
                endif

                "get width string
                if g:atv_autoinst_incl_width == 0       "if config,never output width
                    let width = ''
                elseif width2 == 'c0'
                    if width1 == 'c0' 
                        let width = ''
                    else
                        let width = '['.width1.']'
                    endif
                elseif width1 != 'c0'
                    let width = '['.width1.':'.width2.']'
                else
                    let width = ''
                endif

                "for types like input aa,bb,cc;
                let names = split(line,',')
                for name in names
                    let name = substitute(name,'\s*','','g')          "delete redundant space
                    let name = matchstr(name,'\w\+')
                    if name != ''
                        "dict       [type,sequence,io_dir, width1, width2, signal_name, last_port, line, width, first_port ]
                        let value = [type,seq,     io_dir, width1, width2, name,        0,         '',   width, '']
                        call extend(io_seqs, {seq : value})
                        let seq = seq + 1
                    endif
                endfor
            "}}}4

            "sv interface {{{4
            elseif (line =~ '^\s*'    . s:autoinst_not_keywords_pattern.'\.\='.'\w*'.'\s\+'.'\w\+' 
              \ || line =~ '^\s*(\s*'. s:autoinst_not_keywords_pattern.'\.\='.'\w*'.'\s\+'.'\w\+' 
              \ || line =~ '^\s*,\s*'. s:autoinst_not_keywords_pattern.'\.\='.'\w*'.'\s\+'.'\w\+')
              \ && g:atv_autoinst_itf_support == 1

                let wait_port = 0

                "skip matcth outside module(); no interface
                if interface_flag == 0
                    continue
                endif

                "delete abnormal
                if line =~ '\/\/.*$'
                    let line = substitute(line,'\/\/.*$','','')
                endif

                "type interface,use line&signal_name as ifname&name
                let type = 'interface'
                let io_dir = 'interface'
                let ifname = matchstr(line,'\zs\w\+\.\=\w*\ze'.'\s\+'.'\w\+')
                let name = matchstr(line,'\w\+\.\=\w*'.'\s\+'.'\zs\w\+\ze')

                "           [type,  sequence, io_dir, width1, width2, signal_name, last_port, line,     width, first_port ]
                let value = [type,  seq,      io_dir, 'c0',   'c0',   name,        0,         ifname,   '',    '']
                call extend(io_seqs, {seq : value})
                let seq = seq + 1

                "for types like chip_bus a_bus,b_bus,c_bus; problem might exists
            endif
            "}}}4

            "break{{{4
            "abnormal break
            if line =~ '^\s*\<always\>' || line =~ '^\s*\<assign\>' || line =~ '^\s*\<endmodule\>'
                if wait_port == 1
                    echohl ErrorMsg | echo "Error when GetIO! No io port but always/assign/endmodule show up!"| echohl None
                endif
                break
            endif
            
            if line =~ ')\s*;\s*$' "find end of port declaration
                let interface_flag = 0     "break all interface
                "verilog-1995,input/output/inout may appear outside bracket
                "verilog-2001 or above, break here
                if g:atv_autoinst_95_support == 0
                    break
                endif
            endif
            "}}}4

        endif
    endwhile
    "}}}3

    "find last_port&first_port{{{3
    let seq = len(io_seqs)
    while seq >= 0
        let seq = seq - 1
        if has_key(io_seqs,seq)
            let value = io_seqs[seq]
            let type = value[0]
            if type !~ 'keep'
                let value[6] = 1
                call extend(io_seqs,{seq : value})
                break
            end
        endif
    endwhile
    let seq = -1
    while seq <= len(io_seqs)
        let seq = seq + 1
        if has_key(io_seqs,seq)
            let value = io_seqs[seq]
            let type = value[0]
            if type !~ 'keep'
                let value[9] = 1
                call extend(io_seqs,{seq : value})
                break
            end
        endif
    endwhile
    "}}}3

    "remove useless line{{{3
    let seq = len(io_seqs)
    while seq >= 0
        let seq = seq - 1
        if has_key(io_seqs,seq)
            let value = io_seqs[seq]
            let type = value[0]
            let line = value[7]
            if type =~ 'keep' && line =~ '^\s*$'
                call remove(io_seqs,seq)
            else
                break
            end
        endif
    endwhile
    let seq = 0
    while seq <= len(io_seqs)
        let seq = seq + 1
        if has_key(io_seqs,seq)
            let value = io_seqs[seq]
            let type = value[0]
            let line = value[7]
            if type =~ 'keep' && line =~ '^\s*$'
                call remove(io_seqs,seq)
            else
                break
            end
        endif
    endwhile
    "}}}3

    "output by mode{{{3
    if a:mode == 'seq'
        return io_seqs
    elseif a:mode == 'name'
        let io_names = {}
        for seq in keys(io_seqs)
            let value = io_seqs[seq]
            let name = value[5]
            call extend(io_names,{name : value})
        endfor
        return io_names
    else
        echohl ErrorMsg | echo "Error mode input for function GetIO! mode = ".a:mode| echohl None
    endif
    "}}}3

endfunction
"}}}2

"GetInstIO 获取例化端口{{{2
"--------------------------------------------------
" Function: GetInstIO
" Input: 
"   lines : lines to get inst IO port
" Description:
"   Get inst io port info from lines
"   e.g_1
"   module_name #(
"       .A_PARAMETER (A_PARAMETER)
"       .B_PARAMETER (B_PARAMETER)
"   )
"   inst_name
"   (
"       .clk(clk),
"       .rst(rst),
"       /*autoinst*/
"       .port_a(port_a),
"       .port_b_valid(port_b_valid),
"       .port_b(port_b)
"   );
"
"   e.g_2
"   (.clk(clk),
"    .rst(rst),
"    /*autoinst*/
"    .port_a(port_a),
"    .port_b_valid(port_b_valid),
"    .port_b(port_b)
"   );
"
" Output:
"   list of port sequences(according to input lines)
"   e.g_1
"   inst_io_list = ['clk','rst']
"   e.g_2
"   inst_io_list = ['port_a','port_b_valid','port_b']
"---------------------------------------------------
function s:GetInstIO(lines)
    let idx = 0
    let inst_io_list = []
    while idx < len(a:lines)
        let idx = idx + 1
        let idx = g:AutoVerilog_SkipCommentLine(2,idx,a:lines)  "skip pair comment line
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif

        let line = a:lines[idx-1]
        "delete // comment
        let line = substitute(line,'\/\/.*$','','')
        while line =~ '\.\s*\w\+\s*(.\{-\})'
            let port = matchstr(line,'\.\s*\zs\w\+\ze\s*(.\{-\})')
            call add(inst_io_list,port)
            let line = substitute(line,'\.\s*\w\+\s*(.\{-\})','','')
        endwhile
    endwhile
    return inst_io_list
endfunction
"}}}2

"GetChangedInstIO 获取修改过的例化端口{{{2
"--------------------------------------------------
" Function: GetChangedInstIO
" Input: 
"   lines : lines to get inst IO port
"   io_names = {signal_name : value }
" Description:
"   Get changed inst io port info from lines
"   Get user tail comment frome lines
"   e.g
"   module_name #(
"       .A_PARAMETER (A_PARAMETER)
"       .B_PARAMETER (B_PARAMETER)
"   )
"   inst_name
"   (
"       .clk(s_clk),
"       .rst(s_rst),
"       .in_test(10'd0),
"       /*autoinst*/
"       .port_a(port_a_o[4:0]),
"       .port_b_valid(port_b_valid),
"       .port_b(port_b)
"   );
"
" Output:
"   dict of changed port (according to input lines)
"   e.g_1
"   cinst_names = {
"                   'clk':'s_clk'
"                   'rst':'s_rst'
"                   'in_test':'10'd0'
"                   'port_a':'port_a_o[4:0]'
"                 }
"---------------------------------------------------
function s:GetChangedInstIO(lines,io_names)
    let idx = 0
    let cinst_names = {}
    let tcmt_names = {}
    let io_names = copy(a:io_names)
    while idx < len(a:lines)
        let idx = idx + 1
        let idx = g:AutoVerilog_SkipCommentLine(2,idx,a:lines)  "skip pair comment line
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        let line = a:lines[idx-1]
        if line =~ '\.\s*\w\+\s*(.*)'
            let inst_name = matchstr(line,'\.\s*\zs\w\+\ze\s*(.*)')
            "record user tail comment
            let tcmt = matchstr(line,'\/\/\zs[^/]*\ze$')                            "skip //...//...
            call extend(tcmt_names,{inst_name : tcmt})
            "record connection
            let conn = matchstr(line,'\.\s*\w\+\s*(\zs.*\ze\(\/\/.*\)\@<!)')        "connection,skip comment
            let conn = substitute(conn,'^\s*','','')                                "delete space from the start for alignment
            let conn = substitute(conn,'\s*$','','')                                "delete space in the end for alignment
            let conn_name = matchstr(conn,'\w\+')                                   "connection name
            if inst_name != conn_name
                call extend(cinst_names,{inst_name : conn})
            elseif has_key(io_names,inst_name)
                let value = io_names[inst_name]
                let type = value[0]
                if type != 'keep' 
                    let name = value[5]
                    let width = value[8]
                    let conn_inst = name.width
                endif
                "keep inst by signal name or by signal change
                if g:atv_autoinst_keep_name == 0
                    if conn_inst != conn
                        call extend(cinst_names,{inst_name : conn})
                    endif
                endif
            endif
        endif
    endwhile
    return [cinst_names,tcmt_names]
endfunction
"}}}2

"AutoVerilog_GetInstModuleName 获取例化名和模块名{{{2
"--------------------------------------------------
" Function: AutoVerilog_GetInstModuleName
" Input: 
"   Must put cursor to /*autoinst*/ position
" Description:
" e.g
"   module_name #(
"       .A_PARAMETER (A_PARAMETER)
"       .B_PARAMETER (B_PARAMETER)
"   )
"   inst_name
"   (
"       ......
"       /*autoinst*/
"       ......
"   );
" Output:
"   module_name and inst_name
"   idx1: line index of inst_name
"   idx2: line index of );
"   idx3: line index of module_name
"---------------------------------------------------
function g:AutoVerilog_GetInstModuleName()
    "record original idx & col to cursor back to orginal place
    let orig_idx = line('.')
    let orig_col = col('.')

    "get module_name & inst_name by search function
    let idx = line('.')
    let inst_name = ''
    let module_name= ''
    let wait_semicolon_pair = 0
    let wait_module_name = 0

    while 1
        "skip function must have lines input
        let idx = g:AutoVerilog_SkipCommentLine(1,idx,getline(1,line('$')))
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        "afer skip, still use current buffer
        let line = getline(idx)

        "abnormal break
        if wait_semicolon_pair == 1
            if idx == 0 || getline(idx) =~ '^\s*module' || getline(idx) =~ ');' || getline(idx) =~ '(.*)\s*;'
                echohl ErrorMsg | echo "Abnormal break when GetInstModuleName, idx = ".idx| echohl None
                let [module_name,inst_name,idx1,idx2,idx3] = ['','',0,0,0]
                break
            endif
        endif

        "get inst_name
        if line =~ '('
            let left_simicolon_list = []
            call substitute(line,'(','\=add(left_simicolon_list,submatch(0))','g')

            "find position of '('
            "in case of problem like 
            "   Register #(.WIDTH(32), .INIT(EXC_Vector_Base_Reset)) PC (
            "must get all column number of '('
            let col_match = line
            let cols = []
            let pos = 0

            while col_match =~ '('
                call add(cols,match(col_match,'(') + pos)
                let pos = pos + 1
                let col_match = substitute(col_match,'(','','')
            endwhile

            for col in cols
                call cursor(idx,col+1)
                "search for pair ()
                if searchpair('(','',')','nW') <= 0
                    let index = line('.')
                    let col = col('.')
                    echohl ErrorMsg | echo "() pair not-match in autoinst, line: ".index." colunm: ".col | echohl None
                    return
                else
                    "searchpair() may err pair when 
                    "( ..... //)
                    ")
                    "exist
                    "use % instead
                    execute 'normal %'
                    let index = line('.')
                    let col = col('.')
                endif
                "search for none-blank character,skip comment
                call search('\(\/\/.*\)\@<![^ \/]')
                "if it is ';' then pair
                if getline('.')[col('.')-1] == ';'
                    let wait_semicolon_pair = 1
                    break
                endif
                let wait_semicolon_pair = 0
            endfor

            if wait_semicolon_pair == 1
                "place cursor back to where ')' pair
                call cursor(index,col)

                "record ); position
                let idx2 = line('.')

                "call searchpair('(','',')','bW')
                execute 'normal %'

                "find position of inst_name,skip comment
                call search('\(\/\/.*\)\@<!\w\+','b')
                "get inst_name
                let inst_name = expand('<cword>')

                "record inst_name position
                let idx1 = line('.')

                let wait_module_name = 1
            endif
        endif

        "get module_name
        if wait_module_name == 1
            "search for last none-blank character,skip comment
            call search('\(\/\/.*\)\@<![^ \/]','bW')
            "parameter exists
            if getline('.')[col('.')-1] == ')'
                if searchpair('(','',')','bW','getline(".")=~"^\\s*\/\/"') > 0
                    let index = line('.')
                    let col = col('.')
                else
                    let index = line('.')
                    let col = col('.')
                    echohl ErrorMsg | echo "() pair not-match in parameter, line: ".index." colunm: ".col | echohl None
                endif
                call search('\(\/\/.*\)\@<!\w\+','bW')
            "find position of module_name,skip comment
            else
                call search('\(\/\/.*\)\@<!\w\+','bW')
            endif
            let module_name = expand('<cword>')

            "record module_name position
            let idx3 = line('.')
            break
        endif

        let idx = idx -1

    endwhile

    "cursor back
    call cursor(orig_idx,orig_col)

    "erorr process
    if module_name == '' || inst_name == ''
        echohl ErrorMsg | echo "Cannot find module_name or inst_name from ".orig_idx.','.orig_col | echohl None
        return ['','',0,0,0]
    endif

    return [module_name,inst_name,idx1,idx2,idx3]

endfunction
"}}}2

"AutoVerilog_RsvModuleLine 删除所有Module外的行{{{2
"--------------------------------------------------
" Function: AutoVerilog_RsvModuleLine()
"
" Description:
"   Remove lines outside specific module, reserve module lines
"   e.g
"   module a();
"     uart u_uart();
"   endmodule
"   module b();
"     uart #(para=2) u_uart ();
"   endmodule
"
"   --->AutoVerilog_RsvModuleLine(lines,a)
"
" Output:
"   module a();
"     uart #(para=2) u_uart ();
"   endmodule
"---------------------------------------------------
function g:AutoVerilog_RsvModuleLine(lines,module)
    let find_module = 0
    let in_module = 0
    let multiline_module = ''
    let proc_lines = []
    for line in a:lines
        "single line
        if line =~ '^\s*module'
            if line =~ '^\s*module'.'\s\+'.'\<'.a:module.'\>'
                call add(proc_lines,line)
                let in_module = 1
            elseif line =~ '^\s*module\s*$'
                let multiline_module = matchstr(line,'^\s*module')
                let find_module = 1
            else
                call add(proc_lines,'')
            endif
            continue
        endif
        "multi line
        if find_module == 1 && in_module == 0
            if line =~ '^\s*'.'\<'.a:module.'\>'
                call add(proc_lines,multiline_module)
                call add(proc_lines,line)
                let in_module = 1
                continue
            elseif line =~ '^\s*$' || line =~ '^\s*\/\/.*$'
                call add(proc_lines,line)
                continue
            else
                call add(proc_lines,'')
            endif
        endif
        "endmodule
        if in_module == 1
            call add(proc_lines,line)
            if line =~ 'endmodule'
                let in_module = 0
                continue
            endif
        "outisde module
        else
            call add(proc_lines,'')
        endif
    endfor

    return proc_lines
endfunction
"}}}2

"AutoInst-Kill
"KillAutoInst 删除所有输入输出端口例化{{{2
"--------------------------------------------------
" Function: KillAutoInst
" Input: 
"   Must put cursor to /*autoinst*/ position
" Description:
" e.g kill all declaration after /*autoinst*/
"    
"   module_name
"   inst_name
"   (   
"       .clk        (clk),      //input
"       /*autoinst*/
"       .port_b     (port_b)    //output
"   );
"   
"   --------------> after KillAutoInst
"
"   module_name
"   inst_name
"   (   
"       .clk        (clk),      //input
"       /*autoinst*/);
"
" Output:
"   line after kill
"---------------------------------------------------
function s:KillAutoInst() 
    let orig_idx = line('.')
    let orig_col = col('.')
    let idx = line('.')
    let line = getline(idx)
    if line =~ '/\*\<autoinst\>'
        "if current line end with ');', one line
        if line =~');\s*$'
            return
        else
            "keep current line
            let line = substitute(line,'\*/.*$','\*/);','')
            call setline(idx,line)
            "if current line not end with ');', multi-line
            let idx = idx + 1
            while 1
                let line = getline(idx)
                "end of inst
                if line =~ ');\s*$'
                    "call deletebufline('%',idx)
                    execute ':'.idx.'d'
                    break
                "abnormal end
                elseif line =~ 'endmodule' || idx == line('$')
                    echohl ErrorMsg | echo "Error running KillAutoInst! Kill abnormally till the end!"| echohl None
                    break
                "middle
                else
                    "call deletebufline('%',idx)
                    execute ':'.idx.'d'
                endif
            endwhile
        endif
    else
        echohl ErrorMsg | echo "Error running KillAutoInst! Kill line not match /*autoinst*/ !"| echohl None
    endif
    "cursor back
    call cursor(orig_idx,orig_col)
endfunction
"}}}2

"AutoInst-Draw 
"DrawIO 按格式输出例化IO口{{{2
"--------------------------------------------------
" Function: DrawIO
" Input: 
"   io_seqs : new inst io sequences for align
"   io_list : old inst io name list
"   chg_io_names : old inst io names that has been changed
"   tcmt_names : old inst io names that has tail comments
"
" Description:
" e.g draw io port sequences
"   [wire,1,input,'c0','c0',clk,0,'       input       clk,']
"   [reg,5,output,31,0,port_b,0,'    output reg [31:0] port_b']
"   module_name
"   inst_name
"   (
"       .clk        (clk),      //input
"       .port_b     (port_b)    //output
"   );
"
" Output:
"   line that's aligned
"   e.g
"       .signal_name   (signal_name[width1:width2]      ), //io_dir
"---------------------------------------------------
function s:DrawIO(io_seqs,io_list,chg_io_names,tcmt_names)
    let prefix = s:autoinst_st_prefix.repeat(' ',4)
    let io_list = copy(a:io_list)
    let chg_io_names = copy(a:chg_io_names)
    let tcmt_names = copy(a:tcmt_names)

    "guarantee spaces width{{{3
    let max_lbracket_len = 0
    let max_rbracket_len = 0
    for seq in sort(map(keys(a:io_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = a:io_seqs[seq]
        let type = value[0]

        "calculate maximum len of position to Draw
        if type != 'keep' 
            let name = value[5]
            let width = value[8]
            let connect = name.width
            "io that's changed will be keeped if config 
            if g:atv_autoinst_keep_chg == 1
                if(has_key(chg_io_names,name))
                    let connect = chg_io_names[name]
                    "when use changed io, no lspace
                    let s:lspace = ''
                endif
            endif
            "prefix.'.'.name.name2bracket.'('.lspace.connect.width2bracket.')'
            if g:atv_autoinst_style == 0
                let max_lbracket_len = max([max_lbracket_len,len(prefix)+len('.')+len(name)+4,g:atv_autoinst_name_pos])
                let max_rbracket_len = max([max_rbracket_len,max_lbracket_len+len('(')+len(s:lspace)+len(connect)+4,g:atv_autoinst_sym_pos])
            "prefix.','.'.'.name.name2bracket.'('.lspace.connect.width2bracket.')'
            else
                let max_lbracket_len = max([max_lbracket_len,len(prefix)+len(',')+len('.')+len(name)+4,g:atv_autoinst_name_pos])
                let max_rbracket_len = max([max_rbracket_len,max_lbracket_len+len('(')+len(s:lspace)+len(connect)+4,g:atv_autoinst_sym_pos])
            endif
        endif
    endfor
    "}}}3

    "draw io{{{3
    let lines = []
    let last_port_flag = 0

    "io_list can be changed in function, therefore record if it's empty first
    if io_list == []
        let io_list_empty = 1
    else
        let io_list_empty = 0
    endif

    for seq in sort(map(keys(a:io_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = a:io_seqs[seq]
        let type = value[0]
        let line = value[7]
        "add single comment/ifdef line{{{4
        if type == 'keep' 
            if line =~ '^\s*\/\/'
                if g:atv_autoinst_incl_cmnt == 1
                    let line = prefix.substitute(line,'^\s*','','')
                    call add(lines,line)
                else
                    "ignore comment line when not config
                endif
            elseif line =~ '^\s*\`\(if\|elsif\|else\|endif\)'
                if g:atv_autoinst_incl_ifdef == 1
                    let line = prefix.substitute(line,'^\s*','','')
                    call add(lines,line)
                else
                    "ignore ifdef line when not config
                endif
            endif
        "}}}4
        "add io line{{{4
        else
            "Format IO sequences
            "[type,  sequence, io_dir, width1, width2, signal_name, last_port, line, width, first_port ]
            "name
            let name = value[5]

            "name2bracket
            let name2bracket = repeat(' ',max_lbracket_len-len(prefix)-len(name)-len('.'))

            "lspace

            "width
            let width = value[8]

            "io that's changed will be keeped if config 
            let connect = name.width
            if g:atv_autoinst_keep_chg == 1
                if(has_key(chg_io_names,name))
                    let connect = chg_io_names[name]
                    "when use changed io, no lspace
                    let s:lspace = ''
                endif
            endif
            
            "width2bracket
            "don't align tail if config
            if g:atv_autoinst_tail_nalign == 1
                let width2bracket = ''
            else
                let width2bracket = repeat(' ',max_rbracket_len-max_lbracket_len-len('(')-len(s:lspace)-len(connect))
            endif

            "comma
            let last_port = value[6]
            let first_port = value[9]
            if g:atv_autoinst_style == 0
                if last_port == 1
                    let comma = ' '         "space
                    let last_port_flag = 1  "special case: last port has been put in keep_io_list, there exist no last_port
                else
                    let comma = ','         "comma exists
                endif
            else
                if first_port == 1
                    let comma = ' '         "space
                else
                    let comma = ','         "comma exists
                endif
            endif

            "io_dir
            let io_dir = value[2]
            let io_dir_name_list = split(g:atv_autoinst_io_dir_name)
            if io_dir == 'input'
                let io_dir = io_dir_name_list[0]
            elseif io_dir == 'output'
                let io_dir = io_dir_name_list[1]
            elseif io_dir == 'inout'
                let io_dir = io_dir_name_list[2]
            elseif io_dir == 'interface' && len(io_dir_name_list) == 4
                let io_dir = io_dir_name_list[3]
            endif

            "Draw IO by config
            if g:atv_autoinst_style == 0
                let line = prefix.'.'.name.name2bracket.'('.s:lspace.connect.width2bracket.')'.comma
            else
                let line = prefix.comma.'.'.name.name2bracket.'('.s:lspace.connect.width2bracket.')'
            endif

            "tail comment
            let tcmt = ''

            if g:atv_autoinst_io_dir == 1
                let tcmt = tcmt.g:atv_autoinst_tcmt_delim.io_dir
            endif

            "empty list, default
            "update list, draw io by config
            if io_list_empty == 0
                "process //INST_NEW
                let io_idx = index(io_list,name) 
                "name not exist in old io_list, add //INST_NEW
                if io_idx == -1
                    if g:atv_autoinst_inst_new == 1
                        let tcmt = tcmt.g:atv_autoinst_tcmt_delim.'INST_NEW'
                        "time stamp
                        if g:atv_autoinst_inst_tstp == 1
                            let tcmt = tcmt.g:atv_autoinst_tcmt_delim.'@'.strftime(g:atv_autoinst_inst_tstp_fmt)
                        endif
                    endif
                "name already exist in old io_list,cover
                else
                    call remove(io_list,io_idx)
                endif
            endif

            "process sv_interface
            if type == 'interface'
                let ifname = value[7]
                let tcmt = tcmt.g:atv_autoinst_tcmt_delim.ifname
            endif

            "add tail comment
            if tcmt != ''
                let tcmt =  substitute(tcmt,'\V'.escape(g:atv_autoinst_tcmt_delim,'\/'),'','')        "delete first delimiter
            endif

            let line = line.' //'.tcmt

            "add user tail comment
            if has_key(tcmt_names,name)
                let user_tcmt = tcmt_names[name]
                if g:atv_autoinst_usr_cmnt == 1 && user_tcmt != '' 
                    if (user_tcmt != io_dir) 
                                \ && (user_tcmt != 'INST_NEW')
                                \ && (user_tcmt != io_dir.g:atv_autoinst_tcmt_delim.'INST_NEW')
                        let line = line.' //'.user_tcmt
                    endif
                endif
            endif

            call add(lines,line)

            "in case special case happen(last port has been put in keep_io_list, there exist no last_port)
            "same time last line is not an io type, must record last_port index here
            let self_last_port_idx = index(lines,line) 

        endif
    "}}}4
    endfor

    "special case: last port has been put in keep_io_list, there exist no last_port
    if g:atv_autoinst_style == 0
        if last_port_flag == 0
            "set last item as last_port
            let lines[self_last_port_idx] = substitute(lines[self_last_port_idx],',',' ','') 
        endif
    "no speicial case for first port
    endif

    if io_list == []
    "remain port in io_list
    else
        if g:atv_autoinst_inst_del == 1
            for name in io_list
                let line = prefix.'//INST_DEL: Port '.name.' has been deleted.'
                "time stamp
                if g:atv_autoinst_inst_tstp == 1
                    let line = line.g:atv_autoinst_tcmt_delim.'@'.strftime(g:atv_autoinst_inst_tstp_fmt)
                endif
                call add(lines,line)
            endfor
        endif
    endif
    "}}}3

    if lines == []
        echohl ErrorMsg | echo "Error io_seqs input for function DrawIO! io_seqs has no input/output definition! Possibly written in verilog-95 but atv_autoinst_95_support not open, or bracket not match in inst list " | echohl None
    endif

    return lines

endfunction
"}}}2

"}}}1


endif
"-----------------------------------------------------------------------------
" Vim Plugin for Verilog Code Automactic Generation 
" Author:         HonkW
" Website:        https://honk.wang
" Last Modified:  2022/12/06 23:20
" File:           autopara.vim
" Note:           AutoPara function self-made
"------------------------------------------------------------------------------

"Sanity checks 启动判断{{{1
if !exists("g:loaded_automatic_verilog_autopara")
let g:loaded_automatic_verilog_autopara = 1
"}}}1

"Defaults 默认配置{{{1
"AutoPara 自动参数配置
"+-------------+-------------------------------------------------------------------------+
"|   st_pos    |                             start position                              |
"+-------------+-------------------------------------------------------------------------+
"|  name_pos   |                          signal name position                           |
"+-------------+-------------------------------------------------------------------------+
"|   sym_pos   |                          symbol name position                           |
"+-------------+-------------------------------------------------------------------------+
"|  only_port  | add only port parameter definition,ignore parameter = value; definition |
"+-------------+-------------------------------------------------------------------------+
"|  para_new   |     add //PARA_NEW if parameter has been newly added to the module      |
"+-------------+-------------------------------------------------------------------------+
"|  para_del   |      add //PARA_DEL if parameter has been deleted from the module       |
"+-------------+-------------------------------------------------------------------------+
"|  keep_chg   |                         keep changed parameter                          |
"+-------------+-------------------------------------------------------------------------+
"|  incl_cmnt  |       include comment line of // (/*...*/ will always be ignored)       |
"+-------------+-------------------------------------------------------------------------+
"| incl_ifdef  |                    include ifdef like `ifdef `endif                     |
"+-------------+-------------------------------------------------------------------------+
"| tail_nalign |                don't do alignment in tail when autopara                 |
"+-------------+-------------------------------------------------------------------------+
let g:_ATV_AUTOPARA_DEFAULTS = {
            \'st_pos':      4,
            \'name_pos':    32,
            \'sym_pos':     64,
            \'only_port':   0,
            \'para_new':    1,
            \'para_del':    1,
            \'keep_chg':    1,        
            \'incl_cmnt':   0,
            \'incl_ifdef':  0,    
            \'tail_nalign': 0    
            \}
for s:autopara_key in keys(g:_ATV_AUTOPARA_DEFAULTS)
    if !exists('g:atv_autopara_' . s:autopara_key)
        let g:atv_autopara_{s:autopara_key} = copy(g:_ATV_AUTOPARA_DEFAULTS[s:autopara_key])
    endif
endfor
let s:autopara_st_prefix = repeat(' ',g:atv_autopara_st_pos)
"}}}1

"Keys 快捷键{{{1
amenu 9998.3.1 &Verilog.AutoPara.AutoPara(0)<TAB>One                             :call g:AutoPara(0)<CR>
amenu 9998.3.2 &Verilog.AutoPara.AutoPara(1)<TAB>All                             :call g:AutoPara(1)<CR>
amenu 9998.3.3 &Verilog.AutoPara.AutoParaValue(0)<TAB>One                        :call g:AutoParaValue(0)<CR>
amenu 9998.3.4 &Verilog.AutoPara.AutoParaValue(1)<TAB>All                        :call g:AutoParaValue(1)<CR>
amenu 9998.3.5 &Verilog.AutoPara.KillAutoPara(0)<TAB>One                         :call g:KillAutoPara(0)<CR>
amenu 9998.3.5 &Verilog.AutoPara.KillAutoPara(1)<TAB>All                         :call g:KillAutoPara(1)<CR>

if !hasmapto(':call g:AutoPara(0)<ESC>')
    map <S-F4>      :call g:AutoPara(0)<ESC>
endif
if !hasmapto(':call g:AutoParaValue(0)<ESC>')
    map <S-F5>      :call g:AutoParaValue(0)<ESC>
endif
"}}}1

"AutoPara 自动参数{{{1
"--------------------------------------------------
" Function: AutoPara
" Input: 
"   mode : mode for autoinstparam
" Description:
"   autopara for inst module
"   mode = 1, autoinstparam all parameter
"   mode = 0, autoinstparam only one parameter
" Output:
"   Formatted autoinstparam code
" Note:
"   list of parameter sequences
"    0     1         2               3                4                    5     6
"   [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 
"   para_seqs = {seq : value }
"   para_names = {parameter_name : value }
"---------------------------------------------------
function! g:AutoPara(mode)
    "Get module-file-dir dictionary
    let [files,modules] = g:AutoVerilog_GetModuleFileDirDic()

    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')

    "AutoPara all start from top line, AutoPara once start from first /*autoinstparam*/ line
    if a:mode == 1
        call cursor(1,1)
    elseif a:mode == 0
        call cursor(line('.'),1)
    else
        echohl ErrorMsg | echo "Error input for AutoPara(),input mode = ".a:mode| echohl None
        return
    endif

    while 1
        "Put cursor to /*autoinstparam*/ line
        if search('\/\*autoinstparam\*\/','W') == 0
            break
        endif

        "Skip comment line //
        if getline('.') =~ '^\s*\/\/'
            continue
        endif

        "Get module_name & inst_name
        let [module_name,inst_name,idx1,idx2] = s:GetParaModuleName()

        "Get keep inst parameter & update inst parameter list
        let keep_para_list = s:GetInstPara(getline(idx1,line('.')))
        let upd_para_list = s:GetInstPara(getline(line('.'),idx2))
        "Get changed parameter names
        let chg_para_names = s:GetChangedPara(getline(line('.'),idx2))

        "Get parameter sequences {sequence : value}
        if has_key(modules,module_name)
            let file = modules[module_name]
            let dir = files[file]
            "read file
            let lines = readfile(dir.'/'.file)
            "reserve only module lines, in case of multiple module in same file
            let lines = g:AutoVerilog_RsvModuleLine(lines,module_name)
            "parameter sequences
            let para_seqs = s:GetPara(lines,'seq')
            let para_names = s:GetPara(lines,'name')
        else
            echohl ErrorMsg | echo "file: ".module_name.".v does not exist in cur dir ".getcwd() | echohl None
            if a:mode == 1
                continue
            elseif a:mode == 0
                return
            else
                echohl ErrorMsg | echo "Error input for AutoPara(),input mode = ".a:mode| echohl None
                return
            endif
        endif

        "Remove parameter from para_seqs that want to be keep when autoinstparam
        "   value = [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 
        "   para_seqs = {sequence : value }
        "   para_names = {parameter_name : value }
        for name in keep_para_list
            if has_key(para_names,name)
                let value = para_names[name]
                let seq = value[1]
                call remove(para_seqs,seq)
            endif
        endfor

        "Kill all contents under /*autoinstparam*/ untill inst_name
        "Current position must be at /*autoinstparam*/ line
        call s:KillAutoPara(inst_name)

        "Draw parameter, use para_seqs to cover update parameter list
        "if para_seqs has new parameter_name that's never in upd_para_list, add //PARA_NEW
        "if para_seqs has same parameter_name that's in upd_para_list, cover
        "if para_seqs doesn't have parameter_name that's in upd_para_list, add //PARA_DEL
        "if para_seqs connection has been changed, keep it
        let lines = s:DrawPara(para_seqs,upd_para_list,chg_para_names)

        "Delete current line )
        let line = substitute(getline(line('.')),')\s*','','')
        call setline(line('.'),line)
        "Append parameter and )
        call add(lines,s:autopara_st_prefix.')')
        call append(line('.'),lines)

        "mode = 0, only autopara once
        if a:mode == 0
            break
            "mode = 1, autopara all
        else
        endif

    endwhile

    "Put cursor back to original position
    call cursor(orig_idx,orig_col)
endfunction

"}}}1

"AutoParaValue 自动参数Value{{{1
"--------------------------------------------------
" Function: AutoParaValue
" Input: 
"   mode : mode for autoinstparam
" Description:
"   auto para value for inst module
"   mode = 1, autoinstparam_value all parameter
"   mode = 0, autoinstparam_value only one parameter
" Output:
"   Formatted autoinstparam code
" Note:
"   list of parameter sequences
"    0     1         2               3                4                    5     6
"   [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 
"   para_seqs = {seq : value }
"   para_names = {parameter_name : value }
"---------------------------------------------------
function! g:AutoParaValue(mode)
    "Get module-file-dir dictionary
    let [files,modules] = g:AutoVerilog_GetModuleFileDirDic()

    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')

    "AutoPara all start from top line, AutoPara once start from first /*autoinstparam_value*/ line
    if a:mode == 1
        call cursor(1,1)
    elseif a:mode == 0
        call cursor(line('.'),1)
    else
        echohl ErrorMsg | echo "Error input for AutoParaValue(),input mode = ".a:mode| echohl None
        return
    endif

    while 1
        "Put cursor to /*autoinstparam*/ line
        if search('\/\*autoinstparam_value\*\/','W') == 0
            break
        endif

        "Get module_name & inst_name
        let [module_name,inst_name,idx1,idx2] = s:GetParaModuleName()

        "Get keep inst parameter & update inst parameter list
        let keep_para_list = s:GetInstPara(getline(idx1,line('.')))
        let upd_para_list = s:GetInstPara(getline(line('.'),idx2))

        "Get parameter sequences {sequence : value}
        if has_key(modules,module_name)
            let file = modules[module_name]
            let dir = files[file]
            "read file
            let lines = readfile(dir.'/'.file)
            "reserve only module lines, in case of multiple module in same file
            let lines = g:AutoVerilog_RsvModuleLine(lines,module_name)
            "parameter sequences
            let para_seqs = s:GetPara(lines,'seq')
            let para_names = s:GetPara(lines,'name')
        else
            echohl ErrorMsg | echo "file: ".module_name.".v does not exist in cur dir ".getcwd() | echohl None
            if a:mode == 1
                continue
            elseif a:mode == 0
                return
            else
                echohl ErrorMsg | echo "Error input for AutoParaValue(),input mode = ".a:mode| echohl None
                return
            endif
        endif

        "Remove parameter from para_seqs that want to be keep when autoinstparam
        "   value = [type, sequence, parameter_name, parameter_value ,last_parameter]
        "   para_seqs = {seq : value }
        "   para_names = {parameter_name : value }
        for name in keep_para_list
            if has_key(para_names,name)
                let value = para_names[name]
                let seq = value[1]
                call remove(para_seqs,seq)
            endif
        endfor

        "Kill all contents under /*autoinstparam_value*/ untill inst_name
        "Current position must be at /*autoinstparam_value*/ line
        call s:KillAutoPara(inst_name)

        "Draw parameter value, use para_seqs to cover update parameter list
        "if para_seqs has new parameter_name that's never in upd_para_list, add //PARA_NEW
        "if para_seqs has same parameter_name that's in upd_para_list, cover
        "if para_seqs doesn't have parameter_name that's in upd_para_list, add //PARA_DEL
        let lines = s:DrawParaValue(para_seqs,upd_para_list)

        "Delete current line )
        let line = substitute(getline(line('.')),')\s*','','')
        call setline(line('.'),line)
        "Append parameter and )
        call add(lines,s:autopara_st_prefix.')')
        call append(line('.'),lines)

        "mode = 0, only autopara once
        if a:mode == 0
            break
            "mode = 1, autopara all
        else
        endif

    endwhile

    "Put cursor back to original position
    call cursor(orig_idx,orig_col)
endfunction

"}}}1

"KillAutoPara Kill自动参数{{{1
"--------------------------------------------------
" Function: KillAutoPara
" Input: 
"   mode : mode for kill autopara
" Description:
"   autopara for inst module
"   mode = 1, autoinstparam all parameter
"   mode = 0, autoinstparam only one parameter
" Output:
"   Killed autopara code
"---------------------------------------------------
function! g:KillAutoPara(mode) abort

    "Record current position
    let orig_idx = line('.')
    let orig_col = col('.')

    "AutoPara all start from top line, AutoPara once start from first /*autoinstparam*/ line
    if a:mode == 1
        call cursor(1,1)
    elseif a:mode == 0
        call cursor(line('.'),1)
    else
        echohl ErrorMsg | echo "Error input for AutoPara(),input mode = ".a:mode| echohl None
        return
    endif

    while 1
        "Put cursor to /*autoinstparam*/ or /*autoinstparam_value*/ line
        if search('\(\/\*autoinstparam\*\/\)\|\(\/\*autoinstparam_value\*\/\)','W') == 0
            break
        endif

        "Skip comment line //
        if getline('.') =~ '^\s*\/\/'
            continue
        endif

        "Get module_name & inst_name
        let [module_name,inst_name,idx1,idx2] = s:GetParaModuleName()

        "Kill all contents under /*autoinstparam*/ untill inst_name
        "Current position must be at /*autoinstparam*/ line
        call s:KillAutoPara(inst_name)

        "mode = 0, only kill autoinst once
        if a:mode == 0
            break
        "mode = 1, kill autoinst all
        endif
    endwhile

    "cursor back
    call cursor(orig_idx,orig_col)

endfunction
"}}}1

"Sub Function 辅助函数{{{1
"AutoPara-Get
"GetPara 获取参数列表{{{2
"--------------------------------------------------
" Function: GetPara
" Input: 
"   lines : all lines to get parameter
"   mode : different use of keys
"          seq -> use seq as key
"          name -> use signal_name as key
" Description:
"   Get parameter info from declaration
"   e.g
"   module_name #(
"       parameter A = 16,
"       parameter B = 4'd11,
"       //comment line
"       parameter C = 16'h55
"   )
"   inst_name
"   (
"       input       clk,
"       input       rst,
"       input       port_a,
"       output reg  port_b_valid,
"       output reg [31:0] port_b
"   );
"   parameter D = 10_0000;
"   parameter E = 'HEAD';
"
"   e.g parameter sequences
"    0     1         2               3                4                    5     6
"   [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 
"   [port,1,'A', '16',0,'',0]
"   [port,2,'B', '4'd11',0,'',0]
"   [keep,3,'c0','c0',0,'    //comment line',0]
"   [port,4,'C', '16'h55',1,'',0]
"   [decl,5,'D', '10_0000',0,'',0]
"   [decl,6,'E', ''HEAD'',0,'',1]
"
" Output:
"   list of parameter sequences
"    0     1         2               3                4                    5     6
"   [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 
"---------------------------------------------------
function s:GetPara(lines,mode)
    let idx = 0

    "wait for parameter 
    let wait_module = 1
    let wait_hash_flag = 1
    let wait_left_braket = 1
    let wait_port_para = 1
    let wait_right_braket = 1
    let wait_decl_para = 1

    "record single comment line & ifdef
    "record port & declaration parameter
    let line_idxs = {}
    let para_seqs = {}

    "get parameter seqs from line {{{3
    while idx < len(a:lines)
        let idx = idx + 1
        let idx = g:AutoVerilog_SkipCommentLine(2,idx,a:lines)  "skip pair comment line
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        let line = a:lines[idx-1]
        "delete comment line in the middle
        let line = substitute(line,'^\s*\([^s \& ^/]\)\+.*\zs\/\/.*','','')

        "find module 
        if line =~ '^\s*module'
            let wait_module = 0
        endif

        "until module,skip 
        if wait_module == 1 
            continue
        endif

        "find #(
        if wait_module == 0 && line =~ '#\s*('
            let wait_left_braket = 0
        elseif wait_module == 0 && line =~ '#\s*$'
            let wait_hash_flag = 0
        elseif line =~ '^\s*(' && wait_hash_flag==0
            let wait_left_braket = 0
        endif

        "record single comment/ifdef line in port parameter 
        if wait_left_braket == 0 && wait_right_braket == 1 
            if line =~ '^\s*\`\(if\|elsif\|else\|endif\)' || (line =~ '^\s*\/\/' && line !~ '^\s*\/\/\s*{{{')
                "[type, idx, line]
                let type = 'keep'
                let value = [type,idx,line]
                call extend(line_idxs,{idx : value})
                continue
            endif
        endif
        "}}}4

        "find port parameter 
        if wait_left_braket == 0 && line =~ 'parameter'
            let wait_port_para = 0
        endif

        "record port parameter line
        if wait_port_para == 0 && wait_right_braket == 1 
            "[type, idx, line]
            let type = 'port'
            let value = [type,idx,line]
            call extend(line_idxs,{idx : value})
        endif

        "find ), skip function like $clog2(BMAN)
        if wait_port_para == 0 
            if line =~ ')' && line !~ '\$\w\+(.*)'
                let wait_right_braket = 0
                continue
            endif
        "no #() parameter, skip
        else        
            if wait_left_braket == 1 && line =~ 'parameter'
                let wait_right_braket = 0
            endif
        endif

        "record single comment/ifdef line in declaration parameter 
        if wait_right_braket == 0 && wait_decl_para == 1 
            if line =~ '^\s*\`\(if\|elsif\|else\|endif\)' || (line =~ '^\s*\/\/' && line !~ '^\s*\/\/\s*{{{')
                "[type, idx, line]
                let type = 'keep'
                let value = [type,idx,line]
                call extend(line_idxs,{idx : value})
                continue
            endif
        endif
        "}}}4
        
        "record normal parameter 
        if wait_right_braket == 0 && line =~ 'parameter'
            let wait_decl_para = 0
        endif

        "record normal parameter 
        if wait_decl_para == 0
            "[type, idx, line]
            let type = 'decl'
            let value = [type,idx,line]
            call extend(line_idxs,{idx : value})
        endif

        "find ; wait for parameter again
        if wait_decl_para == 0 && line =~ ';'
            let wait_decl_para = 1
        endif

    endwhile
    "}}}3

"    "{{{3 Problem with `ifdef and //single comment line
    let last_port_para_idx = 0
    let last_decl_para_idx = 0

    "remove single comment line before first declaration parameter
    "find last port parameter first 
    for idx in sort(map(keys(line_idxs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = line_idxs[idx]
        let type = value[0]
        if type == 'port'
            let last_port_para_idx = idx 
        endif
    endfor
    "find last decl parameter first 
    for idx in sort(map(keys(line_idxs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = line_idxs[idx]
        let type = value[0]
        if type == 'decl'
            let last_decl_para_idx = idx 
        endif
    endfor

    "remove single comment line
    for idx in sort(map(keys(line_idxs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = line_idxs[idx]
        let type = value[0]
        let line = value[2]
        "search for idx after last port parameter
        if idx > last_port_para_idx
            if type == 'keep'
                if line =~ '^\s*\/\/'
                    call remove(line_idxs,idx)
                endif
            elseif type == 'decl'
                break
            endif
        endif
    endfor

    "---------------------------------------------------------------
    " Problem Here. Cannot be solved right now.
    " Description:
    " cannot keep ifdef ... endif for declaration parameter since it's mixed with other line ifdef 
    " e.g 
    " module test #( 
    "   parameter A = 0,
    "   parameter B = 0,
    " )
    " (
    "   `ifdef
    "   input aaaa;
    "   output bbbb;
    "   `endif
    " );
    "   `ifdef  
    "       parameter C = 0;
    "       parameter D = 0;
    "   `endif
    "
    "   `ifdef
    "       assign bbbb = aaaa;
    "   `endif
    "---------------------------------------------------------------
    "remove single comment line after last declaration parameter
    for idx in reverse(sort(map(keys(line_idxs),'str2nr(v:val)'),g:atv_sort_funcref))
        let value = line_idxs[idx]
        let type = value[0]
        let line = value[2]
        if type == 'keep'
            if line =~ '^\s*\/\/'
                call remove(line_idxs,idx)
            endif
        elseif type == 'decl' || type == 'port'
            break
        endif
    endfor

    "ifdef keeped if below is declaration parameter
    for idx in sort(map(keys(line_idxs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = line_idxs[idx]
        let type = value[0]
        let line = value[2]
        "search for idx after last port parameter
        if idx > last_port_para_idx
            if type == 'keep'
                if line =~ '^\s*\`if' 
                    if idx < last_decl_para_idx
                        "keep ifdef
                    else
                        "remove ifdef
                        call remove(line_idxs,idx)
                    endif
                endif
            elseif type == 'decl'
                break
            endif
        endif
    endfor

    let endif_exist = 0
    "endif keeped only once after declaration parameter
    for idx in sort(map(keys(line_idxs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = line_idxs[idx]
        let type = value[0]
        let line = value[2]
        "search for idx after last decl parameter
        if idx > last_decl_para_idx
            if type == 'keep'
                if endif_exist == 1
                    "remove endif
                    call remove(line_idxs,idx)
                elseif line =~ '^\s*\`endif' 
                    "keep endif
                    let endif_exist = 1
                endif
            endif
        endif
    endfor
"    "}}}3

    "generate parameter seqs{{{3
    let seq = 0
    for idx in sort(map(keys(line_idxs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = line_idxs[idx]
        "[type, idx, line]
        let type = value[0]
        let line = value[2]

        if type == 'keep'
            let seq = seq + 1
                    "   [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 
            let value = [type, seq     , 'c0',           'c0',            0,                   line, 0]
            call extend(para_seqs, {seq : value})
        elseif type == 'port'
            let port_para_list = []
            "unify to use ',' as spliter
            for port_para in split(line,',',1)
                if port_para =~ '\w\+\s*=\s*\S\+\ze\s*'
                    call add(port_para_list,matchstr(port_para,'\w\+\s*=\s*\S\+\ze\s*'))
                endif
            endfor 

            for para in port_para_list
                let seq = seq + 1
                let p_name = matchstr(para,'\w\+\ze\s*=')
                let p_value = matchstr(para,'=\s*\zs\S\+')
                        "   [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 
                let value = [type, seq     , p_name        , p_value         ,0,                   '',   0]
                call extend(para_seqs, {seq : value})
            endfor
        elseif type == 'decl'
            let decl_para_list = []
            "unify to use ',' as spliter,add spliter for last_para
            let decl_para = substitute(line,';',',','g')
            call substitute(decl_para,'\w\+\s*=\s*\S\+\ze\s*,','\=add(decl_para_list,submatch(0))','g')
            for para in decl_para_list
                let seq = seq + 1
                let p_name = matchstr(para,'\w\+\ze\s*=')
                let p_value = matchstr(para,'=\s*\zs\S\+')
                        "   [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 
                let value = [type, seq     , p_name        , p_value         ,0,                   '',   0]
                call extend(para_seqs, {seq : value})
            endfor
        endif

    endfor
    "}}}3

    "find last_port{{{3
    
    "get last_port_seq and last_decl_seq
    if len(keys(para_seqs)) > 0
        "last parameter in port 
        let last_port_seq = 0
        for seq in sort(map(keys(para_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
            let value = para_seqs[seq]
            let type = value[0]
            if type == 'port'
                let last_port_seq = seq 
            endif
        endfor
        "last parameter in declaration
        let last_decl_seq = 0
        for seq in sort(map(keys(para_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
            let value = para_seqs[seq]
            let type = value[0]
            if(type == 'decl')
                let last_decl_seq = seq
            endif
        endfor 
    else
        echohl ErrorMsg | echo "Error para_seqs when GetPara! para_seqs length = ".len(keys(para_seqs))| echohl None
        echohl ErrorMsg | echo "Possibly no parameter exist" | echohl None
    endif

    "add last_port_parameter 
    if last_port_seq != 0
        let value = para_seqs[last_port_seq]
        "   [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 
        let value[4] = 1
        call extend(para_seqs,{last_port_seq : value})
    endif
    "add last_decl_parameter 
    if last_decl_seq != 0
        let value = para_seqs[last_decl_seq]
        "   [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 
        let value[6] = 1
        call extend(para_seqs,{last_decl_seq : value})
    endif
    "}}}3
    
    "output by mode{{{3
    if a:mode == 'seq'
        return para_seqs
    elseif a:mode == 'name'
        let para_names = {}
        for seq in keys(para_seqs)
            let value = para_seqs[seq]
            let p_name = value[2]
            call extend(para_names,{p_name : value})
        endfor
        return para_names
    else
        echohl ErrorMsg | echo "Error mode input for function GetPara! mode = ".a:mode| echohl None
    endif
    "}}}3

endfunction
"}}}2

"GetInstPara 获取例化参数{{{2
"--------------------------------------------------
" Function: GetInstPara
" Input: 
"   lines : lines to get inst parameter
" Description:
"   Get inst parameter info from lines
"   e.g_1
"   module_name #(
"       .A_PARAMETER (A_PARAMETER),
"       .B_PARAMETER (B_PARAMETER)
"   )
"   inst_name
"   (
"       ......
"   );
"
"   e.g_2
"   module_name 
"   #(
"       .C_PARAMETER (C_PARAMETER), .D_PARAMETER (D_PARAMETER),
"       .E_PARAMETER (E_PARAMETER)
"       
"   )
"   inst_name
"   (......);
"
" Output:
"   list of parameter sequences(according to input lines)
"   e.g_1
"   inst_para_list = ['A_PARAMETER','B_PARAMETER']
"   e.g_2
"   inst_para_list = ['C_PARAMETER','D_PARAMETER','E_PARAMETER']
"---------------------------------------------------
function s:GetInstPara(lines)
    let idx = 0
    let inst_para_list = []
    while idx < len(a:lines)
        let idx = idx + 1
        let idx = g:AutoVerilog_SkipCommentLine(2,idx,a:lines)  "skip pair comment line
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        let line = a:lines[idx-1]
        if line =~ '\.\s*\w\+\s*(.*)'
            call substitute(line,'\.\s*\zs\w\+\ze\s*(.*)','\=add(inst_para_list,submatch(0))','g')
        endif
    endwhile
    return inst_para_list
endfunction
"}}}2

"GetChangedPara 获取修改过的参数{{{2
"--------------------------------------------------
" Function: GetChangedPara
" Input: 
"   lines : lines to get parameter
" Description:
"   Get changed parameter info from lines
"   e.g
"   module_name #(
"       .A_PARAMETER (5'd20)
"       .B_PARAMETER (B_PARAMETER)
"   )
"   inst_name
"   (
"       ....
"   );
"
" Output:
"   dict of changed parameter (according to input lines)
"   e.g_1
"   cpara_names = {
"                   'A_PARAMETER':'5'd20'
"                 }
"---------------------------------------------------
function s:GetChangedPara(lines)
    let idx = 0
    let cpara_names = {}
    while idx < len(a:lines)
        let idx = idx + 1
        let idx = g:AutoVerilog_SkipCommentLine(2,idx,a:lines)  "skip pair comment line
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        let line = a:lines[idx-1]
        if line =~ '\.\s*\w\+\s*(.*)'
            let para_name = matchstr(line,'\.\s*\zs\w\+\ze\s*(.*)')
            let conn = matchstr(line,'\.\s*\w\+\s*(\s*\zs.\{-\}\ze\s*)')    "connection
            let conn_name = matchstr(conn,'\w\+')                           "connection name
            if para_name != conn_name
                call extend(cpara_names,{para_name : conn})
            endif
        endif
    endwhile
    return cpara_names
endfunction
"}}}2

"GetParaModuleName 获取参数位置和模块名{{{2
"--------------------------------------------------
" Function: GetParaModuleName
" Input: 
"   Must put cursor to /*autoinstparam*/ position
" Description:
" e.g
"   module_name #(
"       /*autoinstparam*/
"       .A_PARAMETER (A_PARAMETER)
"       .B_PARAMETER (B_PARAMETER)
"   )
"   inst_name
"   (
"       ......
"   );
" Output:
"   module_name
"   idx1: line index of module_name
"   idx2: line index of )
"---------------------------------------------------
function s:GetParaModuleName()
    "record original idx & col to cursor back to orginal place
    let orig_idx = line('.')
    let orig_col = col('.')

    "get module_name & inst_name by search function
    let idx = line('.')
    let module_name = ''
    let inst_name = ''
    let wait_semicolon_pair = 0

    while 1
        "skip function must have lines input
        let idx = g:AutoVerilog_SkipCommentLine(1,idx,getline(1,line('$')))
        if idx == -1
            echohl ErrorMsg | echo "Error when SkipCommentLine! return -1"| echohl None
        endif
        "afer skip, still use current buffer
        let line = getline(idx)

        "abnormal break
        if wait_semicolon_pair == 1
            if idx == 0 || getline(idx) =~ '^\s*module' || getline(idx) =~ ');' || getline(idx) =~ '(.*)\s*;'
                echohl ErrorMsg | echo "Abnormal break when GetParaModuleName, idx = ".idx| echohl None
                let [module_name,inst_name,idx1,idx2,idx3] = ['','',0,0,0]
                break
            endif
        endif

        "find position of '#('
        if line =~ '#'
            let col = match(line,'#')
            call cursor(idx,col+1)
            "search for none-blank character,skip comment
            call search('\(\/\/.*\)\@<![^ \/]')

            "if it is '(' then pair
            if getline('.')[col('.')-1] == '('
                let wait_semicolon_pair = 1
            endif

            if wait_semicolon_pair == 1
                "search for pair ()
                if searchpair('(','',')','','getline(".")=~"^\\s*\/\/"') > 0
                    let index = line('.')
                    let col = col('.')
                else
                    let index = line('.')
                    let col = col('.')
                    echohl ErrorMsg | echo "() pair not-match in autopara, line: ".index." colunm: ".col | echohl None
                    return
                endif

                "record ) position
                let idx2 = line('.')

                "get inst_name
                call search('\w\+')
                let inst_name = expand('<cword>')

                "find position of module_name
                call cursor(index,col)
                call searchpair('(','',')','bW','getline(".")=~"^\\s*\/\/"')
                call search('\w\+','b')

                "get module_name
                let module_name = expand('<cword>')

                "record module_name position
                let idx1 = line('.')

                break

            endif
        endif

        let idx = idx -1

    endwhile

    "cursor back
    call cursor(orig_idx,orig_col)

    "erorr process
    if wait_semicolon_pair == 0
        echohl ErrorMsg | echo "No parameter definition '#(' find here!"| echohl None
        return ['','',0,0]
    endif

    if module_name == '' || inst_name == ''
        echohl ErrorMsg | echo "Cannot find module_name or inst_name from ".orig_idx.','.orig_col | echohl None
        return ['','',0,0]
    endif

    return [module_name,inst_name,idx1,idx2]

endfunction
"}}}2

"AutoPara-Kill
"KillAutoPara 删除所有参数例化"{{{2
"--------------------------------------------------
" Function: KillAutoPara
" Input: 
"   inst_name
" Description:
" e.g kill all declaration after /*autoinstparam*/
"    
"   module_name #(
"       /*autoinstparam*/
"       .A      (16             ),
"       .B      (4'd11          ),
"       .C      (16'h55         ),
"       .D      (10_0000        ),
"       .E      ('HEAD'         )
"   )inst_name
"   
"   module_name #(
"       /*autoinstparam*/
"       .A      (16             ),
"       .B      (4'd11          ),
"       .C      (16'h55         ),
"       .D      (10_0000        ),
"       .E      ('HEAD'         ))inst_name
"
"   --------------> after KillAutoPara
"
"   module_name #(
"       /*autoinstparam*/)
"   inst_name
"
"   e.g. 2
"   module_name #(/*autoinstparam*/)inst_name();
"   --------------> after KillAutoPara
"
"   module_name #(/*autoinstparam*/)
"   inst_name();
"
" Output:
"   line after kill
"   kill untill inst_name
"---------------------------------------------------
function s:KillAutoPara(inst_name) 
    let prefix = s:autopara_st_prefix
    let orig_idx = line('.')
    let orig_col = col('.')
    let idx = line('.')
    let line = getline(idx)
    if line =~ '/\*\<autoinstparam\>' || line =~ '/\*\<autoinstparam_value\>' 
        let oneline = 0

        "if current line end with ')', one line
        "e.g. star #( /*autoinstparam*/ ) 
        "e.g. star #( /*autoinstparam*/ .ATEST(ATEST)) 
        if line =~ '\(\/\*autoinstparam\*\/\)'.'.*)\s*$' || 
        \          '\(\/\*autoinstparam_value\*\/\)'.'.*)\s*$'
            "delete contents after autoinstparam*/
            let line = substitute(line,'\*\/.*$','*/)','')
            call setline(idx,line)
            "still needed to get rid of ')' before inst_name
            let oneline = 0
        "if current line has inst_name, one line , append inst to another line
        "e.g. star #( /*autoinstparam*/ .ATEST(ATEST)) u_star 
        "e.g. star #( /*autoinstparam*/ .ATEST(ATEST)) u_star (/*autoinst*/);
        elseif line =~ '\(\/\*autoinstparam\*\/\)'.'.*)\s*'.a:inst_name || 
        \              '\(\/\*autoinstparam_value\*\/\)'.'.*)\s*'.a:inst_name
            let redundant = matchstr(line,a:inst_name.'.*$')
            let line = substitute(line,escape(redundant,'/*'),'','')
            "delete line after autoinstparam*/ "e.g. star #( /*autoinstparam*/ .ATEST(ATEST)) -->star #( /*autoinstparam*/) 
            let line = substitute(line,'\*\/.*$','*/)','')
            call setline(idx,line)
            call append(idx,prefix.redundant)
            let oneline = 1
        "e.g. star #( /*autoinstparam*/ 
        ") 
        else
            "delete contents after autoinstparam*/
            let line = substitute(line,'\*\/.*$','*/)','')
            call setline(idx,line)
            "still needed to get rid of ')' before inst_name
            let oneline = 0
        endif

        "multi-line
        if oneline == 0
            let idx = idx + 1
            while 1
                let line = getline(idx)
                "end of inst
                if line =~ a:inst_name
                    let redundant = matchstr(line,'^\s*\zs.*\ze'.a:inst_name)
                    let line = substitute(line,escape(redundant,'/*'),'','')
                    call setline(idx,line)
                    break
                "abnormal end
                elseif line =~ 'endmodule' || idx == line('$')
                    echohl ErrorMsg | echo "Error running KillAutoPara! Kill abnormally till the end!"| echohl None
                    break
                "middle
                else
                    "delete all contents in the middle
                    "call deletebufline('%',idx)
                    execute ':'.idx.'d'
                endif
            endwhile
        endif
    else
        echohl ErrorMsg | echo "Error running KillAutoPara! Kill line not match /*autoinstparam*/ !"| echohl None
    endif
    "cursor back
    call cursor(orig_idx,orig_col)
endfunction 
"}}}2

"AutoPara-Draw
"DrawPara 按格式输出例化parameter-parameter{{{2
"--------------------------------------------------
" Function: DrawPara
" Input: 
"   para_seqs : new inst para sequences for align
"   para_list : old inst para name list
"   chg_para_names : old parameter names that has been changed
"
" Description:
" e.g draw parameter sequences as format of para-para
"    0     1         2               3                4                    5     6
"   [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 
"   [port,1,'A', '16',0,'',0]
"   [port,2,'B', '4'd11',0,'',0]
"   [keep,3,'c0','c0',0,'    //comment line',0]
"   [port,4,'C', '16'h55',1,'',0]
"   [decl,5,'D', '10_0000',0,'',0]
"   [decl,6,'E', ''HEAD'',0,'',1]
"
"   module_name #(
"       /*autoinstparam*/
"       .A      (A              ),
"       .B      (B              ),
"       //comment line
"       .C      (C              ),
"       .D      (D              ),
"       .E      (E              ),
"   )
"   inst_name
"   (
"       ...
"   );
"
" Output:
"   line that's aligned
"   e.g
"       .parameter_name   (parameter_name       ),
"       .parameter_name   (parameter_name       )  //last_parameter
"---------------------------------------------------
function s:DrawPara(para_seqs,para_list,chg_para_names)
    let prefix = s:autopara_st_prefix.repeat(' ',4)

    let para_list  = copy(a:para_list)
    let chg_para_names = copy(a:chg_para_names)

    "guarantee spaces width{{{3
    let max_lbracket_len = 0
    let max_rbracket_len = 0
    for seq in sort(map(keys(a:para_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = a:para_seqs[seq]
        let p_name = value[2]
        let p_value = p_name
        "para that's changed will be keeped if config 
        if g:atv_autopara_keep_chg == 1
            if(has_key(chg_para_names,p_name))
                let p_value = chg_para_names[p_name]
            endif
        endif
        "prefix.'.'.p_name.name2bracket.'('.p_value.value2bracket.')'
        let max_lbracket_len = max([max_lbracket_len,len(prefix)+len('.')+len(p_name)+4,g:atv_autopara_name_pos])
        let max_rbracket_len = max([max_rbracket_len,max_lbracket_len+len('(')+len(p_value)+4,g:atv_autopara_sym_pos])
    endfor
    "}}}3

    "draw para{{{3
    let lines = []
    let last_para_flag = 0

    "para_list can be changed in function, therefore record if it's empty first
    if para_list == []
        let para_list_empty = 1
    else
        let para_list_empty = 0
    endif

    for seq in sort(map(keys(a:para_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = a:para_seqs[seq]
        let type = value[0]
        let line = value[5]
        "add single comment/ifdef line {{{4
        if type == 'keep' 
            if line =~ '^\s*\/\/'
                if g:atv_autopara_incl_cmnt == 1
                    let line = prefix.substitute(line,'^\s*','','')
                    call add(lines,line)
                else
                    "ignore comment line when not config
                endif
            elseif line =~ '^\s*\`\(if\|elsif\|else\|endif\)'
                if g:atv_autopara_incl_ifdef == 1
                    let line = prefix.substitute(line,'^\s*','','')
                    call add(lines,line)
                else
                    "ignore ifdef line when not config
                endif
            endif
        "}}}4
        "add parameter line{{{4
        else
            "Format parameter sequences
            "    0     1         2               3                4                    5     6
            "   [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 

            "p_name
            let p_name = value[2]
            "p_value
            let p_value = p_name

            "para that's changed will be keeped if config 
            if g:atv_autopara_keep_chg == 1
                if(has_key(chg_para_names,p_name))
                    let p_value = chg_para_names[p_name]
                endif
            endif

            "name2bracket
            let name2bracket = repeat(' ',max_lbracket_len-len(prefix)-len(p_name)-len('.'))

            "value2bracket
            "don't align tail if config
            if g:atv_autopara_tail_nalign == 1
                let value2bracket = ''
            else
                let value2bracket = repeat(' ',max_rbracket_len-max_lbracket_len-len('(')-len(p_value))
            endif

            "comma
            if g:atv_autopara_only_port == 0   "use all parameter
                let last_para = value[6]
            else                "use only port parameter
                let last_para = value[4]
            endif
            if last_para == 1
                let comma = ' '         "space
                let last_para_flag = 1  "special case: last parameter has been put in keep_io_list, there exist no last_para
            else
                let comma = ','      "comma exists
            endif

            "type
            let type = value[0]

            "Draw para by config
            "Only draw port or draw all
            if (g:atv_autopara_only_port == 1 && type == 'port') || (g:atv_autopara_only_port == 0)
                "empty list, default
                if para_list_empty == 1
                    let line = prefix.'.'.p_name.name2bracket.'('.p_value.value2bracket.')'.comma
                "update list,draw para by config
                else
                    let line = prefix.'.'.p_name.name2bracket.'('.p_value.value2bracket.')'.comma
                    "process //INST_NEW
                    let para_idx = index(para_list,p_name) 
                    "name not exist in old para_list, add //INST_NEW
                    if para_idx == -1
                        if g:atv_autopara_para_new == 1
                            let line = line . ' // PARA_NEW'
                        else
                            let line = line
                        endif
                    "name already exist in old para_list,cover
                    else
                        let line = line
                        call remove(para_list,para_idx)
                    endif
                endif

                call add(lines,line)

                "in case special case happen(last parameter has been put in keep_io_list, there exist no last_para)
                "same time last line is not a parameter type, must record last_para index here
                let self_last_para_idx = index(lines,line) 

            endif
        endif
    "}}}4
    endfor

    "special case: last parameter has been put in keep_para_list, there exist no last_para
    if last_para_flag == 0
        "set last item as last_para
        let lines[self_last_para_idx] = substitute(lines[self_last_para_idx],',',' ','') 
    endif

    if para_list == []
    "remain port in para_list
    else
        if g:atv_autopara_para_del == 1
            for p_name in para_list
                let line = prefix.'//PARA_DEL: Parameter '.p_name.' has been deleted.'
                call add(lines,line)
            endfor
        endif
    endif
    "}}}3

    if lines == []
        echohl ErrorMsg | echo "Error para_seqs input for function DrawPara! para_seqs has no parameter definition!" | echohl None
    endif

    return lines

endfunction
"}}}2

"DrawParaValue 按格式输出例化parameter-value{{{2
"--------------------------------------------------
" Function: DrawParaValue
" Input: 
"   para_seqs : new inst para sequences for align
"   para_list : old inst para name list
"
" Description:
" e.g draw parameter sequences as format of para-value
"    0     1         2               3                4                    5     6
"   [type, sequence, parameter_name, parameter_value, last_port_parameter, line, last_decl_parameter] 
"   [port,1,'A', '16',0,'',0]
"   [port,2,'B', '4'd11',0,'',0]
"   [keep,3,'c0','c0',0,'    //comment line',0]
"   [port,4,'C', '16'h55',1,'',0]
"   [decl,5,'D', '10_0000',0,'',0]
"   [decl,6,'E', ''HEAD'',0,'',1]
"
"   module_name #(
"       /*autoinstparam*/
"       .A      (16             ),
"       .B      (4'd11          ),
"       .C      (16'h55         ),
"       .D      (10_0000        ),
"       .E      ('HEAD'         ),
"   )
"   inst_name
"   (
"       ...
"   );
"
" Output:
"   line that's aligned
"   e.g
"       .parameter_name   (parameter_value      ),
"       .parameter_name   (parameter_value      )  //last_parameter
"---------------------------------------------------
function s:DrawParaValue(para_seqs,para_list)
    let prefix = s:autopara_st_prefix.repeat(' ',4)
    let para_list = copy(a:para_list)

    "guarantee spaces width{{{3
    let max_lbracket_len = 0
    let max_rbracket_len = 0
    for seq in sort(map(keys(a:para_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = a:para_seqs[seq]
        let p_name = value[2]
        let p_value = value[3]
        "prefix.'.'.p_name.name2bracket.'('.p_value.value2bracket.')'
        let max_lbracket_len = max([max_lbracket_len,len(prefix)+len('.')+len(p_name)+4,g:atv_autopara_name_pos])
        let max_rbracket_len = max([max_rbracket_len,max_lbracket_len+len('(')+len(p_value)+4,g:atv_autopara_sym_pos])
    endfor
    "}}}3

    "draw para{{{3
    let lines = []
    let last_para_flag = 0

    "para_list can be changed in function, therefore record if it's empty first
    if para_list == []
        let para_list_empty = 1
    else
        let para_list_empty = 0
    endif

    for seq in sort(map(keys(a:para_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
        let value = a:para_seqs[seq]
        let type = value[0]
        "ignore single comment/ifdef line{{{4
        if type == 'keep' 
        "}}}4
        "add parameter line{{{4
        else
            "Format parameter sequences
            "    0     1         2               3                4               5
            "   [type, sequence, parameter_name, parameter_value, last_parameter, line] 

            "p_name
            let p_name = value[2]
            "p_value
            let p_value = value[3]

            "name2bracket
            let name2bracket = repeat(' ',max_lbracket_len-len(prefix)-len(p_name)-len('.'))

            "value2bracket
            "don't align tail if config
            if g:atv_autopara_tail_nalign == 1
                let value2bracket = ''
            else
                let value2bracket = repeat(' ',max_rbracket_len-max_lbracket_len-len('(')-len(p_value))
            endif

            "comma
            if g:atv_autopara_only_port == 0    "use all parameter
                let last_para = value[6]
            else                                "use only port parameter
                let last_para = value[4]
            endif

            if last_para == 1
                let comma = ' '         "space
                let last_para_flag = 1  "special case: last parameter has been put in keep_io_list, there exist no last_para
            else
                let comma = ','      "comma exists
            endif

            "type
            let type = value[0]

            "Draw para by config
            "Only draw port or draw all
            if (g:atv_autopara_only_port == 1 && type == 'port') || (g:atv_autopara_only_port == 0)
                "empty list, default
                if para_list_empty == 1
                    let line = prefix.'.'.p_name.name2bracket.'('.p_value.value2bracket.')'.comma
                "update list,draw para by config
                else
                    let line = prefix.'.'.p_name.name2bracket.'('.p_value.value2bracket.')'.comma
                    "process //INST_NEW
                    let para_idx = index(para_list,p_name) 
                    "name not exist in old para_list, add //INST_NEW
                    if para_idx == -1
                        if g:atv_autopara_para_new == 1
                            let line = line . ' // PARA_NEW'
                        else
                            let line = line
                        endif
                    "name already exist in old para_list,cover
                    else
                        let line = line
                        call remove(para_list,para_idx)
                    endif
                endif

                call add(lines,line)

                "in case special case happen(last parameter has been put in keep_io_list, there exist no last_para)
                "same time last line is not a parameter type, must record last_para index here
                let self_last_para_idx = index(lines,line) 

            endif
        endif
    "}}}4
    endfor

    "special case: last parameter has been put in keep_para_list, there exist no last_para
    if last_para_flag == 0
        "set last item as last_para
        let lines[self_last_para_idx] = substitute(lines[self_last_para_idx],',',' ','') 
    endif

    if para_list == []
    "remain port in para_list
    else
        if g:atv_autopara_para_del == 1
            for p_name in para_list
                let line = prefix.'//PARA_DEL: Parameter '.p_name.' has been deleted.'
                call add(lines,line)
            endfor
        endif
    endif
    "}}}3

    if lines == []
        echohl ErrorMsg | echo "Error para_seqs input for function DrawPara! para_seqs has no parameter definition!" | echohl None
    endif

    return lines

endfunction
"}}}2

"}}}1


endif
"-----------------------------------------------------------------------------
" Vim Plugin for Verilog Code Automactic Generation 
" Author:         HonkW
" Website:        https://honk.wang
" Last Modified:  2023/07/16 17:46
" File:           crossdir.vim
" Note:           search cross directory by tags/filelist/verilog-library
"------------------------------------------------------------------------------

"Sanity checks 启动判断{{{1
if !exists("g:loaded_automatic_verilog_crossdir")
let g:loaded_automatic_verilog_crossdir = 1

"}}}1

"{{{1 debug注释行
let s:skip_cmt_debug = 0
"}}}1

"Record update 记录脚本更新
autocmd BufWrite crossdir.vim call s:crossdir_UpdateVimscriptLastModifyTime()
function s:crossdir_UpdateVimscriptLastModifyTime()
    let line = getline(5)
    if line =~ '\" Last Modified'
        call setline(5,"\" Last Modified:  " . strftime("%Y/%m/%d %H:%M"))
    endif
endfunction
"}}}1

"Defaults 默认设置{{{1
let g:_ATV_CROSSDIR_DEFAULTS = {
            \'mode':            0,
            \'flist_browse':    1,
            \'flist_file':      '',
            \'tags_browse':     1,
            \'tags_file':       '',
            \}

for s:crossdir_key in keys(g:_ATV_CROSSDIR_DEFAULTS)
    if !exists('g:atv_crossdir_' . s:crossdir_key)
        let g:atv_crossdir_{s:crossdir_key} = copy(g:_ATV_CROSSDIR_DEFAULTS[s:crossdir_key])
    endif
endfor
"}}}1
            
"{{{1 AutoVerilog_GetModuleFileDirDic 主函数 获取模块名-文件名-文件夹位置关系
"--------------------------------------------------
" Function: AutoVerilog_GetModuleFileDirDic
" Input: 
"   mode 
"     0 : normal(automatic get)
"     1 : filelist 
"     2 : tags
" Description:
"   Get module-file-dir dictionary
" e.g
"   files  : file-dir dictionary(.v file)
"          e.g  ALU.v -> ./hdl/core
"   modules: module-file dictionary
"          e.g  ALU -> ALU.v
" Output:
"   [files,modules]
"---------------------------------------------------
function g:AutoVerilog_GetModuleFileDirDic()
    "normal
    if g:atv_crossdir_mode == 0
        "Get directory list by scaning line
        let [dirlist,rec,vlist,elist,flist,tlist] = s:GetVerilogLib()
        "Get file-dir dictionary from library
        let files = s:GetFileDirDicFromLib(dirlist,rec,vlist,elist)
        "Get module-file dictionary
        let modules = s:GetModuleFileDict(files)
    "by file list
    elseif g:atv_crossdir_mode == 1
        "Get file-dir dictionary from filelist
        let file = s:GetFileList()
        let files = s:GetFileDirDicFromFlist(file)
        "Get module-file dictionary
        let modules = s:GetModuleFileDict(files)
    "by tags
    elseif g:atv_crossdir_mode == 2
        "Get module-file-dir dictionary from tags
        let file = s:GetTags()
        let [files,modules] = s:GetModuleFileDirDicFromTags(file)
    else
        echohl ErrorMsg | echo "Error mode input for GetModuleFileDirDic"| echohl None
    endif

    return [files,modules]
endfunction
"}}}1

"{{{1 AutoVerilog_GetModuleFileDirDic Subfunction 子函数

"GetModuleFileDirDicFromTags 从Tags获取文件名-文件夹-模块名关系{{{2
"--------------------------------------------------
" Function : GetModuleFileDirDicFromTags
" Input: 
"   file : tags file with absolute directory
" Description:
"   get file-dir dictionary from filelist
"   tags e.g.
"   ALU    ../src/aaa/bbb/ccc/ALU.v    /^module ALU($/;"    m
" Output:
"   files  : file-dir dictionary(.v file)
"   modules: module-file dictionary
"---------------------------------------------------
function s:GetModuleFileDirDicFromTags(file)
    let files = {}
    let modules = {}
    "read tags file
    let tags_dir = fnamemodify(a:file,':p:h')
    let lines = readfile(a:file)
    for line in lines
        if line =~ '^\w\+\t'
            let module = matchstr(line,'^\zs\w\+\ze\t')
            let line = substitute(line,'^\w\+\t','','')
            let file = substitute(line,'\(^\S\+\)\(.*$\)','\=submatch(1)','')
            if filereadable(tags_dir.'/'.file)
                let vfile = tags_dir.'/'.file
                let vfile = expand(vfile)
                let vfile = fnamemodify(vfile,':p')
                let dir = fnamemodify(vfile,':p:h')
                let file = fnamemodify(vfile,':p:t')
                call extend(files,{file : dir})
                call extend(modules,{module : file})
            else
                echohl ErrorMsg | echo "No file ".file." exist!"| echohl None
            endif
        endif
    endfor
    return [files,modules]
endfunction
"}}}2

"GetFileDirDicFromFlist 从File List获取文件名-文件夹关系{{{2
"--------------------------------------------------
" Function : GetFileDirDicFromFlist
" Input: 
"   file : filelist file with absolute directory
" Description:
"   get file-dir dictionary from filelist
"   flist e.g.
"       -f filelist
"       -v lib_file
"       -y lib_dir
"       +libext+lib_ext
"       +incdir+lib_dir
"       ../rtl/test.v
" Output:
"   files  : file-dir dictionary(.v file)
"          e.g  ALU.v -> ./hdl/core
"---------------------------------------------------
function s:GetFileDirDicFromFlist(file)
    let files = {}
    "get from filelist, no recursive
    let dirlist =[]
    let flist = []
    let vlist = []
    let elist = []
    let rec = 0
    "read filelist file
    let flist_dir = fnamemodify(a:file,':p:h')
    let lines = readfile(a:file)
    for line in lines
        "skip comment
        if line =~ '^\s*\/\/'
            continue
        endif
        let matchflags = '\('.   '-f'           . '\|' .
                                \'-v'           . '\|' .
                                \'-y'           . '\|' .
                                \'+libext+'     . '\|' .
                                \'+incdir+'     . '\)'
        let flag_list = split(line,matchflags.'\(\s*[^ \-+]\+\)\{1,\}\zs')
        for flag in flag_list
            if flag =~ '^\s*-f'
                let ffile = substitute(flag,'-f','','g')
                call substitute(ffile,'\zs\S\+\ze','\=add(flist,submatch(0))','g')
                for file in flist
                    if file =~ '^\s*\.'                 "dir start with ./ or ../
                        let file = flist_dir.'/'.file
                    elseif file =~ '^\s*\S\+\/'         "dir start wich $DESIGN_ROOT/.../
                        let file = file
                    else                                "dir start with test.v
                        let file = flist_dir.'/'.file
                    endif
                    let file = expand(file)
                    let file = fnamemodify(file,':p')
                    let subfiles = s:GetFileDirDicFromFlist(file)
                    call extend (files,subfiles)
                endfor
            elseif flag =~ '^\s*-y'
                let ydir = substitute(flag,'-y','','g')
                call substitute(ydir,'\zs\S\+\ze','\=add(dirlist,submatch(0))','g')
            elseif flag =~ '^\s*+incdir+'
                let incdir = substitute(flag,'+incdir+','','g')
                call substitute(incdir,'\zs\S\+\ze','\=add(dirlist,submatch(0))','g')
            elseif flag =~ '^\s*-v'
                let vfile = substitute(flag,'-v','','g')
                call substitute(vfile,'\zs\S\+\ze','\=add(vlist,submatch(0))','g')
            elseif flag =~ '^\s*+libext+'
                let ext = substitute(flag,'+libext+','','g')
                call substitute(ext,'\zs\S\+\ze','\=add(elist,submatch(0))','g')
            elseif flag != ''
                "remove space from the head&tail
                let flag = substitute(flag,'\s*$','','g')
                let file = substitute(flag,'^\s*','','g')
                if file =~ '^\s*\.'                 "dir start with ./ or ../
                    let file = flist_dir.'/'.file
                elseif file =~ '^\s*\S\+\/'         "dir start wich $DESIGN_ROOT/.../
                    let file = file
                else                                "dir start with test.v
                    let file = flist_dir.'/'.file
                endif
                let vfile = file
                let vfile = expand(vfile)
                if filereadable(vfile)
                    let vfile = fnamemodify(vfile,':p')
                    let dir = fnamemodify(vfile,':p:h')
                    let file = fnamemodify(vfile,':p:t')
                    call extend (files,{file : dir})
                else
                    echohl ErrorMsg | echo "No file ".vfile." exist!"| echohl None
                endif
            endif
        endfor
    endfor

    "filter duplicate
    if exists('*uniq')
        call uniq(dirlist)
        call uniq(vlist)
        call uniq(elist)
    endif

    "expand directories{{{3
    "default current directory
    if dirlist == [] 
        let dirlist = ["."]
    endif
    let exp_dirlist = []
    for dir in dirlist
        let [dir,exp_dir] = s:GetExpandDir(dir)
        call add(exp_dirlist,exp_dir)
        "record expand dir dictionary as g:atv_crossdir_dirs
        call extend(g:atv_crossdir_dirs,{exp_dir : dir})
    endfor
    let dirlist = exp_dirlist
    "}}}3

    "expand verilog list{{{3
    let exp_vlist = []
    for file in vlist
        let file = expand(file)
        let file = fnamemodify(file,':p')
        call add(exp_vlist,file)
    endfor
    let vlist = exp_vlist
    "}}}3

    "find file from vlist
    for vfile in vlist
        let exp_vfile = expand(vfile)                           "incase $VIM/test.v
        let exp_vfile = fnamemodify(expand(exp_vfile),':p')
        if filereadable(exp_vfile)
            let file = fnamemodify(vfile,':p:t')                "get file name test.v
            let dir = substitute(vfile,escape(file,'.'),'','')  "dir keep $VIM
            let [dir,exp_dir] = s:GetExpandDir(dir)
            "record expand dir dictionary as g:atv_crossdir_dirs
            call extend(g:atv_crossdir_dirs,{exp_dir : dir})
            "find file
            call extend (files,{file : exp_dir})
        else
            echohl ErrorMsg | echo "No file ".vfile." exist!"| echohl None
        endif
    endfor

    "find file from dirlist(recursively)
    for dir in dirlist
        let files = s:GetFileDirDicFromLibRec(dir,0,files,elist)
    endfor
    return files
endfunction
"}}}2

"GetFileDirDicFromLib 从Verilog Library获取文件名-文件夹关系{{{2
"--------------------------------------------------
" Function : GetFileDirDicFromLib
" Input: 
"   dirlist: directory list
"   rec: recursively
"   vlist : verilog file list
"   elist : extension list
" Description:
"   get file-dir dictionary from dirlist
" Output:
"   files  : file-dir dictionary(.v file)
"          e.g  ALU.v -> ./hdl/core
"---------------------------------------------------
function s:GetFileDirDicFromLib(dirlist,rec,vlist,elist)
    let files = {}
    "find file from vlist
    for vfile in a:vlist
        let exp_vfile = expand(vfile)                           "incase $VIM/test.v
        let exp_vfile = fnamemodify(expand(exp_vfile),':p')
        if filereadable(exp_vfile)
            let file = fnamemodify(vfile,':p:t')                "get file name test.v
            let dir = substitute(vfile,escape(file,'.'),'','')  "dir keep $VIM
            let [dir,exp_dir] = s:GetExpandDir(dir)
            "record expand dir dictionary as g:atv_crossdir_dirs
            call extend(g:atv_crossdir_dirs,{exp_dir : dir})
            "find file
            call extend (files,{file : exp_dir})
        else
            echohl ErrorMsg | echo "No file ".vfile." exist!"| echohl None
        endif
    endfor
    "find file from dirlist(recursively)
    for dir in a:dirlist
        let files = s:GetFileDirDicFromLibRec(dir,a:rec,files,a:elist)
    endfor
    return files
endfunction

"--------------------------------------------------
" Function: GetFileDirDicFromLibRec
" Input: 
"   dir : directory
"   rec : recursive
"   files : dictionary to store
"   elist : extension list
" Description:
"   rec = 1, recursively get inst-file dictionary (.v or .sv file) 
"   rec = 0, normally get inst-file dictionary (.v or .sv file)
" Output:
"   files : files-directory dictionary(.v or .sv file)
"---------------------------------------------------
function s:GetFileDirDicFromLibRec(dir,rec,files,elist)
    "let filelist = readdir(a:dir,{n -> n =~ '.v$\|.sv$'})
    if v:version >= 704
        let filedirlist = glob(a:dir.'/'.'*',0,1)
    else
        let filedirlist = split(glob(a:dir.'/'.'*',0))
    endif

    let idx = 0
    while idx <len(filedirlist)
        let file = fnamemodify(filedirlist[idx],':t')
        let filedirlist[idx] = file
        let idx = idx + 1
    endwhile

    "filter file with extesion .v/.sv/other specify extension
    let filter_str = 'v:val =~ ' . ' ''\.v$'' ' 
               \. '|| v:val =~ ' . ' ''\.sv$'' '
    for ext in a:elist
        let filter_str  = filter_str . '|| v:val =~ ' . ' ''\' . ext . '$'' ' 
    endfor
    let filelist = filter(copy(filedirlist),filter_str)

    for file in filelist
        if has_key(a:files,file)
            "echohl ErrorMsg | echo "Same file ".file." exist in both ".a:dir." and ".a:files[file]."! Only use one as directory"| echohl None
        else
            call extend (a:files,{file : a:dir})
        endif
    endfor

    if a:rec
        "for item in readdir(a:dir)
        for item in filedirlist
            if isdirectory(a:dir.'/'.item)
                call s:GetFileDirDicFromLibRec(a:dir.'/'.item,1,a:files,a:elist)
            endif
        endfor
    endif
    return a:files

endfunction
"}}}2

"{{{2 GetFileList 获取filelist
"--------------------------------------------------
" Function: GetFileList
" Input: 
"   1.browse 
"     browse filelist file
"   2.
"     global variable g:atv_crossdir_flist_file 
"   3.
"     Lines look like: 
"     verilog-library-flags:("-f filename")
"   4.
"     ./filelist.f ./file_list.f or other .f file
" Description:
" e.g
"   verilog-library-flags:("-f ./filelist.f")
" Output:
"   filelist
"   e.g. ./filelist.f
"---------------------------------------------------
let s:flist_browse_file = ''
let s:flist_selected_file = ''
function s:GetFileList()
    let file = ''

    "already browse once, don't re-browse again
    if s:flist_browse_file != ''
        let file = s:flist_browse_file
    endif

    "find filelist by browse
    if file == '' && g:atv_crossdir_flist_browse == 1 
        if has("browse")
            let file = browse(0,'Select Your Filelist','./','')
            if file !~ '.f$'
                echo 'file "'.file.'" not ended with .f, might not be a filelist, please notice'
            endif
            let s:flist_browse_file= file
        else
            echohl ErrorMsg | echo "Vim has no support for GUI browse!!! Please close g:atv_crossdir_flist_browse" | echohl None
        endif
    endif

    "find filelist by global variable
    if file == '' && g:atv_crossdir_flist_file != ''
        let file = g:atv_crossdir_flist_file
    endif

    "find filelist by verilog-lib
    let [dirlist,rec,vlist,elist,flist,tlist] = s:GetVerilogLib()
    if file == '' && flist != []
        let file = flist[0]
    endif

    "find filelist by filelist.f file_list.f or last .f file
    if file == ''
        let filelist = filter(copy(glob('./'.'*',0,1)),'v:val =~ "\\.f$"')
        for file in filelist
            if file =~ 'filelist'
                break
            elseif file =~ 'file_list'
                break
            endif
        endfor
    endif

    if file == '' 
        echohl ErrorMsg | echo "Please select at least one filelist file!!!" | echohl None
    else
        let file = expand(file)
        let file = fnamemodify(file,':p')
        "don't echo filelist again unless it's changed
        if file != s:flist_selected_file 
            echo 'file "'.file.'" selected as filelist'
            let s:flist_selected_file = file
        endif
    endif

    return file

endfunction
"}}}2

"{{{2 GetTags 获取tags
"--------------------------------------------------
" Function: GetTags
" Input: 
"   1.browse 
"     browse tag file
"   2.
"     global variable g:atv_crossdir_tags_file
"   3.
"     Lines look like: 
"     verilog-library-flags:("-t filename")
"   4.
"     tags file
" Description:
" e.g
"   verilog-library-flags:("-t filename")
" Output:
"   tags 
"   e.g. ./tags
"---------------------------------------------------
let s:tags_browse_file = ''
let s:tags_selected_file = ''
function s:GetTags()
    let file = ''

    "already browse once, don't re-browse again
    if s:tags_browse_file != ''
        let file = s:tags_browse_file
    endif

    "find tags by browse
    if file == '' && g:atv_crossdir_tags_browse == 1 
        if has("browse")
            let file = browse(0,'Select Your Tags','./','')
            if file !~ 'tag'
                echo 'file "'.file.'" not match tag, might not be a tag, please notice'
            endif
            let s:tags_browse_file = file
        else
            echohl ErrorMsg | echo "Your vim has no support for GUI browse!!! Please close g:atv_crossdir_tags_browse" | echohl None
        endif
    endif

    "find tags by global variable
    if file == '' && g:atv_crossdir_tags_file != ''
        let file = g:atv_crossdir_tags_file
    endif

    "find tags by verilog-lib
    let [dirlist,rec,vlist,elist,flist,tlist] = s:GetVerilogLib()
    if file == '' && tlist !=[]
        let file = tlist[0]
    endif

    "find tags by ./tags 
    if file == ''
        let taglist = filter(copy(glob('./'.'*',0,1)),'v:val =~ "tag"')
        if taglist != []
            let file = taglist[0]
        endif
    endif

    if file == '' 
        echohl ErrorMsg | echo "Please select at least one tags file!!!" | echohl None
    else
        let file = expand(file)
        let file = fnamemodify(file,':p')
        "don't echo tags again unless it's changed
        if file != s:tags_selected_file 
            echo 'file "'.file.'" selected as tags'
            let s:tags_selected_file = file
        endif
        "automatic set tag file for user
        execute "set tags=".file
    endif

    return file

endfunction
"}}}2

"GetModuleFileDict 获取模块名和文件名关系{{{2
"--------------------------------------------------
" Function : GetModuleFileDict
" Input: 
"   files: file-dir dictionary
"          e.g  ALU.v -> ./hdl/core
" Description:
"   get module-file dictionary from file-dir dictionary
" Output:
"   modules: module-file dictionary
"          e.g  ALU -> ALU.v
"---------------------------------------------------
function s:GetModuleFileDict(files)
    let modules = {}
    for file in keys(a:files)
        let dir = a:files[file]
        "find module in ./hdl/core/ALU.v
        let lines = readfile(dir.'/'.file)  
        let module = ''
        let module_flag = 0
        let find_module = 0
        for line in lines
            if line =~ '^\s*module\s*\w\+'
                let module = matchstr(line,'^\s*module\s*\zs\w\+')
                let find_module = 1
            elseif line =~ '^\s*module\s*$'
                let module_flag = 1
                continue
            elseif module_flag == 1
                if line =~ '^\s*$' || line =~ '^\s*\/\/'
                    continue
                elseif line =~ '^\s*\w\+'
                    let module = matchstr(line,'^\s*\zs\w\+') 
                    let find_module = 1
                    let module_flag = 0
                else
                    let find_module = 0
                endif
            endif
            if find_module == 1
                let find_module = 0
                if module == ''
                    call extend(modules,{'NULL' : file})
                else
                    call extend(modules,{module : file})
                endif
            endif
        endfor
    endfor
    return modules
endfunction
"}}}2

"{{{2 GetVerilogLib 获取verilog文件搜索位置
"--------------------------------------------------
" Function: GetVerilogLib
" Input: 
"   Lines look like: 
"   verilog-library-directories:()
"   verilog-library-directories-recursive:0
"   verilog-library-flags:()
" Description:
" e.g
"   ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
"   | Style                                                                  | Function                     |
"   ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
"   | verilog-library-directories:("test" ".")                               | add the directory test & .   |
"   +------------------------------------------------------------------------+------------------------------+
"   | verilog-library-directories-recursive:1                                | directory search recursive   |
"   +------------------------------------------------------------------------+------------------------------+
"   | verilog-library-files:("/some/path/technology.v" "/some/path/tech2.v") | add the two files            |
"   +------------------------------------------------------------------------+------------------------------+
"   | verilog-library-flags:("-y dir -y dir2")                               | add the directory dir & dir2 |
"   +------------------------------------------------------------------------+------------------------------+
"   | verilog-library-flags:("+incdir+dir3")                                 | add the directory dir3       |
"   +------------------------------------------------------------------------+------------------------------+
"   | verilog-library-flags:("-Idir4")                                       | add the directory dir4       |
"   +------------------------------------------------------------------------+------------------------------+
"   | verilog-library-flags:("+libext+.v .sv")                               | add the extension .v         |
"   +------------------------------------------------------------------------+------------------------------+
"   | verilog-library-flags:("-v filename")                                  | add file of filename         |
"   +------------------------------------------------------------------------+------------------------------+
"   |                                                                        |                              |
"   +------------------------------------------------------------------------+------------------------------+
"   | verilog-library-flags:("-f filename")                                  | add filelist of filename     |
"   +------------------------------------------------------------------------+------------------------------+
"   | verilog-library-flags:("-t filename")                                  | add tag of filename          |
"   +------------------------------------------------------------------------+------------------------------+
"
" Output:
"   Parameter for verilog library
" e.g.
"   1.name:dir 
"     dirlist and recursive flag
"       dirlist = ['test','.','dir','dir2','dir3','dir4']
"       rec = 1
"   2.name:file
"     vlist
"       vlist = ['/some/path/technology.v','/some/path/tech2.v']
"   3.name:ext
"     extension for file
"       elist = ['.v','.sv']
"   4.name:flist
"     filelist to get verilog file
"       flist = ['../filelist/ctags_filelist.f']
"   5.name:tlist
"     taglist to get verilog file
"       tlist = ['../filelist/tags']
"---------------------------------------------------
function s:GetVerilogLib()
    "dir
    let dirlist = [] 
    let rec = 1
    let g:atv_crossdir_dirs = {} "record {F:/vim -> $VIM}
    let vlist = [] 
    let elist = []
    let flist = []
    let tlist = []
    let qlist = []               "quote list for //verilog-library-files

    "Get library
    let lines = getline(1,line('$'))
    for line in lines
        "verilog-library-directories
        if line =~ 'verilog-library-directories\s*:\s*(.*)'
            let dir = matchstr(line,'verilog-library-directories\s*:\s*(\zs.*\ze)')
            call substitute(dir,'"\zs\S*\ze"','\=add(dirlist,submatch(0))','g')
        endif

        "verilog-library-directories-recursive
        if line =~ 'verilog-library-directories-recursive\s*:'
            let rec = matchstr(line,'verilog-library-directories-recursive\s*:\s*\zs\d\ze\s*$')
            if rec != '0' && rec != '1'
                echohl ErrorMsg | echo "Error input for verilog-library-directories-recursive = ".rec| echohl None
            endif
        endif

        "verilog-library-files
        if line =~ 'verilog-library-files\s*:\s*(.*)'
            "//verilog-library-files:("./test.v" "./test2.v ./aaa/test1.v")
            let file = matchstr(line,'verilog-library-files\s*:\s*(\zs.*\ze)')
            let qlist = []
            call substitute(file,'"\zs.\{-}\ze"','\=add(qlist,submatch(0))','g')
            for lib in qlist
                call substitute(lib,'\zs\S\+\ze','\=add(vlist,submatch(0))','g')
            endfor
        endif
        
        "verilog-library-flags
        if line =~ 'verilog-library-flags\s*:\s*(.*)'
            let quote = matchstr(line,'verilog-library-flags\s*:\s*("\zs.*\ze")')
            let matchflags = '\('.   '-y'           . '\|' .
                                    \'+incdir+'     . '\|' .
                                    \'-I'           . '\|' .
                                    \'-v'           . '\|' .
                                    \'+libext+'     . '\|' .
                                    \'-f'           . '\|' .
                                    \'-t'           . '\)'
            let flag_list = split(quote,matchflags.'\(\s*[^ \-+]\+\)\{1,\}\zs')
            for flag in flag_list
                if flag =~ '^\s*-y'
                    let ydir = substitute(flag,'-y','','g')
                    call substitute(ydir,'\zs\S\+\ze','\=add(dirlist,submatch(0))','g')
                elseif flag =~ '^\s*+incdir+'
                    let incdir = substitute(flag,'+incdir+','','g')
                    call substitute(incdir,'\zs\S\+\ze','\=add(dirlist,submatch(0))','g')
                elseif flag =~ '^\s*-I'
                    let idir = substitute(flag,'-I','','g')
                    call substitute(idir,'\zs\S\+\ze','\=add(dirlist,submatch(0))','g')
                elseif flag =~ '^\s*-v'
                    let vfile = substitute(flag,'-v','','g')
                    call substitute(vfile,'\zs\S\+\ze','\=add(vlist,submatch(0))','g')
                elseif flag =~ '^\s*+libext+'
                    let ext = substitute(flag,'+libext+','','g')
                    call substitute(ext,'\zs\S\+\ze','\=add(elist,submatch(0))','g')
                elseif flag =~ '^\s*-f'
                    let file = substitute(flag,'-f','','g')
                    call substitute(file,'\zs\S\+\ze','\=add(flist,submatch(0))','g')
                elseif flag =~ '^\s*-t'
                    let file = substitute(flag,'-t','','g')
                    call substitute(file,'\zs\S\+\ze','\=add(tlist,submatch(0))','g')
                endif
            endfor
        endif
    endfor

    "filter duplicate
    if exists('*uniq')
        call uniq(dirlist)
        call uniq(vlist)
        call uniq(elist)
        call uniq(flist)
        call uniq(tlist)
    endif

    "expand directories{{{3
    "default current directory
    if dirlist == [] 
        let dirlist = ["."]
    endif
    "expand directory
    let exp_dirlist = []
    for dir in dirlist
        let [dir,exp_dir] = s:GetExpandDir(dir)
        call add(exp_dirlist,exp_dir)
        "record expand dir dictionary as g:atv_crossdir_dirs
        call extend(g:atv_crossdir_dirs,{exp_dir : dir})
    endfor
    let dirlist = exp_dirlist
    "}}}3

    "expand filelist{{{3
    let exp_flist = []
    for file in flist
        let file = expand(file)
        let file = fnamemodify(file,':p')
        call add(exp_flist,file)
    endfor
    let flist = exp_flist
    "}}}3

    "expand taglist{{{3
    let exp_tlist = []
    for file in tlist
        let file = expand(file)
        let file = fnamemodify(file,':p')
        call add(exp_tlist,file)
    endfor
    let tlist = exp_tlist
    "}}}3
    
    return [dirlist,str2nr(rec),vlist,elist,flist,tlist]

endfunction
"}}}2

"{{{2 GetExpandDir 获取展开的路径
"--------------------------------------------------
" Function : GetExpandDir
" Input: 
"   directory : directory to be expanded
" Description:
"   get directory & expanded directory
" Output:
"   e.g.
"       input : $VIM/test/
"       output: 
"           dir : $VIM/test
"           expanded dir : F:/vim/test
"---------------------------------------------------
function s:GetExpandDir(dir)
    "delete last /(linux) or \(windows) (e.g. F:/Vim/ -> F:/Vim)
    let dir = substitute(a:dir,'\(\/$\)\|\(\\$\)','','')
    "expand directories in SYSTEM VARIABLE (e.g. $VIM -> F:/Vim)
    let exp_dir = expand(dir)
    "expand directories to full path(e.g. ./ -> /usr/share/vim/vim74 )
    let exp_dir = substitute(fnamemodify(exp_dir,':p'),'\/$','','')
    "delete last /(linux) or \(windows) (e.g. F:/Vim/ -> F:/Vim)
    let exp_dir = substitute(exp_dir,'\(\/$\)\|\(\\$\)','','')
    return [dir,exp_dir]
endfunction
"}}}2

"}}}1

"AutoVerilog_SkipCommentLine 跳过注释行{{{1
"--------------------------------------------------
" Function: AutoVerilog_SkipCommentLine
" Input: 
"   mode : mode for search up/down
"          0 -> search down
"          1 -> search up
"          2 -> search down, but ignore //......
"          3 -> search up, but ignore //......
"   idx  : start line index of searching
"   lines: content of lines for searching 
" Description:
"   Skip comment line of 
"       1. //..........
"       2. /*......
"            ......
"            ......*/
"       3. ignore comment line of /*....*/
"          since it might be /*autoinst*/
" Output:
"   next line index that's not a comment line
"---------------------------------------------------
function g:AutoVerilog_SkipCommentLine(mode,idx,lines)
    let comment_pair = 0
    if a:mode == 0
        let start_pattern = '^\s*/\*'
        let start_symbol = '\*/'
        let end_pattern = '\*/\s*$'
        let end_symbol = '/\*'
        let single_pattern = '^\s*\/\/'
        let end = len(a:lines)
        let stride = 1
    elseif a:mode == 1
        let start_pattern = '\*/\s*$'
        let start_symbol = '/\*'
        let end_pattern = '^\s*/\*'
        let end_symbol = '\*/'
        let single_pattern = '^\s*\/\/'
        let end = 1
        let stride = -1
    elseif a:mode == 2
        let start_pattern = '^\s*/\*'
        let start_symbol = '\*/'
        let end_pattern = '\*/\s*$'
        let end_symbol = '/\*'
        let single_pattern = 'HonkW is always is most handsome man!'
        let end = len(a:lines)
        let stride = 1
    elseif a:mode == 3
        let start_pattern = '\*/\s*$'
        let start_symbol = '/\*'
        let end_pattern = '^\s*/\*'
        let end_symbol = '\*/'
        let single_pattern = 'HonkW is always is most handsome man!'
        let end = 1
        let stride = -1
    else
        echohl ErrorMsg | echo "Error mode input for function SkipCommentLine! mode = ".a:mode| echohl None
    endif

    for idx in range(a:idx,end,stride)
        let line = a:lines[idx-1]
        "/* symbol at top of the line
        if line =~ start_pattern  && line !~ start_symbol
            let comment_pair = 1
            continue
        "*/ symbol at end of the line
        elseif line =~ end_pattern && line !~ end_symbol
            let comment_pair = 0
            continue
        elseif comment_pair == 1        "comment pair /* ... */
            continue
        elseif line =~ single_pattern   "comment line //
            continue
        else                            "not comment, return
            return idx
        endif
    endfor

    if s:skip_cmt_debug == 1
        echohl ErrorMsg | echo "Possibly last line is a comment line"| echohl None
        return -1
    else
        return idx
    endif

endfunction
"}}}1

"AutoVerilog_Sort 排序兼容vim7.4{{{1

"SortNaturalOrder sort函数Funcref（用于sort函数排序）{{{2
" Comparator function for natural ordering of numbers
function g:AutoVerilog_SortNaturalOrder(firstNr, secondNr)
  if a:firstNr < a:secondNr
    return -1
  elseif a:firstNr > a:secondNr
    return 1
  else 
    return 0
  endif
endfunction

if v:version > 704
    let g:atv_sort_funcref = 'n'
elseif v:version == 704
    if has("patch341") 
        let g:atv_sort_funcref = 'n'
    else
        let g:atv_sort_funcref = 'g:AutoVerilog_SortNaturalOrder'
    endif
elseif v:version == 703
    let g:atv_sort_funcref = 'g:AutoVerilog_SortNaturalOrder'
endif

"}}}2

"}}}1


endif
"-----------------------------------------------------------------------------
" Vim Plugin for Verilog Code Automactic Generation 
" Author:         HonkW
" Website:        https://honk.wang
" Last Modified:  2023/06/29 23:18
" File:           rtl.vim
" Note:           RtlTree function refactor from zhangguo's original script
"------------------------------------------------------------------------------

"Sanity checks 启动判断{{{1
if !exists("g:loaded_automatic_verilog_rtl")
let g:loaded_automatic_verilog_rtl = 1
"}}}1

" Verilog Type 定义Verilog变量类型{{{1

"Port 端口类型
let s:rtl_VlogTypePort =                  '\<input\>\|'
let s:rtl_VlogTypePort = s:rtl_VlogTypePort . '\<output\>\|'
let s:rtl_VlogTypePort = s:rtl_VlogTypePort . '\<inout\>'

"Data 数据类型
let s:rtl_VlogTypeData =                  '\<wire\>\|'
let s:rtl_VlogTypeData = s:rtl_VlogTypeData . '\<reg\>\|'
let s:rtl_VlogTypeData = s:rtl_VlogTypeData . '\<parameter\>\|'
let s:rtl_VlogTypeData = s:rtl_VlogTypeData . '\<localparam\>\|'
let s:rtl_VlogTypeData = s:rtl_VlogTypeData . '\<defparam\>\|'
let s:rtl_VlogTypeData = s:rtl_VlogTypeData . '\<genvar\>\|'
let s:rtl_VlogTypeData = s:rtl_VlogTypeData . '\<integer\>'

"Calculation 计算类型
let s:rtl_VlogTypeCalc =                  '\<assign\>\|'
let s:rtl_VlogTypeCalc = s:rtl_VlogTypeCalc . '\<always\>'

"Structure 结构类型
let s:rtl_VlogTypeStru =                  '\<module\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<endmodule\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<function\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<endfunction\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<task\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<endtask\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<generate\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<endgenerate\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<begin\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<end\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<case\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<casex\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<casez\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<endcase\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<default\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<for\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<if\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<define\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<ifdef\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<ifndef\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<elsif\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<else\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<endif\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<celldefine\>\|'
let s:rtl_VlogTypeStru = s:rtl_VlogTypeStru . '\<endcelldefine\>'

"Others 其他类型
let s:rtl_VlogTypeOthe =                  '\<posedge\>\|'
let s:rtl_VlogTypeOthe = s:rtl_VlogTypeOthe . '\<negedge\>\|'
let s:rtl_VlogTypeOthe = s:rtl_VlogTypeOthe . '\<timescale\>\|'
let s:rtl_VlogTypeOthe = s:rtl_VlogTypeOthe . '\<initial\>\|'
let s:rtl_VlogTypeOthe = s:rtl_VlogTypeOthe . '\<forever\>\|'
let s:rtl_VlogTypeOthe = s:rtl_VlogTypeOthe . '\<specify\>\|'
let s:rtl_VlogTypeOthe = s:rtl_VlogTypeOthe . '\<endspecify\>\|'
let s:rtl_VlogTypeOthe = s:rtl_VlogTypeOthe . '\<include\>\|'
let s:rtl_VlogTypeOthe = s:rtl_VlogTypeOthe . '\<or\>'

"() 括号包含
let s:rtl_VlogTypePre  = '\('
let s:rtl_VlogTypePost = '\)'
let s:rtl_VlogTypeConn = '\|'

let s:rtl_VlogTypePorts = s:rtl_VlogTypePre . s:rtl_VlogTypePort . s:rtl_VlogTypePost
let s:rtl_VlogTypeDatas = s:rtl_VlogTypePre . s:rtl_VlogTypeData . s:rtl_VlogTypePost
let s:rtl_VlogTypeCalcs = s:rtl_VlogTypePre . s:rtl_VlogTypeCalc . s:rtl_VlogTypePost
let s:rtl_VlogTypeStrus = s:rtl_VlogTypePre . s:rtl_VlogTypeStru . s:rtl_VlogTypePost
let s:rtl_VlogTypeOthes = s:rtl_VlogTypePre . s:rtl_VlogTypeOthe . s:rtl_VlogTypePost

"Keywords 关键词类型
let s:rtl_VlogKeyWords  = s:rtl_VlogTypePre . s:rtl_VlogTypePort . s:rtl_VlogTypeConn .  s:rtl_VlogTypeData . s:rtl_VlogTypeConn. s:rtl_VlogTypeCalc . s:rtl_VlogTypeConn. s:rtl_VlogTypeStru . s:rtl_VlogTypeConn. s:rtl_VlogTypeOthe . s:rtl_VlogTypePost

"Not Keywords 非关键词类型
let s:rtl_not_keywords_pattern = s:rtl_VlogKeyWords . '\@!\(\<\w\+\>\)'

"Rtl Config Rtl配置
let g:_ATV_RTL_DEFAULTS = {
            \'recursive':   0,
            \'refresh':     "r",
            \'quit':        "q",
            \'open':        "o",
            \'inst':        "i",
            \'split':       "s",
            \'fold':        "<CR>",
            \'pos':         0,
            \'ver':         "1.1"
            \}
for s:rtl_key in keys(g:_ATV_RTL_DEFAULTS)
    if !exists('g:atv_rtl_' . s:rtl_key)
        let g:atv_rtl_{s:rtl_key} = copy(g:_ATV_RTL_DEFAULTS[s:rtl_key])
    endif
endfor

command -nargs=? -complete=file RtlTree :call <SID>RtlTree(<f-args>)

"}}}1

"RtlTree Rtl树{{{1

"Rtl Tree Build
let s:oTreeNode = {}
let s:rtltree = {}
function s:oTreeNode.New() "{{{2
    let newTreeNode = copy(self)
    let newTreeNode.parent = "rtl"
    let newTreeNode.mname = "rtl"
    let newTreeNode.iname = "u_rtl"
    let newTreeNode.fname = ""
    let newTreeNode.idx = 1
    let newTreeNode.children = []
    let newTreeNode.unresolved = 0
    let newTreeNode.layer = -1
    let newTreeNode.fold = 1
    let newTreeNode.child_created = 0
    return newTreeNode
endfunction
"}}}2
function s:oTreeNode.CreateTree(level) "{{{2
    "add parent node
    call extend(s:rtltree,{self.iname : self})

    "none recursive create must have 2-level because 
    " '+' needed for children's child
    "e.g.
    "   ~ top
    "     + top_child
    if a:level == 2
        return
    endif

    "show progress
    redraw
    echo 'Building node '.(self.iname).'......'

    "create child node
    if self.CreateChildren() == []
        return
    elseif g:atv_rtl_recursive == 1
        "recursive creation
        for node in self.children
            call node.CreateTree(0)
        endfor
    else
        "none recursive creation
        for node in self.children
            call node.CreateTree(a:level+1)
        endfor
    endif
endfunction
function s:oTreeNode.CreateChildren() "{{{3
    "search file for unresolved
    if has_key(s:modules,self.mname)
        let file = s:modules[self.mname]
        let dir = s:files[file]
        let self.fname = dir.'/'.file
        let self.unresolved = 0
    else
        let self.fname = ""
        let self.unresolved = 1
    endif
    "search inst if resolved
    if self.unresolved == 0

        let module_seqs = s:GetModuleInst(readfile(self.fname),self.mname)
        if module_seqs == {}
            return []
        else
            let self.children = []
            for seq in sort(map(keys(module_seqs),'str2nr(v:val)'),g:atv_sort_funcref)
                let value = module_seqs[seq]
                let child_node = s:oTreeNode.New()
                let child_node.parent = self
                let child_node.mname = value[0]
                let child_node.iname = value[1]
                let child_node.idx = value[2]
                let child_node.layer = self.layer + 1
                call add(self.children,child_node)
            endfor
            return self.children
        endif
    else
        return []
    endif
endfunction
"}}}3
"}}}2
function s:oTreeNode.Expand() "{{{2
    let node = copy(self)
    "mark node as unfold
    let node.fold = 0
    call extend(s:rtltree,{node.iname : node})
    call append(".",node.Draw([]))
endfunction
function s:oTreeNode.Draw(lines) "{{{3
    for child in self.children
        "use tree node while child node list does'nt have fname & unresolved
        let node = s:rtltree[child.iname]
        let prefix = repeat("  ",node.layer)
        "process '~' & '+'
        if node.children == []
            let line = prefix."~ ".(node.iname)
        else
            if node.fold == 0
                let line = prefix."~ ".(node.iname)
            elseif node.fold == 1
                let line = prefix."+ ".(node.iname)
            endif
        endif
        "process unresolved
        if node.unresolved == 1
            let line = line." (".(node.mname)." - unresolved)"
        else
            let line = line." (".(node.mname).")"
        endif
        "draw line
        call add(a:lines,line)
        "node already expanded, draw it's sub-node
        if node.fold == 0
            call node.Draw(a:lines)
        endif
    endfor
    return a:lines
endfunction 
"}}}3
"}}}2
function s:oTreeNode.Shrink() "{{{2
    let node = copy(self)
    "mark node as unfold
    let node.fold = 1
    call extend(s:rtltree,{node.iname : node})
    let orig_idx = line(".")
    let orig_col = col(".")
    let prefix = matchstr(getline("."),'^\s*')
    call cursor(line(".")+1,col("."))
    while 1
        if(getline(".") =~ '^'.prefix.'\s\+')
            execute 'normal dd'
        else
            break
        endif
    endwhile
    call cursor(orig_idx,orig_col)
endfunction
"}}}2

"Rtl Main
let s:RtlTreeBufName = "RtlTree"."("."top".")"
let s:RtlTreeWinWidth = 31
function s:RtlTree(...) "{{{2
    if a:0 == 0
        let file = expand("%")
    else
        let file = a:1
    endif
    if bufexists(s:RtlTreeBufName)
        call s:CloseRtl()
        "give another file, reopen
        if a:0 != 0
            call s:OpenRtl(file)
        endif
    else
        call s:OpenRtl(file)
    endif
endfunction
function s:CloseRtl() abort "{{{3
    execute bufwinnr(s:RtlTreeBufName) . "wincmd w"
    close
endfunction
"}}}3
function s:OpenRtl(file) abort "{{{3
    let [s:files,s:modules] = g:AutoVerilog_GetModuleFileDirDic()
    "Get top file
    let s:rtl_top_file = fnamemodify(a:file,':p')
    let lines = readfile(s:rtl_top_file)
    let s:rtl_top_module = s:GetModule(lines)
    if s:rtl_top_module == ""
        echohl ErrorMsg | echo "top file have no module definition, error generate RtlTree" | echohl None
        return
    endif
    "Create RtlTree
    let node = s:oTreeNode.New()
    let node.parent = "rtl"
    let node.mname = s:rtl_top_module
    let node.iname = "u_".s:rtl_top_module
    let node.fname = s:rtl_top_file
    let node.children = []
    let node.layer = 0
    let node.child_created = 1
    call node.CreateTree(0)
    "forbid mouse behavior change when using this plugin, possible problem here
    let s:save_mouse = &mouse
    "Create Window for RtlTree
    let s:RtlCurBufName = bufname("%")
    let s:RtlTreeBufName = "RtlTree"."(".s:rtl_top_module.")"
    if g:atv_rtl_pos == 0
        silent! exe 'aboveleft ' . 'vertical ' . s:RtlTreeWinWidth . ' new '.s:RtlTreeBufName
    else
        silent! exe 'belowright ' . 'vertical ' . s:RtlTreeWinWidth . ' new '.s:RtlTreeBufName
    endif
    execute bufwinnr(s:RtlTreeBufName) . "wincmd w"
    call setline(1,'" Press ? for help')
    call setline(2,"")
    call append(2,"RtlTree")
    call append(3,"~ ".("u_".s:rtl_top_module)." (".(s:rtl_top_module).")")
    call cursor(4,1)
    call node.Expand()
    call s:SetRtlBufOpt()
    call s:SetRtlBufAu()
    call s:SetRtlBufHl()
    call s:SetRtlBufKey()
    "change window twice for autocmd
    execute bufwinnr(s:RtlCurBufName) . "wincmd w"
    execute bufwinnr(s:RtlTreeBufName) . "wincmd w"
endfunction
function s:SetRtlBufOpt()
    setlocal bufhidden=wipe
    setlocal winfixwidth
    setlocal filetype=rtltree
    setlocal cursorline
    setlocal nowrap
    setlocal nomodified
    setlocal noswapfile
    setlocal buftype=nofile
    setlocal nospell
    setlocal nonumber
    setlocal readonly
    setlocal nomodifiable
    if has('patch-7.4.1925')
        clearjumps
    endif
endfunction
function s:SetRtlBufAu()
    if exists("#QuitPre")
        execute "autocmd QuitPre <buffer> bwipeout ".s:RtlTreeBufName
    endif
    execute "autocmd BufEnter,WinEnter <buffer> stopinsert"
    "mouse support
    execute "autocmd BufEnter,WinEnter ".s:RtlTreeBufName." set mouse=n"
    execute "autocmd BufLeave,BufDelete <buffer> set mouse=".s:save_mouse
    "record last window
    execute "autocmd BufEnter,WinEnter ".s:RtlTreeBufName." let s:RtlCurWinnr=winnr('#')"
endfunction
function s:SetRtlBufHl()
    hi def link RtlTree Directory
    execute "syn match RtlTree #". "RtlTree" ."#"
    execute "syn match RtlTree #". '\~' ."#"
    execute "syn match RtlTree #". '+' ."#"
    hi def link RtlTreeTop Special
    execute "syn match RtlTreeTop #". s:rtl_top_module ."#"
    execute "syn match RtlTreeTop #". "u_". s:rtl_top_module ."#"
    hi def link RtlTreeUnresolved WarningMsg
    execute "syn match RtlTreeUnresolved #unresolved#"
    hi def link RtlTreeHelp PreProc
    execute 'syn match RtlTreeHelp #".*#'
endfunction
function s:SetRtlBufKey()
    "nnoremap <buffer> <silent> r :call <SID>CreateRtl()<CR>
    execute "nnoremap <buffer> <silent> ".g:atv_rtl_refresh." :call <SID>CreateRtl()<CR>"
    execute "nnoremap <buffer> <silent> ".g:atv_rtl_quit." :call <SID>CloseRtl()<CR>"
    execute "nnoremap <buffer> <silent> ".g:atv_rtl_open." :call <SID>OpenRtlModule()<CR>"
    execute "nnoremap <buffer> <silent> ".g:atv_rtl_inst." :call <SID>OpenRtlInst()<CR>"
    execute "nnoremap <buffer> <silent> ".g:atv_rtl_split." :call <SID>OpenRtlModuleSplit()<CR>"
    execute "nnoremap <buffer> <silent> ".g:atv_rtl_fold." :call <SID>FoldRtl()<CR>"
    nnoremap <buffer> <silent> <leftrelease> :call <SID>OpenRtlInst()<CR>
    nnoremap <buffer> <silent> <2-leftmouse> :call <SID>FoldRtl()<CR>:call <SID>OpenRtlModule()<CR>
    nnoremap <buffer> <silent> ? :call <SID>RtlHelp()<CR>
endfunction
"}}}3
function s:FoldRtl() abort "{{{3
    setlocal noreadonly modifiable
    let line = getline(".")
    let iname = matchstr(line,'\w\+')
    if has_key(s:rtltree,iname)
        let node = s:rtltree[iname]
    else
        return
    endif
    "expand
    if line =~ '^\s*+\s'
        "none recursive, rtl needed create while fold
        if g:atv_rtl_recursive==0 && node.child_created== 0
            call node.CreateTree(0)
            let node.child_created = 1
        endif
        "+ -> ~
        let line = substitute(line,'\(^\s*\)+\s','\1\~ ','')
        call setline(".",line)
        call node.Expand()
    "shrink
    elseif line =~ '^\s*\~\s' && len(node.children)>0
        "~ -> +
        let line = substitute(line,'\(^\s*\)\~\s','\1+ ','')
        call setline(".",line)
        call node.Shrink()
    endif
    setlocal readonly nomodifiable
endfunction
"}}}3
function s:OpenRtlInst() abort "{{{3
    let line = getline(".")
    let iname = matchstr(line,'\w\+')
    if has_key(s:rtltree,iname)
        let node = s:rtltree[iname]
    else
        return
    endif
    "top node
    if type(node.parent) == 1
        echohl WarningMsg | echo "Top module ".(node.mname)." doesn't have instance!" | echohl None
    "not top node
    else
        "current window exist, jump to window
        if s:RtlCurWinnr != winnr() 
            silent! exe s:RtlCurWinnr." wincmd w"
            "unsaved changes exist open new window
            if &modified == 1
                silent! exe 'leftabove '.'vertical '.'new '
            endif
        "no current window, open new window
        else
            silent! exe 'rightbelow '.'vertical '. (&columns - s:RtlTreeWinWidth) . ' new '
        endif
        "edit parent file,cursor to inst position
        execute "edit ".(node.parent.fname)
        call cursor(node.idx,1)
        call search('\w\+')
        execute "normal zz"
        execute bufwinnr(s:RtlTreeBufName)."wincmd w"
    endif
endfunction
"}}}3
function s:OpenRtlModule() abort "{{{3
    let line = getline(".")
    let iname = matchstr(line,'\w\+')
    if has_key(s:rtltree,iname)
        let node = s:rtltree[iname]
    else
        return
    endif
    if node.unresolved == 1
        echohl WarningMsg | echo "inst ".iname.' unresolved' | echohl None
    else
        "current window exist, jump to window
        if s:RtlCurWinnr != winnr() 
            silent! exe s:RtlCurWinnr." wincmd w"
            "unsaved changes exist open new window
            if &modified == 1
                silent! exe 'leftabove '.'vertical '.'new '
            endif
        "no current window, open new window
        else
            silent! exe 'rightbelow '.'vertical '. (&columns - s:RtlTreeWinWidth) . ' new '
        endif
        "edit parent file,cursor to inst position
        execute "edit ".(node.fname)
        call search('^\s*module')
        call search(node.mname)
        execute "normal zz"
        execute bufwinnr(s:RtlTreeBufName)."wincmd w"
    endif
endfunction
"}}}3
function s:OpenRtlModuleSplit() abort "{{{3
    let line = getline(".")
    let iname = matchstr(line,'\w\+')
    if has_key(s:rtltree,iname)
        let node = s:rtltree[iname]
    else
        return
    endif
    if node.unresolved == 1
        echohl WarningMsg | echo "inst ".iname.' unresolved' | echohl None
    else
        "current window exist, jump to window
        if s:RtlCurWinnr != winnr() 
            silent! exe s:RtlCurWinnr." wincmd w"
            "split parent file
            silent! exe 'rightbelow '.'vertical '. 'split '
            execute "edit ".(node.fname)
        "no current window, open new window
        else
            silent! exe 'rightbelow '.'vertical '. (&columns - s:RtlTreeWinWidth) . ' new '
        endif
        "cursor to inst position
        call search('^\s*module')
        call search(node.mname)
        execute "normal zz"
        execute bufwinnr(s:RtlTreeBufName)."wincmd w"
    endif
endfunction
"}}}3
function s:CreateRtl() abort "{{{3
    let node = s:oTreeNode.New()
    let node.parent = "rtl"
    let node.mname = s:rtl_top_module
    let node.iname = "u_".s:rtl_top_module
    let node.fname = s:rtl_top_file
    let node.children = []
    let node.layer = 0
    let node.child_created = 1
    "recursively refresh
    let save_recursive = g:atv_rtl_recursive 
    let g:atv_rtl_recursive = 1
    call node.CreateTree(0)
    let g:atv_rtl_recursive = save_recursive
endfunction
"}}}3
"}}}2

"Rtl Help
function s:RtlHelp() "{{{2
    setlocal noreadonly modifiable
    let orig_idx = line(".")
    let orig_col = col(".")
    if getline(1) =~ '^"\sRtlTree'
        execute 'g/"/d'
        call append(0,'" Press ? for help')
    else
        execute '1d'
        let help  = '" '.'RtlTree'. '('. g:atv_rtl_ver.')'. 'quickhelp~'."\n"
        let help .= '" '.repeat('=',s:RtlTreeWinWidth)."\n"
        let help .= '" '. g:atv_rtl_refresh . ': refresh rtl tree'."\n"
        let help .= '" '. g:atv_rtl_quit    . ': close rtl tree'."\n"
        let help .= '" '. g:atv_rtl_open    . ': open module position'."\n"
        let help .= '" '. g:atv_rtl_inst    . ': open inst position'."\n"
        let help .= '" '. g:atv_rtl_split   . ': split open module position'."\n"
        let help .= '" '. g:atv_rtl_fold    . ': fold rtl tree'."\n"
        let help .= '" '. '?'               . ': toggle help'."\n"
        call cursor(1,1)
        0put =help
    endif
    call cursor(orig_idx,orig_col)
    setlocal readonly nomodifiable
endfunction
"}}}2

"}}}1

"Sub Function 辅助函数{{{1

"RemoveCommentLine 删除所有注释{{{2
function s:RemoveCommentLine(lines)
    let in_cmt = 0
    let proc_lines = []
    for line in a:lines
        "process //
        let line = substitute(line,'\/\/.*$','','g')
        "process /*...*/
        if line =~ '\/\*'
            if line =~ '\*\/'
                let line = substitute(line,'\/\*.\{-\}\*\/','','g')
                call add(proc_lines,line)
                continue
            else
                let line = substitute(line,'\/\*.*$','','')
                call add(proc_lines,line)
                let in_cmt = 1
                continue
            endif
        endif
        if in_cmt == 1
            if line =~ '\*\/'
                let line = substitute(line,'^.*\*\/','','')
                call add(proc_lines,line)
                let in_cmt = 0
                continue
            else
                let line = ''
                call add(proc_lines,line)
                continue
            endif
        endif
        "normal
        call add(proc_lines,line)
    endfor
    return proc_lines
endfunction
"}}}2

"GetModuleInst 获取子模块的Module-Inst关系{{{2
"--------------------------------------------------
" Function: GetModuleInst
"
" Description:
"   Get Module-Inst Dict from lines
"   e.g
"     uart u_uart();
"     uart #(para=2) u_uart ();
"   seq -> use seq as key
"   sequences are the number when module appear in line
" Output:
"   Module-Inst dictionary
"   e.g module inst sequences
"   [module_name, inst_name, line_index]
"   [uart,        u_uart,    3]
"---------------------------------------------------
function s:GetModuleInst(lines,mname)
    let lines = s:RemoveCommentLine(a:lines)
    let lines = g:AutoVerilog_RsvModuleLine(a:lines,a:mname)
    let module_lines = []
    let in_module = 0
    let module_seqs ={}
    let seq = 0
    let idx = 0
    let idx_flag = 0
    "module inst ();
    let module_inst_pattern = '^\s*'.'\('.s:rtl_not_keywords_pattern.'\)'.'\s\+'.'\('.s:rtl_not_keywords_pattern.'\)'.'\s*'.'(.*)'.'\s*;\s*$'
    "module #() inst ();
    let module_para_inst_pattern = '^\s*'.'\('.s:rtl_not_keywords_pattern.'\)'.'\s*#\s*'.'(.*)'.'\s*'.'\('.s:rtl_not_keywords_pattern.'\)'.'\s*'.'(.*)'.'\s*;\s*$'
    for line in lines
        let idx = idx + 1
        "one-line
        if line =~ '^\s*'.s:rtl_not_keywords_pattern
            call add(module_lines,line)
            "record line index
            if idx_flag ==0 
                let inst_idx = idx
            endif
            let idx_flag = 1
            if line =~';\s*$'
                "module inst ();
                if join(module_lines) =~ module_inst_pattern
                    let value = []
                    call substitute(join(module_lines),module_inst_pattern,'\=extend(value,[submatch(1),submatch(4)])','')
                    let seq = seq + 1
                    call add(value,inst_idx)
                    call extend(module_seqs,{seq : value})
                "module #() inst ();
                elseif join(module_lines) =~ module_para_inst_pattern
                    let value = []
                    call substitute(join(module_lines),module_para_inst_pattern,'\=extend(value,[submatch(1),submatch(4)])','')
                    let seq = seq + 1
                    call add(value,inst_idx)
                    call extend(module_seqs,{seq : value})
                endif
                let in_module = 0
                let module_lines = []
                let idx_flag = 0
            else
                let in_module = 1
            endif
            continue
        endif

        "multi-line
        if in_module == 1
            if line =~';\s*$'
                call add(module_lines,line)
                "module inst ();
                if join(module_lines) =~ module_inst_pattern
                    let value = []
                    call substitute(join(module_lines),module_inst_pattern,'\=extend(value,[submatch(1),submatch(4)])','')
                    let seq = seq + 1
                    call add(value,inst_idx)
                    call extend(module_seqs,{seq : value})
                "module #() inst ();
                elseif join(module_lines) =~ module_para_inst_pattern
                    let value = []
                    call substitute(join(module_lines),module_para_inst_pattern,'\=extend(value,[submatch(1),submatch(4)])','')
                    let seq = seq + 1
                    call add(value,inst_idx)
                    call extend(module_seqs,{seq : value})
                endif
                let in_module = 0
                let module_lines = []
                let idx_flag = 0
            else
                call add(module_lines,line)
            endif
            continue
        endif
    endfor
    return module_seqs
endfunction
"}}}2

"GetModule 获取当前module名{{{2
"--------------------------------------------------
" Function: GetModule
"
" Description:
"   Get Module Name
" Output:
"   module name
" Note:
"   only use for top_module generation, ignore multi-line
"---------------------------------------------------
function s:GetModule(lines)
    let lines = s:RemoveCommentLine(a:lines)
    for line in lines
        if line =~ '^\s*module\s\+\w\+'
            let module = matchstr(line,'^\s*module\s\+\zs\w\+\ze') 
            return module
        endif
    endfor
endfunction
"}}}2

"}}}1

endif
let s:atv_templates = {}
let s:atv_templates.albpp = ['    always@(posedge clk or posedge rst)', '    begin', '        if(rst==1''b1)begin', '             ', '        end', '        else begin', '             ', '        end', '    end']
let s:atv_templates.albpn = ['    always@(posedge clk or negedge rst_n)', '    begin', '        if(rst_n==1''b0)begin', '             ', '        end', '        else begin', '             ', '        end', '    end']
let s:atv_templates.albnn = ['    always@(negedge clk or negedge rst_n)', '    begin', '        if(rst_n==1''b0)begin', '             ', '        end', '        else begin', '             ', '        end', '    end']
let s:atv_templates.albn = ['    always@(negedge clk)', '    begin', '        if(rst==1''b1)begin', '             ', '        end', '        else begin', '             ', '        end', '    end']
let s:atv_templates.albp = ['    always@(posedge clk)', '    begin', '        if(rst==1''b1)begin', '             ', '        end', '        else begin', '             ', '        end', '    end']
let s:atv_templates.alb = ['    always@(*)', '    begin', '         ', '    end']
let s:atv_templates.att = ['$header', '`timescale 1ns/1ps', 'module $module_name', '(', ');', 'endmodule']
function! s:AtvTemplate(key) abort
    let path = g:atv_snippet_{a:key}_file
    return empty(path) ? copy(s:atv_templates[a:key]) : readfile(path)
endfunction
"-----------------------------------------------------------------------------
" Vim Plugin for Verilog Code Automactic Generation 
" Author:         HonkW
" Website:        https://honk.wang
" Last Modified:  2022/08/05 21:28
" File:           snippet.vim
" Note:           Snippet function partly from zhangguo's vimscript,partly from load_template
"------------------------------------------------------------------------------

"Sanity checks 启动判断{{{1
if !exists("g:loaded_automatic_verilog_snippet")
let g:loaded_automatic_verilog_snippet = 1

"Record update 记录脚本更新
autocmd BufWrite snippet.vim call s:snippet_UpdateVimscriptLastModifyTime()
function s:snippet_UpdateVimscriptLastModifyTime()
    let line = getline(5)
    if line =~ '\" Last Modified'
        call setline(5,"\" Last Modified:  " . strftime("%Y/%m/%d %H:%M"))
    endif
endfunction
"}}}1

"Defaults 默认设置{{{1
let g:_ATV_SNIPPET_DEFAULTS = {
            \'author':      'HonkW',
            \'company':     'NB Co.,Ltd.',
            \'project':     'IC_Design',
            \'device':      'Xilinx',
            \'email':       'contact@honk.wang',
            \'website':     'honk.wang',
            \'albpp_file':  '',
            \'albpp_pos':   '4,13',
            \'albpn_file':  '',
            \'albpn_pos':   '4,13',
            \'albnn_file':  '',
            \'albnn_pos':   '4,13',
            \'albn_file':   '',
            \'albn_pos':    '4,13',
            \'albp_file':   '',
            \'albp_pos':    '4,13',
            \'alb_file':    '',
            \'alb_pos':     '3,9',
            \'att_file':    '',
            \'att_en':      0
            \}
for s:snippet_key in keys(g:_ATV_SNIPPET_DEFAULTS)
    if !exists('g:atv_snippet_' . s:snippet_key)
        let g:atv_snippet_{s:snippet_key} = copy(g:_ATV_SNIPPET_DEFAULTS[s:snippet_key])
    endif
    if s:snippet_key =~ 'alb.*_file'
        let g:atv_snippet_{s:snippet_key} = expand(g:atv_snippet_{s:snippet_key})
    endif
endfor
"}}}1

"Menu&Mapping 菜单栏和快捷键{{{1
amenu &Verilog.Code.Always@.always\ @(posedge\ or\ posedge)<TAB><<Leader>al>    :call <SID>AlBpp()<CR>
amenu &Verilog.Code.Always@.always\ @(posedge\ or\ negedge)                     :call <SID>AlBpn()<CR>
amenu &Verilog.Code.Always@.always\ @(*)                                        :call <SID>AlB()<CR>
amenu &Verilog.Code.Always@.always\ @(negedge\ or\ negedge)                     :call <SID>AlBnn()<CR>
amenu &Verilog.Code.Always@.always\ @(posedge)                                  :call <SID>AlBp()<CR>
amenu &Verilog.Code.Always@.always\ @(negedge)                                  :call <SID>AlBn()<CR>
amenu &Verilog.Code.Header.AddHeader<TAB><<Leader>hd>                           :call <SID>AddHeader()<CR>
amenu &Verilog.Code.Comment.SingleLineComment<TAB><<Leader>//>                  :call <SID>AutoComment()<CR>
amenu &Verilog.Code.Comment.MultiLineComment<TAB>Visual-Mode\ <<Leader>/*>      <Esc>:call <SID>AutoComment2()<CR>
amenu &Verilog.Code.Comment.CurLineAddComment<TAB><Leader>/$>                   :call <SID>AddCurLineComment()<CR>
amenu &Verilog.Code.Comment.AddCommentBlock<TAB><<Leader>/b>                    :call <SID>AddCommentBlock()<CR>
if !hasmapto('<Leader>hd')
    nnoremap <Leader>hd                                                 :call <SID>AddHeader()<CR>
endif
if !hasmapto('<Leader>al')
    nnoremap <Leader>al                                                 :call <SID>AlBpp()<CR>
endif
if !hasmapto('<Leader>//','n')
    nnoremap <Leader>//                                                 :call <SID>AutoComment()<CR>
endif
if !hasmapto('<Leader>//','v')
    vnoremap <Leader>//                                                 <Esc>:call <SID>AutoComment2()<CR>
endif
if !hasmapto('<Leader>/e')
    nnoremap <Leader>/e                                                 :call <SID>AddCurLineComment()<CR>
endif
if empty(maparg('<Leader>/b', 'n'))
    nnoremap <Leader>/b                                                 :call <SID>AddCommentBlock()<CR>
endif
noremap <script> <Plug>Atv_Snippet_AddHeader;                           :call <SID>AddHeader()<CR>
noremap <script> <Plug>Atv_Snippet_AlBpp;                               :call <SID>AlBpp()<CR>
noremap <script> <Plug>Atv_Snippet_AlBpn;                               :call <SID>AlBpn()<CR>
noremap <script> <Plug>Atv_Snippet_AlB;                                 :call <SID>AlB()<CR>
noremap <script> <Plug>Atv_Snippet_AlBnn;                               :call <SID>AlBnn()<CR>
noremap <script> <Plug>Atv_Snippet_AlBp;                                :call <SID>AlBp()<CR>
noremap <script> <Plug>Atv_Snippet_AlBn;                                :call <SID>AlBn()<CR>
noremap <script> <Plug>Atv_Snippet_AutoComment;                         :call <SID>AutoComment()<CR>
noremap <script> <Plug>Atv_Snippet_AutoComment2;                        <Esc>:call <SID>AutoComment2()<CR>
noremap <script> <Plug>Atv_Snippet_AddCurLineComment;                   :call <SID>AddCurLineComment()<CR>
nnoremap <script> <Plug>Atv_Snippet_AddCommentBlock;                    :call <SID>AddCommentBlock()<CR>
"}}}1

"Header

function s:AddHeader() "{{{1
    let line = getline(1)
    if line =~ '// +FHDR'               "Do not add header if existed
        return
    endif
    let filename = expand("%:t")
    let timelen = strlen(strftime("%Y/%m/%d"))
    let authorlen = strlen(g:atv_snippet_author)
    let lnum = 0
    call append(lnum,  "// +FHDR----------------------------------------------------------------------------")
    let lnum = lnum + 1
    if g:atv_snippet_project != ''
        call append(lnum,  "// Project Name  : ".g:atv_snippet_project)
        let lnum = lnum + 1
    endif
    if g:atv_snippet_device != ''
        call append(lnum,  "// Device        : ".g:atv_snippet_device)
        let lnum = lnum + 1
    endif
    if g:atv_snippet_author != ''
        call append(lnum,  "// Author        : ".g:atv_snippet_author)
        let lnum = lnum + 1
    endif
    if g:atv_snippet_email != ''
        call append(lnum,  "// Email         : ".g:atv_snippet_email)
        let lnum = lnum + 1
    endif
    if g:atv_snippet_website != ''
        call append(lnum,  "// Website       : ".g:atv_snippet_website)
        let lnum = lnum + 1
    endif
    call append(lnum,    "// Created On    : ".strftime("%Y/%m/%d %H:%M"))
    call append(lnum+1,  "// Last Modified : ".strftime("%Y/%m/%d %H:%M"))
    call append(lnum+2,  "// File Name     : ".filename)
    call append(lnum+3,  "// Description   :")
    call append(lnum+4,  "//         ")
    let lnum = lnum + 5
    let cursor_lnum = lnum
    if g:atv_snippet_company != ''
        call append(lnum,   "// Copyright (c) ".strftime("%Y ") . g:atv_snippet_company . ".")
        call append(lnum+1, "// ALL RIGHTS RESERVED")
        let lnum = lnum + 2
    endif
    call append(lnum,    "// ")
    call append(lnum+1,  "// ---------------------------------------------------------------------------------")
    call append(lnum+2,  "// Modification History:")
    call append(lnum+3,  "// Date         By              Version                 Change Description")
    call append(lnum+4,  "// ---------------------------------------------------------------------------------")
    call append(lnum+5,  "// ".strftime("%Y/%m/%d").repeat(" ", 13-timelen).g:atv_snippet_author.repeat(" ", 16-authorlen)."1.0                     Original")
    call append(lnum+6,  "// -FHDR----------------------------------------------------------------------------")
    let s:header_lnum = lnum + 6
    call cursor(cursor_lnum,10)
endfunction 
"}}}1

"Update Last Modify Time{{{1
augroup filetype_verilog
    "incase of no detection of systemverilog, don't use FileType
    autocmd BufWrite *.v call s:UpdateLastModifyTime()
    autocmd BufWrite *.sv call s:UpdateLastModifyTime()
augroup END
function s:UpdateLastModifyTime() "{{{2
    let idx = 0
    for line in getline(1,10)
        let idx = idx + 1
        if line =~ '// Last Modified'
            call setline(idx,"// Last Modified : " . strftime("%Y/%m/%d %H:%M"))
            return
        endif
    endfor
endfunction "}}}2
"}}}1

"AutoTemplate{{{1
augroup filetype_verilog
    autocmd BufNewFile *.v call s:AutoTemplate()
augroup END

function s:AutoTemplate() "{{{2
    if g:atv_snippet_att_en == 0
        return
    endif
    let lines = s:AtvTemplate('att')
    if lines[0] =~ '\$header'
        call s:AddHeader()
        let lnum = s:header_lnum + 1
        let lines = lines[1:-1]
    else
        let lnum = 0
    endif
    let tpl_lines = []
    for line in lines
        if line =~ '\$module_name'
            let line = substitute(line,'\$module_name',matchstr(expand("%"),'\w\+'),'')
        endif
        call add(tpl_lines,line)
    endfor
    call append(lnum, tpl_lines)
endfunction "}}}2
"}}}1

"Always Block

function s:AlBpp() "{{{1
    let lines = s:AtvTemplate('albpp')
    let lnum = line(".")-1
    call append(lnum,lines)
    let pos = split(g:atv_snippet_albpp_pos,',')
    call cursor(lnum+pos[0],pos[1])
endfunction "}}}1

function s:AlBpn() "{{{1
    let lines = s:AtvTemplate('albpn')
    let lnum = line(".")-1
    call append(lnum,lines)
    let pos = split(g:atv_snippet_albpn_pos,',')
    call cursor(lnum+pos[0],pos[1])
endfunction "}}}1

function s:AlBnn() "{{{1
    let lines = s:AtvTemplate('albnn')
    let lnum = line(".")-1
    call append(lnum,lines)
    let pos = split(g:atv_snippet_albnn_pos,',')
    call cursor(lnum+pos[0],pos[1])
endfunction "}}}1

function s:AlBp() "{{{1
    let lines = s:AtvTemplate('albp')
    let lnum = line(".")-1
    call append(lnum,lines)
    let pos = split(g:atv_snippet_albp_pos,',')
    call cursor(lnum+pos[0],pos[1])
endfunction "}}}1

function s:AlBn() "{{{1
    let lines = s:AtvTemplate('albn')
    let lnum = line(".")-1
    call append(lnum,lines)
    let pos = split(g:atv_snippet_albn_pos,',')
    call cursor(lnum+pos[0],pos[1])
endfunction "}}}1

function s:AlB() "{{{1
    let lines = s:AtvTemplate('alb')
    let lnum = line(".")-1
    call append(lnum,lines)
    let pos = split(g:atv_snippet_alb_pos,',')
    call cursor(lnum+pos[0],pos[1])
endfunction "}}}1

"Comment

function s:AutoComment() "{{{1
    let lnum = line(".")
    let line = getline(lnum)
    if line =~ '^\/\/ by .* \d\d\d\d-\d\d-\d\d'
        let tmp_line = substitute(line,'^\/\/ by .* \d\d\d\d-\d\d-\d\d | ','','')
    else
        let tmp_line = '// by ' . g:atv_snippet_author . ' ' . strftime("%Y-%m-%d") . ' | ' . line
    endif
    call setline(lnum,tmp_line)
endfunction "}}}1

function s:AutoComment2() "{{{1
    let col = col(".")
    let lnum = line(".")
    if line("'<") == lnum || line("'>") == lnum
        if getline(line("'<")) =~ '^/\*'
            '<
            execute "normal dd"
            '>
            execute "normal dd"
            if lnum != line("'<")
                let lnum = line("'>")-1
            endif
        else
            call append(line("'<")-1,'/*----------------  by '.g:atv_snippet_author.' '.strftime("%Y-%m-%d").'  ---------------------')
            call append(line("'>")  ,'------------------  by '.g:atv_snippet_author.' '.strftime("%Y-%m-%d").'  -------------------*/')
            let lnum = line(".")
        endif
    endif
    call cursor(lnum,col)
endfunction "}}}1

function s:AddCurLineComment() "{{{1
    let lnum = line(".")
    let line = getline(lnum)
    let tmp_line = line . ' // ' . g:atv_snippet_author . ' ' . strftime("%Y-%m-%d") . ' |'
    call setline(lnum,tmp_line)
    normal $
endfunction "}}}1

function s:AddCommentBlock() abort "{{{1
    let lnum = line('.')
    let border = '//' . repeat('=', 60)
    call append(lnum, [border, '// ', border])
    call cursor(lnum + 2, 3)
endfunction "}}}1

endif
"-----------------------------------------------------------------------------
" Vim Plugin for Verilog Code Automactic Generation 
" Author:         HonkW
" Website:        https://honk.wang
" Last Modified:  2022/01/06 21:52
" File:           timewave.vim
" Note:           Timewave function totally copy from zhangguo's vimscript,only add mapping
"------------------------------------------------------------------------------

"Sanity checks 启动判断{{{1
if !exists("g:loaded_automatic_verilog_timewave")
let g:loaded_automatic_verilog_timewave = 1

"Record update 记录脚本更新
autocmd BufWrite timewave.vim call s:timewave_UpdateVimscriptLastModifyTime()
function s:timewave_UpdateVimscriptLastModifyTime()
    let line = getline(5)
    if line =~ '\" Last Modified'
        call setline(5,"\" Last Modified:  " . strftime("%Y/%m/%d %H:%M"))
    endif
endfunction
"}}}1

"Defaults 默认设置{{{1
let g:_ATV_TIMEWAVE_DEFAULTS = {
            \'sig_offset':    13,        
            \'clk_period':    8,
            \'clk_num':       16,
            \'cq_trans':      2
            \}

for s:timewave_key in keys(g:_ATV_TIMEWAVE_DEFAULTS)
    if !exists('g:atv_timewave_' . s:timewave_key)
        let g:atv_timewave_{s:timewave_key} = copy(g:_ATV_TIMEWAVE_DEFAULTS[s:timewave_key])
    endif
endfor

"let s:sig_offset = 13+4                                    "signal offset (0 is clk posedge, 4 is clk negedge)
let s:sig_offset = g:atv_timewave_sig_offset                "signal offset
let s:clk_period = g:atv_timewave_clk_period                "clock period
let s:clk_num = g:atv_timewave_clk_num                      "number of clocks generated
let s:cq_trans = g:atv_timewave_cq_trans                    "signal transition started n spaces after clock transition
let s:wave_max_wd = s:sig_offset + s:clk_num*s:clk_period   "maximum width
"}}}1

"Menu&Mapping 菜单栏和快捷键{{{1
amenu &Verilog.Wave.AddClk                                              :call <SID>AddClk()<CR>
amenu &Verilog.Wave.AddSig                                              :call <SID>AddSig()<CR>
amenu &Verilog.Wave.AddBus                                              :call <SID>AddBus()<CR>
amenu &Verilog.Wave.AddBlk                                              :call <SID>AddBlk()<CR>
amenu &Verilog.Wave.AddNeg                                              :call <SID>AddNeg()<CR>
amenu &Verilog.Wave.-Operation-                                         :
amenu &Verilog.Wave.Invert                                              :call <SID>Invert()<CR>
if !hasmapto('<Leader>clk')
    nnoremap <Leader>clk                                                :call <SID>AddClk()<CR>
endif
if !hasmapto('<Leader>sig')
    nnoremap <Leader>sig                                                :call <SID>AddSig()<CR>
endif
if !hasmapto('<Leader>bus')
    nnoremap <Leader>bus                                                :call <SID>AddBus()<CR>
endif
if !hasmapto('<Leader>blk')
    nnoremap <Leader>blk                                                :call <SID>AddBlk()<CR>
endif
if !hasmapto('<Leader>neg')
    nnoremap <Leader>neg                                                :call <SID>AddNeg()<CR>
endif
if !hasmapto('<Leader>inv')
    nnoremap <Leader>inv                                                :call <SID>Invert()<CR>
endif
noremap <script> <Plug>Atv_Timewave_AddClk;                             :call <SID>AddClk()<CR>
noremap <script> <Plug>Atv_Timewave_AddSig;                             :call <SID>AddSig()<CR>
noremap <script> <Plug>Atv_Timewave_AddBus;                             :call <SID>AddBus()<CR>
noremap <script> <Plug>Atv_Timewave_AddBlk;                             :call <SID>AddBlk()<CR>
noremap <script> <Plug>Atv_Timewave_AddNeg;                             :call <SID>AddNeg()<CR>
noremap <script> <Plug>Atv_Timewave_Invert;                             :call <SID>Invert()<CR>
"}}}1

function s:AddClk() "{{{1
    let ret = []
    let ret0 = "//  .   .   ."
    let ret1 = "//          +"
    let ret2 = "// clk      |"
    let ret3 = "//          +"
    let format = '%' . s:clk_period/2 . 'd'
    for idx in range(1,s:clk_num)
        let ret0 = ret0 . printf(format,idx) . repeat(' ',s:clk_period/2)
        let ret1 = ret1 . repeat('-',s:clk_period/2-1)
        let ret2 = ret2 . repeat(' ',s:clk_period/2-1)
        let ret3 = ret3 . repeat(' ',s:clk_period/2-1)
        let ret1 = ret1 . '+'
        let ret2 = ret2 . '|'
        let ret3 = ret3 . '+'
        let ret1 = ret1 . repeat(' ',s:clk_period/2-1)
        let ret2 = ret2 . repeat(' ',s:clk_period/2-1)
        let ret3 = ret3 . repeat('-',s:clk_period/2-1)
        let ret1 = ret1 . '+'
        let ret2 = ret2 . '|'
        let ret3 = ret3 . '+'
    endfor
    call add(ret,ret0)
    call add(ret,ret1)
    call add(ret,ret2)
    call add(ret,ret3)
    let lnum = line(".")
    let col = col(".")
    call append(line("."),ret)
    call cursor(lnum+4,col)
endfunction 
"}}}1

function s:AddSig() "{{{1
    let ret = []
    let ret0 = "//          "
    let ret1 = "// sig      "
    let ret2 = "//          "
    let ret0 = ret0 . repeat(' ',s:clk_num*s:clk_period+1)
    let ret1 = ret1 . repeat(' ',s:clk_num*s:clk_period+1)
    let ret2 = ret2 . repeat('-',s:clk_num*s:clk_period+1)
    call add(ret,ret0)
    call add(ret,ret1)
    call add(ret,ret2)
    let lnum = line(".")
    let col = col(".")
    call append(line("."),ret)
    call cursor(lnum+3,col)
endfunction "}}}1

function s:AddBus() "{{{1
    let ret = []
    let ret0 = "//          "
    let ret1 = "// bus      "
    let ret2 = "//          "
    let ret0 = ret0 . repeat('-',s:clk_num*s:clk_period+1)
    let ret1 = ret1 . repeat(' ',s:clk_num*s:clk_period+1)
    let ret2 = ret2 . repeat('-',s:clk_num*s:clk_period+1)
    call add(ret,ret0)
    call add(ret,ret1)
    call add(ret,ret2)
    let lnum = line(".")
    let col = col(".")
    call append(line("."),ret)
    call cursor(lnum+3,col)
endfunction "}}}1

function s:AddNeg() "{{{1
    let lnum = s:GetSigNameLineNum()
    if lnum == -1
        return
    endif
    let line = getline(lnum)
    if line =~ 'neg\s*$'
        return
    endif
    call setline(lnum,line." neg")
endfunction "}}}1

function s:AddBlk() "{{{1
    let ret = []
    let ret0 = "//          "
    let ret0 = ret0 . repeat(' ',s:clk_num*s:clk_period+1)
    call add(ret,ret0)
    let lnum = line(".")
    let col = col(".")
    call append(line("."),ret)
    call cursor(lnum+1,col)
endfunction "}}}1

function s:Invert() "{{{1
"   e.g
"   clk_period = 8
"   clk_num = 16
"   cq_trans = 1
"
"1  .   .   .   1       2       3       4       5       6       7       8       9      10      11      12      13      14      15      16    
"2          +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +
"3 clk      |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |   |
"4          +   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+   +---+
"5
"6                           +-------+                                                                                                       
"7 sig                       |*      |                                                                                                       
"8          -----------------+       +-------------------------------------------------------------------------------------------------------
"1.........13..............29......37
"
    let lnum = s:GetSigNameLineNum()    "7
    if lnum == -1
        return
    endif

    let top = getline(lnum-1)   "line 6
    let mid = getline(lnum)     "line 7
    let bot = getline(lnum+1)   "line 8

    let signeg = s:SigIsNeg()                   "detect negative marker 
    let posedge = s:GetPosedge(signeg)          "detect nearest posedge     29
    let negedge = posedge + s:clk_period/2      "detect next negedge        33
    let next_posedge = posedge + s:clk_period   "detect next posedge        37 

    let last = s:SigLastClkIsHigh(lnum,posedge,negedge)     "detect line 6, col 29 is not '-'   last = 0
    let cur = s:SigCurClkIsHigh(lnum,posedge,negedge)       "detect line 6, col 33 is '-'       cur = 1
    let next = s:SigNextClkIsHigh(lnum,posedge,negedge)     "detect line 6, col 37 is '-'       next = 1
    let chg = s:BusCurClkHaveChg(lnum,posedge,negedge)      "judge if bus marker 'X' to see if already changed

    "from 0 to posedge+cq_trans-1{{{2
    let res_top = strpart(top,0,posedge+s:cq_trans-1)
    let res_mid = strpart(mid,0,posedge+s:cq_trans-1)
    let res_bot = strpart(bot,0,posedge+s:cq_trans-1)
    "}}}2

    "from posedge+cq_trans to (posedge+clk_period)(i.e.next_posedge)+cq_trans-1{{{2
    let init_top_char = ' '
    let init_mid_char = ' '
    let init_bot_char = ' '
    let top_char = ' '
    let mid_char = ' '
    let bot_char = ' '
    let is_bus = 0

    if top[negedge] =~ '-' && bot[negedge] =~ '-'           "two lines, must be bus
        let is_bus = 1
        if chg
            let init_top_char = '-'
            let init_mid_char = ' '
            let init_bot_char = '-'
        else
            let init_top_char = ' '
            let init_mid_char = 'X'
            let init_bot_char = ' '
        endif
        let top_char = '-'
        let mid_char = ' '
        let bot_char = '-'
        let res_top = res_top . init_top_char
        let res_mid = res_mid . init_mid_char
        let res_bot = res_bot . init_bot_char
        for idx in range(1,s:clk_period-1)
            let res_top = res_top . top_char
            let res_mid = res_mid . mid_char
            let res_bot = res_bot . bot_char
        endfor
    else                                                    "one line or none, signal
        if last == cur
            if cur                                          "last=1 cur=1 both high
                let init_top_char = '+'
                let init_mid_char = '|'
                let init_bot_char = '+'
                let top_char = ' '
                let bot_char = '-'
            else
                let init_top_char = '+'                     "last=0 cur=0 both low 
                let init_mid_char = '|'
                let init_bot_char = '+'
                let top_char = '-'
                let bot_char = ' '
            endif
        else
            if cur                                          "last=0 cur=1 posedge
                let init_top_char = ' '
                let init_mid_char = ' '
                let init_bot_char = '-'
                let top_char = ' '
                let bot_char = '-'
            else
                let init_top_char = '-'                     "last=1 cur=0 negedge
                let init_mid_char = ' '
                let init_bot_char = ' '
                let top_char = '-'
                let bot_char = ' '
            endif
        endif

        let res_top = res_top . init_top_char
        let res_mid = res_mid . init_mid_char
        let res_bot = res_bot . init_bot_char
        for idx in range(1,s:clk_period-1)
            let res_top = res_top . top_char
            let res_mid = res_mid . mid_char
            let res_bot = res_bot . bot_char
        endfor

        if next == cur                                      "cur=next=1 or 0
            let init_top_char = '+'
            let init_mid_char = '|'
            let init_bot_char = '+'
        else
            if cur
                let init_top_char = ' '
                let init_mid_char = ' '
                let init_bot_char = '-'
            else
                let init_top_char = '-'
                let init_mid_char = ' '
                let init_bot_char = ' '
            endif
        endif
        let res_top = res_top . init_top_char
        let res_mid = res_mid . init_mid_char
        let res_bot = res_bot . init_bot_char
    endif
    "}}}2

    "from posedge+clk_period+cq_trans to max{{{2
    let res_top = res_top .strpart(top,posedge+s:cq_trans+s:clk_period-is_bus,s:wave_max_wd-1)
    let res_mid = res_mid .strpart(mid,posedge+s:cq_trans+s:clk_period-is_bus,s:wave_max_wd-1)
    let res_bot = res_bot .strpart(bot,posedge+s:cq_trans+s:clk_period-is_bus,s:wave_max_wd-1)
    "}}}2

    call setline(lnum-1,res_top)
    call setline(lnum,res_mid)
    call setline(lnum+1,res_bot)

endfunction 
"}}}1

"Sub-Funciton-For-Invert(){{{1

function s:GetSigNameLineNum() "{{{2
    let lnum = -1
    let cur_lnum = line(".")
    if getline(cur_lnum) =~ '^\/\/\s*\(sig\|bus\)'
        let lnum = cur_lnum
    elseif getline(cur_lnum-1) =~ '^\/\/\s*\(sig\|bus\)'
        let lnum = cur_lnum-1
    elseif getline(cur_lnum+1) =~ '^\/\/\s*\(sig\|bus\)'
        let lnum = cur_lnum+1
    endif
    return lnum
endfunction "}}}2

function s:GetPosedge(signeg) "{{{2
    "calculate the width between col(".") and the nearest posedge
    if a:signeg == 0
        let ret = col(".") - s:sig_offset
        while 1
            if ret >= s:clk_period
                let ret = ret - s:clk_period
            else
                break
            endif
        endwhile
        return col(".") - ret
    else
        let ret = col(".") - s:sig_offset + s:clk_period/2
        while 1
            if ret >= s:clk_period
                let ret = ret - s:clk_period
            else
                break
            endif
        endwhile
        return col(".") - ret
    endif
endfunction "}}}2

function s:SigLastClkIsHigh(lnum,posedge,negedge) "{{{2
    let ret = 0
    let line = getline(a:lnum - 1)
    if line[a:posedge-1] =~ '-'
        let ret = 1
    endif
    return ret
endfunction "}}}2

function s:SigCurClkIsHigh(lnum,posedge,negedge) "{{{2
    let ret = 0
    let line = getline(a:lnum - 1)
    if line[a:negedge-1] =~ '-'
        let ret = 1
    endif
    return ret
endfunction "}}}2

function s:SigNextClkIsHigh(lnum,posedge,negedge) "{{{2
    let ret = 0
    let line = getline(a:lnum - 1)
    if line[a:negedge+s:clk_period-1] =~ '-'
        let ret = 1
    endif
    return ret
endfunction "}}}2

function s:BusCurClkHaveChg(lnum,posedge,negedge) "{{{2
    let ret = 0
    let line = getline(a:lnum)
    if line[a:posedge+s:cq_trans-1] =~ 'X'
        let ret = 1
    endif
    return ret
endfunction "}}}2

function s:SigIsNeg() "{{{2
    let ret = 0
    let lnum = s:GetSigNameLineNum()
    if getline(lnum) =~ 'neg\s*$'
        let ret = 1
    endif
    return ret
endfunction "}}}2

"}}}1

endif
if get(g:, 'atv_enable_format', 0) && g:atv_personal_keys != 0

"Functions for Foramat Adjust {{{1
if g:atv_personal_keys == 0
    finish
endif

nnoremap <S-F1> :call FormatAdjust()<CR>

"input/output port adjust{{{2
function PortAdjust(line,cmts)
    let line = a:line   "line without comments
    let cmts = a:cmts   "comments

    "extract {{{3
    let prefix = repeat(' ',4)
    let port = matchstr(line,'\v<input>|<output>')      "input/output
    let type = matchstr(line,'\v<wire>|<reg>')          "wire/reg
    "[31:0]
    let width = matchstr(line,'\[.*\]')                 
    let width = substitute(width,'\s*','','g')          "delete redundant space
    "name
    if line =~ '\v(\w+)(\s*$)'  "last line
        let name = matchstr(line,'\v(\w+)(\s*$)@=')
    else                        "other line
        let name = matchstr(line,'\v(\w+)(\s*,)@=') 
    endif
    "}}}3

    "insert space {{{3
    "port2type
    if port == 'input'
        let port2type = repeat(' ',2)
    elseif port == 'output'
        let port2type = repeat(' ',1)
    endif
    "type2width
    if type == 'reg'
        let type2width = repeat(' ',2)
    elseif type == 'wire'
        let type2width = repeat(' ',1)
    else
        let type2width = repeat(' ',5)      "align to 5 blanks
        "let type2width = ''                "align to input if no wire/reg
    endif
    "width2name
    let width2name_len = s:pos_name - len(prefix.port.port2type.type.type2width.width)
    let width2name = repeat(' ',width2name_len)
    "name2comma
    let name2cma_len = s:pos_symbol - len(prefix.port.port2type.type.type2width.width.width2name.name)
    let name2cma = repeat(' ',name2cma_len)
    "comma
    let cma = matchstr(line,',')
    if cma != ','
        let cma = ' '
    endif
    "comma2comments
    let cma2cmts = repeat(' ',4)
    "}}}3
    
    "pairup {{{3
    let line = prefix.port.port2type.type.type2width.width.width2name.name.name2cma.cma.cma2cmts.cmts
    return line
    "}}}3

endfunction
"}}}2

"reg/wire adjust{{{2
function WireRegAdjust(line,cmts)
    let line = a:line   "line without comments
    let cmts = a:cmts   "comments

    "extract & insert space {{{3
    let prefix = repeat(' ',4)
    let type = matchstr(line,'\v<wire>|<reg>')          "wire/reg
    let width = matchstr(line,'\[.*\]')                 "[31:0]
    let width = substitute(width,'\s*','','g')          "delete redundant space
    "type2width
    if type == 'reg'
        let type2width = repeat(' ',2)
    elseif type == 'wire'
        let type2width = repeat(' ',1)
    endif
    "width2name
    let width2name_len = s:pos_name - len(prefix.type.type2width.width)
    let width2name = repeat(' ',width2name_len)
    "comma2comments
    let cma2cmts = repeat(' ',4) 
    "}}}3

    "results {{{3
    let results = []
    let names = split(line,',\zs') 
    let name = ''
    for name in names
        "match word + ,
        if name =~ '\v\w+\s*,'
            let name = matchstr(name,'\v(\w+\s*)(,)@=')
            "name2comma
            let name2cma_len = s:pos_symbol - len(prefix.type.type2width.width.width2name.name)
            let name2cma = repeat(' ',name2cma_len)
            let results = add(results,prefix.type.type2width.width.width2name.name.name2cma.';'.cma2cmts.cmts)
            "match word + ;
        elseif name =~ '\v\w+\s*;' 
            let name = matchstr(name,'\v(\w+\s*)(;)@=')
            "name2comma
            let name2cma_len = s:pos_symbol - len(prefix.type.type2width.width.width2name.name)
            let name2cma = repeat(' ',name2cma_len)
            let results = add(results,prefix.type.type2width.width.width2name.name.name2cma.';'.cma2cmts.cmts)
        endif
    endfor

    return results
    "}}}3
    
endfunction
"}}}2

"parameter/localparam adjust{{{2
function ParaAdjust(line,cmts)
    let line = a:line   "line without comments
    let cmts = a:cmts   "comments
    "extract & insert space {{{3
    let prefix = repeat(' ',4)
    let type = matchstr(line,'\v<parameter>|<localparam>')  "parameter/localparam
    "type2name
    let type2name_len = s:pos_name - len(prefix.type)
    let type2name = repeat(' ',type2name_len)
    "comma2comments
    let cma2cmts = repeat(' ',4)
    "}}}3

    "results {{{3
    let results = []
    let formulas = split(line,',\zs') 
    let formula = ''

    for formula in formulas
        "match name
        let name = matchstr(formula,'\v(\w+)(\s*\=)@=')
        "match name = xxx ,
        if formula =~ '\v\w+\s*,'
            let value = matchstr(formula,'\v(\=\s*)@<=(\S.*\S)(\s*,)@=')    "match = ... ,
            let value = substitute(value,'\s*','','g')                      "delete all space
            "value2comma
            let value2cma_len = s:pos_symbol - len(prefix.type.type2name.name.' = '.value)
            let value2cma = repeat(' ',value2cma_len)
        "match name = xxx ;
        elseif formula =~ '\v\w+\s*;' 
            let value = matchstr(formula,'\v(\=\s*)@<=(\S.*\S)(\s*;)@=')    "match = ... ;
            let value = substitute(value,'\s*','','g')                      "delete all space
            "value2comma
            let value2cma_len = s:pos_symbol - len(prefix.type.type2name.name.' = '.value)
            let value2cma = repeat(' ',value2cma_len)
        endif
        "get results
        let results = add(results,prefix.type.type2name.name.' = '.value.value2cma.';'.cma2cmts.cmts)
    endfor
    return results
    "}}}3
    
endfunction
"}}}2

"}}}1

"Function for Re-align parameter/localparam {{{1
function AlignPara()
    let idx = 0
    while idx < line('$')
        let idx += 1
        let line = getline(idx)
        let line = substitute(substitute(line,'\/\*.*\*\/','',''),'\/\/.*','','')           "delete comments

        "record position {{{2
        let idx_start = idx             "record start
        let max_len = 0
        if line =~ '\v^\s*(<parameter>|<localparam>)'                                       "first line match parameter
            while 1
                if line =~ '\v^\s*(<parameter>|<localparam>)'                               "next line match parameter
                    let name = matchstr(line,'\v(\w+)(\s*\=)@=')
                    if len(name) > max_len
                        let max_len = len(name)
                    endif
                else
                    let idx -= 1
                    break
                endif
                let idx += 1                                                           
                let line = getline(idx)                                                     "next line
                let line = substitute(substitute(line,'\/\*.*\*\/','',''),'\/\/.*','','')   "delete comments
            endwhile
        endif
        let idx_end = idx               "record end
        "}}}2

        "process parameter|localparam align {{{2
        if idx_start != idx_end
            for i in range(idx_start,idx_end)
                let line = getline(i)
                let cmts = matchstr(line,'\/\*.*\*\/') . matchstr(line,'\/\/.*')            "comments
                let line = substitute(substitute(line,'\/\*.*\*\/','',''),'\/\/.*','','')   "delete comments
                "extract & insert space
                let prefix = repeat(' ',4)
                let type = matchstr(line,'\v<parameter>|<localparam>')                      "parameter/localparam
                "type2name
                let type2name_len = s:pos_name - len(prefix.type)
                let type2name = repeat(' ',type2name_len)
                "comma2comments
                let cma2cmts = repeat(' ',4)
                "match name & value
                let name = matchstr(line,'\v(\w+)(\s*\=)@=')
                let value = matchstr(line,'\v(\=\s*)@<=(\S.*\S)(\s*;)@=')       "match = ... ;
                let value = substitute(value,'\s*','','g')                      "delete all space
                "name2equal
                let name2eql_len = max_len - len(name)
                let name2eql = repeat(' ',name2eql_len)
                "value2comma
                let value2cma_len = s:pos_symbol - len(prefix.type.type2name.name.name2eql.' = '.value)
                let value2cma = repeat(' ',value2cma_len)
                "get results
                let line = prefix.type.type2name.name.name2eql.' = '.value.value2cma.';'.cma2cmts.cmts
                call setline(i,line)
            endfor
        endif
        "}}}2
        
    endwhile
endfunction
"}}}1

"Function for Align always block {{{1
function AlignAlways()
    let idx = 0
    let tab = 0
    let sts = ''
    let busy = ''
    let else_sts = ''
    while idx < line('$')
        let idx = idx + 1
        let line = getline(idx)
        let cmts = matchstr(line,'\/\*.*\*\/') . matchstr(line,'\/\/.*')            "comments
        let line = substitute(substitute(line,'\/\*.*\*\/','',''),'\/\/.*','','')   "delete comments

        "start by always block
        if line =~ '^\s*always\s*@'
            let tab = 1
            call setline(idx,repeat(' ',4*tab).substitute(line,'^\s*','',''))
            let sts = 'if'
            let busy = 1
        endif

        "ajust only when meeting always block
        if busy == 1

            "if / case / IDLE:begin
            if line =~ '^\s*if' || (line =~ '^\s*case' || line =~':\s*begin')
                if sts == 'if'          "if follow if, tab + 1
                    let tab += 1
                    call setline(idx,repeat(' ',4*tab).substitute(line,'^\s*','',''))
                elseif sts=='end'       "if follow end, tab keep
                    call setline(idx,repeat(' ',4*tab).substitute(line,'^\s*','',''))
                endif
                let sts = 'if'

            "else , tab keep
            elseif line =~ '^\s*else'
                call setline(idx,repeat(' ',4*tab).substitute(line,'^\s*','',''))
                let sts = 'if'
                if line !~ 'begin'
                    let else_sts = 'end'
                endif

            "begin , tab keep 
            elseif line =~ '^\s*begin'
                call setline(idx,repeat(' ',4*tab).substitute(line,'^\s*','',''))
                let sts = 'if'
                let else_sts = 'end_finish'

            "end
            elseif line =~ '^\s*end'
                if else_sts == 'end' || sts == 'end' "end follow end , tab - 1
                    let tab -= 1
                    call setline(idx,repeat(' ',4*tab).substitute(line,'^\s*','',''))

                    let else_sts = 'end_finish'
                    if tab == 1
                        let busy = 0
                    end
                elseif sts == 'if'                   "end follow if , tab keep
                    call setline(idx,repeat(' ',4*tab).substitute(line,'^\s*','',''))
                endif
                let sts = 'end'

            "normal
            elseif tab > 1
                if sts == 'if'          "follow if, tab + 1
                    call setline(idx,repeat(' ',4*(tab+1)).substitute(line,'^\s*','',''))
                elseif sts == 'end'     "follow end tab keep
                    call setline(idx,repeat(' ',4*tab).substitute(line,'^\s*','',''))
                endif
            endif

        endif

    endwhile
endfunction
"}}}1

"Main Function: Format Adjust for verilog {{{1
function FormatAdjust()
    "pre-define position to place
    let s:pos_name = 32
    let s:pos_symbol = 64

    "align always block{{{2
    call AlignAlways()
    "}}}2

    "align input/output, reg/wire, localparam/parameter, delete redundant space {{{2
    let idx = 0
    while idx < line('$')
        let idx = idx + 1
        let line = getline(idx)
        let cmts = matchstr(line,'\/\*.*\*\/') . matchstr(line,'\/\/.*')            "comments
        let line = substitute(substitute(line,'\/\*.*\*\/','',''),'\/\/.*','','')   "delete comments


        "input/output port adjust {{{3
        if line =~ '\v^\s*(<input>|<output>)'
            "adjust current line
            let line = PortAdjust(line,cmts)
            call setline(idx,line)
        endif
        "}}}3

        "reg/wire adjust {{{3
        if line =~ '\v^\s*(<reg>|<wire>)'
            let results = WireRegAdjust(line,cmts)
            "adjust from current line
            call setline(idx,results[0])
            call append(idx,results[1:])
            "update index
            let idx = idx + len(results)-1 
        endif 
        "}}}3

        "localparam/parameter adjust {{{3
        if line =~ '\v^\s*(<parameter>|<localparam>)'
            let results = ParaAdjust(line,cmts)
            "adjust from current line
            call setline(idx,results[0])
            call append(idx,results[1:])
            "update index
            let idx = idx + len(results)-1
        endif
        "}}}3

        "redundant space deletion {{{3

        "delete redundant line
        if cmts == '' && line =~ '^\s*$'
            call setline(idx,'')
        endif

        "delete redundant space in the end
        let line = getline(idx)
        if line =~ '\v\s+$'
            let line = substitute(line,'\v\s+$','','')
            call setline(idx,line)
        endif
        "}}}3

    endwhile
    "}}}2

    "realign localparam/parameter{{{2
    call AlignPara()
    "}}}2

endfunction

"}}}1

endif
