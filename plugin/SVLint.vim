" SVLint.vim - lightweight, single-buffer RTL checks for Vim 9.
" :SVLint | :SVLintList | :SVLintClear | :SVLintDisable | :SVLintEnable
" Set g:svlint_show_popup = 0 for command-line messages.
" Disable individual checks, e.g. let g:svlint_rules = {'case_default': 0}
if exists('g:loaded_svlint') || &compatible
  finish
endif
let g:loaded_svlint = 1
scriptencoding utf-8
let s:save_cpo = &cpo
set cpo&vim
let s:group = 'SVLint'
let s:popup = 0

function! s:Colors() abort
  highlight default SVLintError gui=bold guifg=#ffffff guibg=#d52236 cterm=bold ctermfg=White ctermbg=DarkRed
  highlight default SVLintWarning gui=bold guifg=#161616 guibg=#ffbf24 cterm=bold ctermfg=Black ctermbg=Yellow
endfunction
call s:Colors()
sign define SVLintError text=E texthl=SVLintError
sign define SVLintWarning text=W texthl=SVLintWarning

let s:legacy = {'ifdef':'01.03','comment':'01.04a','string':'01.04b','block_match':'01.06','bracket_match':'S02','missing_semicolon':'S01','blocking_in_ff':'06.08','nonblocking_comb':'06.09','case_default':'07.01'}
let s:groups = {}
for [s:name,s:code] in items(s:legacy)
  let s:groups[s:code] = s:name
endfor
for s:code in split('G02 G03 G04 G06 03.02 G09')
  let s:groups[s:code] = 'generate_basic'
endfor
for s:code in split('05.01 05.02 05.03 M03a M03b')
  let s:groups[s:code] = 'multi_driver'
endfor
let s:groups.P08 = 'missing_semicolon'
let s:groups.S20 = 'ifdef'
let s:groups.S21 = 'ifdef'
let s:aliases = {'K04':'S14','F02':'06.02','F09':'A04','P01':'10.02','P05':'D13','G08':'03.02','S09':'01.05','S10':'01.05'}
for s:n in range(1,5)
  let s:aliases[printf('C%02d',s:n)] = 'C01–C05'
endfor
let s:warnings = split('04.03 07.09 07.01 07.03 A04 06.07 06.08 06.09 06.10 06.12 09.05 03.06 04.01 04.04 04.05 04.06 04.07 04.11 07.04 R13 05.03 M03a 05.04 05.05 05.07 05.08 05.10 05.11 06.05 06.06')

function! s:Report(ctx, rule, line, level, msg) abort
  let code = get(s:legacy,a:rule,a:rule)
  if a:level ==# 'E' | let a:ctx.errors[a:line] = 1 | endif
  let rules = a:ctx.rules
  if !get(rules,code,get(rules,get(s:groups,code,code),1)) || a:line < 1
    return
  endif
  let key = code . '/' . a:line . '/' . a:msg
  if has_key(a:ctx.seen,key) | return | endif
  let a:ctx.seen[key] = 1
  if !has_key(a:ctx.issues,a:line) | let a:ctx.issues[a:line] = [] | endif
  call add(a:ctx.issues[a:line],{'bufnr':bufnr('%'),'lnum':a:line,'type':a:level,
        \ 'rule':code,'text':a:msg . ' [' . code . ']'})
endfunction

function! s:Flag(p, i, code, msg) abort
  let level = index(s:warnings,a:code) >= 0 ? 'W' : 'E'
  call s:Report(a:p.c,a:code,get(a:p.lines,a:i,0),level,a:msg)
endfunction

" Strip comments and quoted strings before looking at operators or keywords.
function! s:Clean(c, raw, n) abort
  let p = 0
  let out = ''
  while 1
    if a:c.comment
      let end = matchend(a:raw, '\*/', p)
      if end < 0
        return out
      endif
      let a:c.comment = 0
      let p = end
      let out .= ' '
    elseif a:c.quote
      let end = matchend(a:raw, '^\%([^"\\]\|\\.\)*"', p)
      if end < 0
        if a:raw !~# '\\$'
          call s:Report(a:c, 'string', a:c.quote, 'E', '字符串缺少结束双引号')
          let a:c.quote = 0
          let a:c.broken[a:n] = 1
        endif
        return out . ' __sv_string__ '
      endif
      let p = end
      let a:c.quote = 0
      let out .= ' __sv_string__ '
    else
      let pos = match(a:raw, '//\|/\*\|"\|\\\S', p)
      if pos < 0
        return out . strpart(a:raw, p)
      endif
      let out .= strpart(a:raw, p, pos-p)
      let pair = strpart(a:raw, pos, 2)
      if pair ==# '//'
        return out
      elseif pair ==# '/*'
        let a:c.comment = a:n
        let p = pos+2
      elseif pair[0] ==# '"'
        let a:c.quote = a:n
        let p = pos+1
      else
        let out .= 'escaped_id'
        let p = matchend(a:raw, '\S\+', pos)
      endif
    endif
  endwhile
endfunction

let s:pairs = {'module':'endmodule', 'macromodule':'endmodule', 'begin':'end',
      \ 'case':'endcase', 'casex':'endcase', 'casez':'endcase', 'randcase':'endcase',
      \ 'generate':'endgenerate', 'function':'endfunction', 'task':'endtask',
      \ 'package':'endpackage', 'interface':'endinterface', 'class':'endclass',
      \ 'fork':'join', 'program':'endprogram', 'covergroup':'endgroup'}
let s:braces = {'(':')', '[':']', '{':'}'}
let s:token = '\C[][(){}]\|\<\%(' . join(keys(s:pairs) + values(s:pairs) +
      \ ['default','join_any','join_none'], '\|') . '\)\>'

function! s:Close(c, stack, key, n, rule) abort
  let i = len(a:stack)-1
  while i >= 0 && a:stack[i].end !=# a:key
    let i -= 1
  endwhile
  if i < 0
    if a:rule ==# 'bracket_match' && !empty(a:stack)
      let start = remove(a:stack,-1)
      call s:Report(a:c,a:rule,a:n,'E','括号不匹配，应为 '.start.end.'，起始于第 '.start.n.' 行')
      return
    endif
    call s:Report(a:c, a:rule, a:n, 'E', '多余或不匹配的 ' . a:key)
    return
  endif
  while len(a:stack)-1 > i
    let lost = remove(a:stack, -1)
    call s:Report(a:c, a:rule, lost.n, 'E', lost.key . ' 缺少 ' . lost.end)
  endwhile
  let entry = remove(a:stack, -1)
  if a:key ==# 'endcase' && entry.key !=# 'randcase' && !get(entry,'default',0)
    call s:Report(a:c, 'case_default', entry.n, 'W', 'case 未设置 default 分支')
  endif
endfunction

function! s:Structure(c, line, n) abort
  let p = 0
  while 1
    let [k, start, p] = matchstrpos(a:line, s:token, p)
    if start < 0 | break | endif
    let before = strpart(a:line, 0, start)
    if before =~# '[`$]$' | continue | endif
    let item = {'key': k, 'n': a:n}
    if has_key(s:braces, k)
      let item.end = s:braces[k]
      call add(a:c.brackets, item)
    elseif k =~# '[])}]'
      call s:Close(a:c, a:c.brackets, k, a:n, 'bracket_match')
    elseif k ==# 'default'
      if !empty(a:c.blocks) && a:c.blocks[-1].end ==# 'endcase' && strpart(a:line,p) !~# '^\s*\%(disable\|clocking\)\>'
        let a:c.blocks[-1].default = 1
      endif
    elseif has_key(s:pairs, k)
      if (k ==# 'fork' && before =~# '\<\%(disable\|wait\)\s*$')
            \ || (k =~# '^\%(function\|task\|class\|interface\|module\)$' && before =~# '\<\%(extern\|typedef\|pure\|import\|export\|modport\)\>')
            \ || (k ==# 'interface' && (before =~# '\<virtual\>' || strpart(a:line,p) =~# '^\s*class\>'))
            \ || (k ==# 'case' && before =~# '\<rand\s*$')
        continue
      endif
      let item.end = s:pairs[k]
      call add(a:c.blocks, item)
    else
      call s:Close(a:c, a:c.blocks, k =~# '^join' ? 'join' : k, a:n, 'block_match')
    endif
  endwhile
endfunction



let s:id = '^[A-Za-z_][A-Za-z0-9_$]*$'
let s:tokpat = '\C[A-Za-z_$][A-Za-z0-9_$]*\|\d[0-9_]*\|===\|!==\|<<<\|>>>\|<<\|>>\|<=\|>=\|==\|!=\|++\|--\|+=\|-=\|+:\|-:\|::\|&&\|||\|\S'
let s:types = split('input output inout wire logic reg bit integer int genvar parameter localparam')
let s:keywords = split('always and assign automatic begin buf bufif0 bufif1 case casex casez cell cmos config deassign default defparam design disable edge else end endcase endconfig endfunction endgenerate endmodule endprimitive endspecify endtable endtask event for force forever fork function generate genvar highz0 highz1 if ifnone incdir include initial inout input instance integer join large liblist library localparam macromodule medium module nand negedge nmos nor noshowcancelled not notif0 notif1 or output parameter pmos posedge primitive pull0 pull1 pulldown pullup rcmos real realtime reg release repeat rnmos rpmos rtran rtranif0 rtranif1 scalared showcancelled signed small specify specparam strong0 strong1 supply0 supply1 table task time tran tranif0 tranif1 tri tri0 tri1 triand trior trireg unsigned use vectored wait wand weak0 weak1 while wire wor xnor xor')
let s:svkeys = split('always_ff always_comb always_latch priority unique unique0 logic enum typedef int class interface package struct union virtual bit return ref import export final property sequence assert assume cover program rand randc clocking inside tagged packed local static void this new extends string byte longint shortint timeunit timeprecision foreach break continue modport')
let s:ops = split('+ - * / % & | ^ && || == != === !== > >= < <= << >> >>> <<< ~ !')
let s:base = {'b':2,'o':8,'d':10,'h':16}
let s:valid = {'b':'^[01xz?]\+$','o':'^[0-7xz?]\+$','h':'^[0-9a-fxz?]\+$','d':'^\%(\d\+\|[xz?]\)$'}

" Numeric tokens are normalized separately from casts, assignment patterns
" and unbased SV fill literals. Never pass RTL strings to eval().
function! s:Literal(p, i) abort
  let t = a:p.t
  let i = a:i
  let sized = i > 0 && t[i-1] =~# '^\d' && !has_key(a:p.lit,i-1)
  let b = tolower(t[i+1])
  if b =~# '^[01xz]$' && !sized | return | endif
  if b !~# '^[a-z]' | return | endif
  let signed = b[0] ==# 's'
  let base = strpart(b,signed,1)
  let digits = strpart(b,1+signed)
  let last = i+1
  if empty(digits) && t[i+2] =~? '^[0-9a-fxz?]'
    let last += 1
    let digits = t[last]
  endif
  while t[last+1] ==# '?' && a:p.pos[last+1] == a:p.pos[last]+strlen(t[last]) && a:p.lines[last+1] == a:p.lines[last]
    let last += 1
    let digits .= '?'
    if t[last+1] =~? '^[0-9a-fxz_]\+$' && a:p.pos[last+1] == a:p.pos[last]+1
      let last += 1
      let digits .= t[last]
    endif
  endwhile
  for mark in range(i+1,last)
    let a:p.literalEnd[mark] = 1
  endfor
  let w = sized ? str2nr(substitute(t[i-1],'_','','g')) : -1
  let digits = tolower(substitute(digits,'_','','g'))
  let a:p.lit[i-sized] = {'value':-1,'w':w,'signed':signed,'next':last+1}
  if w == 0
    call s:Flag(a:p,i,'C06','常量的显式位宽不能为零')
  elseif empty(digits) && t[i+2] ==# '-'
    call s:Flag(a:p,i,'C09','负号应写在整个定宽常量之前')
  elseif !has_key(s:base,base) || digits !~# s:valid[base]
    call s:Flag(a:p,i,'C01–C05','进制或常量数字非法，请检查 '.join(t[i-sized:last],''))
  elseif digits !~# '[xz?]'
    let v = substitute(digits,'^0\+','','')
    let radix = s:base[base]
    if strlen(v) <= {2:62,8:20,10:18,16:15}[radix]
      let a:p.lit[i-sized].value = str2nr(v,radix)
    endif
    if !signed && w > 0 && !empty(v)
      let bits = base ==# 'd' ? -1 : (strlen(v)-1)*{2:1,8:3,16:4}[radix]+strlen(printf('%b',str2nr(v[0],radix)))
      if bits > w || (base ==# 'd' && w < 63 && (a:p.lit[i-sized].value >= (1 << w) || (strlen(v)>18 && w<=59)))
        call s:Flag(a:p,i,'04.03','字面量超出 '.w.' 位，高位将被截断')
      endif
    endif
  endif
endfunction

" All ranges in the parser are half-open [start, stop).
function! s:Parts(p, start, stop, sep) abort
  let parts = []
  let i = a:start
  let first = i
  while i < a:stop
    if a:p.t[i] ==# a:sep
      call add(parts,[first,i])
      let first = i+1
    endif
    let i = get(a:p.pair,i,i)+1
  endwhile
  if first < a:stop || !empty(parts) | call add(parts,[first,a:stop]) | endif
  return parts
endfunction

function! s:Num(p, i, stop) abort
  let i = a:i
  let neg = a:p.t[i] ==# '-'
  let i += neg
  if a:stop == i+1 && a:p.t[i] =~# '^\d\{1,9}$'
    return (neg ? -1 : 1)*str2nr(a:p.t[i])
  endif
  let x = get(a:p.lit,i,{})
  if !empty(x) && x.next == a:stop && !x.signed && x.value >= 0 && (x.w < 0 || x.w >= 63 || x.value < (1 << x.w))
    return neg ? -x.value : x.value
  endif
  if !neg && a:stop == i+1 && has_key(a:p.const,a:p.t[i])
    return a:p.const[a:p.t[i]]
  endif
  return v:null
endfunction

function! s:Bounds(p, i, stop, decl) abort
  let t = a:p.t
  let i = a:i
  let dims = []
  while i < a:stop && t[i] ==# '['
    let j = get(a:p.pair,i,-1)
    if j <= i || j >= a:stop | return [-1,[]] | endif
    let part = t[i+1:j-1]
    let colon = match(part,'^\%(:\|+:\|-:\)$')
    let k = colon < 0 ? j : i+1+colon
    let x = s:Num(a:p,i+1,k)
    let y = colon < 0 ? x : s:Num(a:p,k+1,j)
    if a:decl && colon < 0 && x isnot v:null && x>0
      let y = x-1
      let x = 0
    elseif colon >= 0 && t[k] !=# ':'
      if y is v:null || y<=0 || x is v:null
        let y = v:null
      else
        let y = x + (t[k] ==# '+:' ? 1 : -1)*(y-1)
      endif
    endif
    call add(dims, x is v:null || y is v:null ? [] : [x,y])
    let i = j+1
  endwhile
  return [i,dims]
endfunction

function! s:Reset(p) abort
  for name in split('decls shadow writes reported instances types const calls')
    let a:p[name] = {}
  endfor
  let a:p.nonansi = 0
  let a:p.portScope = 0
  let a:p.uses = []
  let a:p.enumNames = {}
  let a:p.headerPairs = []
  let a:p.headerNames = {}
  let a:p.refs = []
  let a:p.complete = 0
endfunction

let s:directions = ['input','output','inout','ref']
let s:netKinds = split('wire tri tri0 tri1 supply0 supply1 wand wor uwire triand trior trireg')

" Ignore gaps where an omitted macro or conditional branch could supply syntax.
function! s:Opaque(p, first, last) abort
  for n in a:p.c.opaque
    if n > a:last | break | endif
    if n >= a:first | return 1 | endif
  endfor
  return 0
endfunction

function! s:PortComma(p, prev, next) abort
  if !s:Opaque(a:p,a:p.lines[a:prev],a:p.lines[a:next])
    call s:Flag(a:p,a:prev,'P10','端口之间缺少逗号（'.a:p.t[a:prev].' 与 '.a:p.t[a:next].' 之间）')
  endif
endfunction

" Recover at a new direction, or after a name with an unambiguous type.
" An SV pair like 'input my_type data' may be a user-defined type.
function! s:PortDeclParts(p, parts, header) abort
  let t = a:p.t
  let out = []
  for [l,r] in a:parts
    " A misplaced parameter has already been isolated and diagnosed by S23.
    if index(['parameter','localparam'],t[l])>=0
      call add(out,[l,r])
      continue
    endif
    let i = l
    let named = 0
    let typed = !a:p.sv
    let init = 0
    while i < r
      let x = t[i]
      let dir = index(s:directions,x)>=0 && (a:p.sv || x!=# 'ref')
      let adjacent = named && !init && !dir && x =~# s:id &&
            \ (typed || (has_key(a:p.headerNames,t[i-1]) && has_key(a:p.headerNames,x)))
      if i>l && ((dir && a:header) || adjacent)
        call s:PortComma(a:p,i-1,i)
        call add(out,[l,i])
        let l = i
        let named = 0
        let typed = adjacent || !a:p.sv
        let init = 0
      endif
      if x==# '='
        let init = 1
      elseif !init && !dir
        if !named && (x==# '[' || index(['logic','reg','bit','int','integer','signed','unsigned'],x)>=0)
          let typed = 1
        elseif x =~# s:id && x!=# 'var' && index(s:netKinds,x)<0
          let named = 1
        elseif x==# '::' || x==# '.'
          let init = 1
        endif
      endif
      let i = get(a:p.pair,i,i)+1
    endwhile
    call add(out,[l,r])
  endfor
  return out
endfunction

" port: 0 body, 1 module ports, 2 module parameters.
function! s:Decl(p, parts, port) abort
  if empty(a:parts) | return | endif
  let t = a:p.t
  let dir = ''
  let kind = a:port==2 ? 'wire' : ''
  let param = a:port==2 ? 'parameter' : ''
  let signed = 0
  let packed = []
  let parts = a:parts
  if a:port==1 || (!a:port && a:p.nonansi && index(s:directions,t[parts[0][0]])>=0)
    let parts = s:PortDeclParts(a:p,parts,a:port==1)
  endif
  for [i,end] in parts
    let firstToken = i
    if i >= end
      if !a:port | call s:Flag(a:p,i-1,'S17','声明列表末尾多出逗号') | endif
      continue
    endif
    if index(s:types,t[i]) >= 0 || has_key(a:p.types,t[i])
      if index(['input','output','inout'],t[i])>=0
        let dir = t[i]
        let i += 1
        let param = ''
      endif
      if i<end && (t[i] ==# 'parameter' || t[i] ==# 'localparam')
        let dir = ''
        let param = t[i]
        let i += 1
      endif
      let kind = 'wire'
      if t[i] ==# 'var' | let i += 1 | let kind = 'logic' | endif
      if i<end && (index(s:types,t[i])>=0 || has_key(a:p.types,t[i]))
        let kind = t[i]
        let i += 1
        if kind ==# 'wire' && index(['logic','bit','reg'],t[i])>=0 | let i += 1 | endif
      endif
      let signed = t[i] ==# 'signed' || (index(['integer','int'],kind)>=0 && t[i] !=# 'unsigned')
      if index(['signed','unsigned'],t[i])>=0 | let i += 1 | endif
      let first = i
      let [i,packed] = s:Bounds(a:p,i,end,1)
      if i < 0 | let a:p.portScope=0 | return | endif
      if i>first | call s:CollectNames(a:p,first,i,'D14',{}) | endif
      for j in range(first,i-1)
        if get(get(a:p.decls,t[j],{}),'dir','') ==# 'input' && index(t[first:i-1],'(')<0
          call s:Flag(a:p,j,'03.01','固定声明范围不能依赖输入 '.t[j])
          break
        endif
      endfor
    endif
    if empty(kind) || i>=end || t[i] !~# s:id || t[i] ==# 'escaped_id'
      if a:port && (i>=end || t[i]==# '=') && !a:p.uncertain
        call s:Flag(a:p,firstToken,'S23',a:port==2 ? '参数声明缺少参数名' : '端口声明缺少端口名')
      else
        let a:p.portScope = 0
      endif
      let a:p.complete = 0
      continue
    endif
    let name = t[i]
    if index(s:keywords,name)>=0 || (a:p.sv && index(s:svkeys,name)>=0)
      call s:Flag(a:p,i,'01.07',name.' 是保留字，不能作为普通声明名')
      continue
    endif
    let [j,unpacked] = s:Bounds(a:p,i+1,end,1)
    if j < 0 || (j<end && t[j] !=# '=')
      let a:p.portScope = 0
      let a:p.complete = 0
      continue
    endif
    let actual = empty(param) ? kind : param
    if j>i+1 | call s:CollectNames(a:p,i+1,j,'D14',{}) | endif
    let d = {'kind':actual,'dir':dir,'signed':signed,'dims':unpacked+packed,'array':unpacked,
          \ 'w':empty(packed) ? (index(['integer','int'],kind)>=0 ? 32 : 1) :
          \ (len(packed)==1 && !empty(packed[0]) ? abs(packed[0][0]-packed[0][1])+1 : 0),
          \ 'idx':i,'read':0,'write':j<end}
    if has_key(a:p.decls,name)
      let old = a:p.decls[name]
      " In a non-ANSI port list, direction and storage may be split.
      if a:p.nonansi && empty(old.dir)!=empty(dir) && old.dims ==# d.dims
            \ && (empty(dir) ? old.kind : actual)==# 'wire'
            \ && index(['reg','logic','wire'],empty(dir) ? actual : old.kind)>=0
            \ && !get(old,'merged',0)
        if empty(dir)
          let d.dir = old.dir
        else
          let d.kind = old.kind
        endif
        let d.read = old.read
        let d.write = d.write || old.write
        let d.signed = d.signed || old.signed
        let d.merged = 1
      else
        call s:Flag(a:p,i,'02.01',name.' 重复声明，首次在第 '.a:p.lines[old.idx].' 行')
        let a:p.shadow[name] = 1
        continue
      endif
    endif
    let a:p.decls[name] = d
    if j<end
      if j+1==end || (index(s:ops,t[end-1])>=0 && !has_key(a:p.literalEnd,end-1))
        call s:Flag(a:p,j,'01.05','声明初始化缺少操作数')
      endif
      if actual ==# 'localparam' && empty(packed) && !signed
        let value = s:Num(a:p,j+1,end)
        if value isnot v:null | let a:p.const[name] = value | endif
      endif
      call s:CollectNames(a:p,j+1,end,'D14',{})
      call s:Expr(a:p,j+1,end,{})
    endif
  endfor
endfunction

function! s:Drive(p, i, stop, proc) abort
  let t = a:p.t
  let name = t[a:i]
  if has_key(a:p.shadow,name) || has_key(get(a:proc,'locals',{}),name)
        \ || !has_key(a:p.decls,name) || name ==# 'escaped_id' | return | endif
  let decl = a:p.decls[name]
  if index(['wire','logic','reg','bit'],decl.kind) < 0 | return | endif
  let [op,sel] = s:Bounds(a:p,a:i+1,a:stop,0)
  if op < 0 || op+1 >= a:stop || index(['=','<='],t[op]) < 0 || len(sel)>len(decl.dims) | return | endif
  let net = decl.kind ==# 'wire'
  let cont = a:proc.kind ==# 'assign'
  if net && !cont | return | endif
  if net && join(t[op+1:a:stop-1],'') =~? "'s\\=[bohd]\\=[0-9a-f_x]*[z?]" | return | endif
  if index(sel,[])>=0 || index(decl.dims,[])>=0 | return | endif
  let area = []
  for j in range(len(decl.dims))
    let [l,r] = decl.dims[j]
    let [x,y] = get(sel,j,[l,r])
    if min([x,y]) < min([l,r]) || max([x,y]) > max([l,r]) | return | endif
    call add(area,[min([x,y]),max([x,y])])
  endfor
  let n = a:p.lines[a:i]
  if !has_key(a:p.writes,name) | let a:p.writes[name] = [] | endif
  let writers = a:p.writes[name]
  for w in writers
    if w.proc.id == a:proc.id
      if w.area ==# area | return | endif
      continue
    endif
    let overlap = name
    for j in range(len(area))
      let lo = max([area[j][0], w.area[j][0]])
      let hi = min([area[j][1], w.area[j][1]])
      if lo > hi
        let overlap = ''
        break
      endif
      let overlap .= lo == hi ? '['.lo.']' : '['.hi.':'.lo.']'
    endfor
    if empty(overlap) | continue | endif
    let level = net || (a:proc.kind ==# 'always' && w.proc.kind ==# 'always') ? 'W' : 'E'
    let key = name . ':' . a:proc.id
    if !has_key(a:p.reported,key)
      let code = net ? 'M03a' : level ==# 'W' ? '05.03' :
            \ cont && w.proc.kind ==# 'assign' ? 'M03b' : cont || w.proc.kind ==# 'assign' ? '05.02' : '05.01'
      call s:Report(a:p.c,code,n,level,printf('%s 多驱动，%s 与第 %d 行的 %s 重叠',overlap,a:proc.kind,w.n,w.proc.kind))
      let a:p.reported[key] = 1
    endif
    break
  endfor
  call add(writers,{'proc':a:proc,'area':area,'n':n})
endfunction

function! s:GenHeader(p, i, close) abort
  let t = a:p.t
  let n = a:p.lines[a:i]
  let h = t[a:i+2:a:close-1]
  if t[a:i] !=# 'for'
    if len(h) == 1 && has_key(a:p.decls,h[0]) && index(['wire','reg','logic','integer','int','bit'],a:p.decls[h[0]].kind)>=0
      call s:Report(a:p.c,t[a:i] ==# 'case' ? 'G09' : '03.02',n,'E','生成条件必须是常量，'.h[0].' 是运行时信号')
    endif
    return
  endif
  let inline = get(h,0,'') ==# 'genvar'
  if index(['int','integer','logic','reg','bit'],get(h,0,'')) >= 0
    call s:Report(a:p.c,'G04',n,'E','生成循环变量必须使用 genvar，不能使用 '.h[0])
    return
  endif
  if inline | call remove(h,0) | endif
  if len(h)<5 || h[0] !~# s:id || h[1] !=# '=' || count(h,';') != 2 | return | endif
  let var = h[0]
  if !inline && has_key(a:p.decls,var) && a:p.decls[var].kind !=# 'genvar'
    call s:Report(a:p.c,'G04',n,'E','生成循环变量 '.var.' 必须声明为 genvar')
  endif
  let j = index(h,';',index(h,';')+1)+1
  if index(['++','--'],get(h,j,'')) >= 0 | let j += 1 | endif
  let step = get(h,j,'')
  if step =~# s:id && step !=# var
    call s:Report(a:p.c,'G06',n,'E','生成循环初始化变量 '.var.' 与步进变量 '.step.' 不一致')
  endif
endfunction



function! s:Type(p,i,end) abort
  let t = a:p.t
  let k = t[a:i+1]
  let j = index(t,'{',a:i+2)
  if j < 0 || j>=a:end || get(a:p.pair,j,0)!=a:end-2 | return | endif
  let info = {'kind':k,'fields':{}}
  if k ==# 'struct'
    for [l,r] in s:Parts(a:p,j+1,a:end-2,';')
      for [x,y] in s:Parts(a:p,l,r,',')
        if y<=x || t[y-1] !~# s:id | return | endif
        let info.fields[t[y-1]] = 1
      endfor
    endfor
  elseif k ==# 'enum'
    let val = 0
    for [l,r] in s:Parts(a:p,j+1,a:end-2,',')
      if r>l+1 | let val = s:Num(a:p,l+2,r) | endif
      if val is v:null | return | endif
      if has_key(info.fields,val)
        call s:Flag(a:p,l,'02.05',t[l].' 与 '.info.fields[val].' 的枚举编码重复')
      endif
      let a:p.enumNames[t[l]] = 1
      let info.fields[val] = t[l]
      let val += 1
    endfor
  else
    return
  endif
  let a:p.types[t[a:end-1]] = info
endfunction

function! s:Width(p,i,end) abort
  let name = a:p.t[a:i]
  if a:end == a:i+1 && has_key(a:p.decls,name) && !has_key(a:p.shadow,name)
    let d = a:p.decls[name]
    if empty(d.array) && index(['logic','bit','wire','reg','int','integer'],d.kind)>=0
      return [d.w,d.signed]
    endif
  endif
  let lit = get(a:p.lit,a:i,{})
  if !empty(lit) && lit.next == a:end && lit.w > 0
    return [lit.w,lit.signed]
  endif
  if has_key(a:p.decls,name) && a:p.t[a:i+1] ==# '[' && empty(a:p.decls[name].array)
    let [j,dims] = s:Bounds(a:p,a:i+1,a:end,0)
    if j == a:end && len(dims)==1 && !empty(dims[0])
      return [abs(dims[0][0]-dims[0][1])+1,0]
    endif
  endif
  return [0,0]
endfunction

function! s:Select(p,i,proc) abort
  let t = a:p.t
  let d = a:p.decls[t[a:i]]
  let i = a:i+1
  let z = 0
  while t[i] ==# '[' && z<len(d.dims) && has_key(a:p.pair,i)
    let j = a:p.pair[i]
    let part = t[i+1:j-1]
    let colon = match(part,'^\%(:\|+:\|-:\)$')
    let k = i+1+colon
    let indexed = colon>=0 && t[k] !=# ':'
    if index(part,'?')>=0 || index(part,'(')>=0 | return | endif
    if colon>=0
      let rhs = s:Num(a:p,k+1,j)
      let runtime = 0
      for x in (indexed ? t[k+1:j-1] : part)
        if has_key(a:p.decls,x) && index(['genvar','parameter','localparam'],a:p.decls[x].kind)<0 && !has_key(get(a:proc,'locals',{}),x)
          let runtime = 1
        endif
      endfor
      if indexed && (runtime || (rhs isnot v:null && rhs<=0))
        call s:Flag(a:p,i,'03.05','索引切片宽度必须是正的常量')
        return
      elseif !indexed && runtime
        call s:Flag(a:p,i,'03.04','普通切片边界必须是常量，可使用固定宽度的 +: 或 -:')
        return
      endif
    endif
    let [next,bounds] = s:Bounds(a:p,i,j+1,0)
    if !empty(d.dims[z]) && !empty(bounds) && !empty(bounds[0])
      let [l,r] = d.dims[z]
      let [x,y] = bounds[0]
      if !indexed && x!=y && (x<y)!=(l<r)
        call s:Flag(a:p,i,'03.03','切片方向与声明 ['.l.':'.r.'] 相反')
      elseif min([x,y])<min([l,r]) || max([x,y])>max([l,r])
        call s:Flag(a:p,i,'03.06',t[a:i].join(t[i:j],'').' 超出声明范围 ['.l.':'.r.']')
      endif
    endif
    let z += 1
    let i = j+1
  endwhile
endfunction

function! s:Expr(p,l,r,proc) abort
  let t = a:p.t
  let refs = {}
  if a:l>=a:r | return refs | endif
  let locals = get(a:proc,'locals',{})
  for i in range(a:l,a:r-1)
    let name = t[i]
    if (name ==# '/' || name ==# '%') && i+1<a:r
      let last = get(get(a:p.lit,i+1,{}),'next',i+2)
      if s:Num(a:p,i+1,last) is# 0
        call s:Flag(a:p,i,'R13','除数为常量零')
      endif
    endif
    if has_key(a:p.literalEnd,i) || name !~# s:id || (i>0 && index(['.','::',"'"],t[i-1])>=0) | continue | endif
    if t[i+1] ==# '(' && has_key(a:p.pair,i+1)
      if name[0] !=# '$' | let a:p.complete=0 | endif
      call add(a:p.refs,i)
    endif
    if !has_key(a:p.decls,name) || has_key(locals,name) | continue | endif
    let d = a:p.decls[name]
    let d.read = 1
    let refs[name] = 1
    if t[i+1] ==# '['
      call s:Select(a:p,i,a:proc)
    elseif t[i+1] ==# '.' && has_key(a:p.types,d.kind)
      let info = a:p.types[d.kind]
      if info.kind ==# 'struct' && t[i+2] =~# s:id && !has_key(info.fields,t[i+2])
        call s:Flag(a:p,i,'02.04',d.kind.' 中没有成员 '.t[i+2])
      endif
    endif
  endfor
  if a:r-a:l == 3 && index(['&','|','^','==','!=','===','!==','>','<','>=','<='],t[a:l+1])>=0
    let [x,sx] = s:Width(a:p,a:l,a:l+1)
    let [y,sy] = s:Width(a:p,a:l+2,a:r)
    let bitop = index(['&','|','^'],t[a:l+1])>=0
    if x && y && x!=y && !sx && !sy
      call s:Flag(a:p,a:l+1,bitop?'04.04':'04.06',printf('%s 两侧位宽不同（%d 和 %d 位）',t[a:l+1],x,y))
    elseif !bitop && x && x==y && sx!=sy && index(['>','<','>=','<='],t[a:l+1])>=0
      call s:Flag(a:p,a:l+1,'04.07','关系比较混用有符号与无符号操作数')
    endif
  endif
  return refs
endfunction

function! s:Checks(p,i,op,end,proc) abort
  let t = a:p.t
  let name = t[a:i]
  let l = a:op+1
  let r = a:end
  if l>=r || (index(s:ops,t[r-1])>=0 && !has_key(a:p.literalEnd,r-1))
    call s:Flag(a:p,a:op,'01.05','赋值表达式缺少操作数')
    return
  endif
  while t[l] ==# '(' && get(a:p.pair,l,-1)==r-1
    let l += 1
    let r -= 1
  endwhile
  let refs = s:Expr(a:p,l,r,a:proc)
  if index(t[l : r-1],'?')>=0
    let balance = 0
    for j in range(l,r-1)
      if t[j]==# '?' && !has_key(a:p.literalEnd,j) | let balance += 1 | endif
      if t[j]==# ':' && balance | let balance -= 1 | endif
    endfor
    if balance>0 && index(t[l : r-1],'{')<0
      call s:Flag(a:p,l,'S15','条件表达式缺少 : 及否定分支')
    elseif r-l==5 && t[l+1]==# '?' && t[l+3]==# ':'
      let [x,sx] = s:Width(a:p,l+2,l+3)
      let [y,sy] = s:Width(a:p,l+4,r)
      if x && y && x!=y && !sx && !sy
        call s:Flag(a:p,l,'04.05',printf('条件的两个结果位宽不同（%d 和 %d 位）',x,y))
      endif
    endif
  endif
  let cont = a:proc.kind ==# 'assign'
  let local = has_key(get(a:proc,'locals',{}),name)
  let d = local ? {} : get(a:p.decls,name,{})
  if !empty(d)
    let d.write = 1
    if t[a:i+1] ==# '['
      call s:Select(a:p,a:i,a:proc)
      call s:Expr(a:p,a:i+1,a:op,a:proc)
    elseif t[a:i+1] ==# '.'
      call s:Expr(a:p,a:i,a:op,a:proc)
    endif
    if !cont && d.kind ==# 'wire'
      call s:Flag(a:p,a:i,'02.08','普通过程赋值不能写网络 '.name)
      return
    elseif index(['parameter','localparam'],d.kind)>=0
      call s:Flag(a:p,a:i,'02.09','不能写入参数 '.name)
      return
    elseif cont && d.dir==# 'input' && d.kind==# 'wire'
      call s:Flag(a:p,a:i,'05.11','模块内部驱动输入网络 '.name)
    endif
    if get(get(a:p.types,d.kind,{}),'kind','')==# 'enum' && a:op==a:i+1
          \ && ((l+1==r && t[l]=~# '^\d') || get(get(a:p.lit,l,{}),'next',-1)==r)
      call s:Flag(a:p,l,'02.06','不能直接把普通整数赋给枚举 '.name)
    endif
    let other = get(a:p.decls,t[l],{})
    if len(d.array)==1 && len(get(other,'array',[]))==1 && a:op==a:i+1 && l+1==r
      let x = d.array[0]
      let y = other.array[0]
      if !empty(x) && !empty(y) && abs(x[0]-x[1])!=abs(y[0]-y[1])
        call s:Flag(a:p,a:i,'02.07','非打包数组元素数量不同')
      endif
    endif
    let [w,sg] = s:Width(a:p,a:i,a:op)
    let [v,sv] = s:Width(a:p,l,r)
    if w>0 && v>w && !sg && !sv && index(t[l : r-1],'[')<0
      call s:Flag(a:p,a:i,'04.01',printf('%s 赋值从 %d 位截到 %d 位，丢弃高 %d 位',name,v,w,v-w))
    elseif w>0 && r-l==3 && index(['<<','>>'],t[l+1])>=0
      let [left,sign] = s:Width(a:p,l,l+1)
      let amt = s:Num(a:p,l+2,r)
      if left==w && !sign && amt isnot v:null && amt>=w
        call s:Flag(a:p,l,'04.11',printf('%d 位数据移位 %d 位，原位全部移出',w,amt))
      endif
    endif
  endif
  if cont || local || a:proc.kind !~# '^always' | return | endif
  let op = t[a:op]
  let key = join(t[a:i:a:op-1],'')
  let style = get(a:proc,'style','')
  if has_key(a:proc.ops,key) && a:proc.ops[key]!=#op && key !~# '\[\h'
    if !has_key(a:proc.mixed,key)
      call s:Flag(a:p,a:i,'06.10',key.' 在同一过程中混用阻塞和非阻塞赋值')
      let a:proc.mixed[key] = 1
    endif
  elseif (style==# 'ff' && op==# '=') || (style==# 'comb' && op==# '<=')
    call add(a:proc.styles,[key,a:i])
  endif
  let a:proc.ops[key] = op
  if get(a:proc,'body',-1)==a:i && a:proc.kind==# 'always' && a:op==a:i+1
        \ && join(t[l : r-1]) !~# '[@#$(\[]' && t[a:op+1]!=# '#'
    if !a:proc.events && !get(a:proc,'delay',0)
      call s:Flag(a:p,a:i,'06.12','普通 always 中没有事件或时间等待，可能形成零时间循环')
    elseif op==# '=' && has_key(a:proc,'sens') && !empty(d)
      for x in keys(refs)
        if !has_key(a:proc.sens,x) && index(['parameter','localparam'],a:p.decls[x].kind)<0
          call s:Flag(a:p,a:i,'06.05','敏感列表缺少 '.x)
        endif
      endfor
      for x in keys(a:proc.sens)
        if !has_key(refs,x) && has_key(a:p.decls,x)
          call s:Flag(a:p,a:i,'06.06','敏感列表中的 '.x.' 未被读取')
        endif
      endfor
    endif
  endif
endfunction


" D14 checks ordinary RTL expressions. Only P09 checks port actuals.
" An empty code preserves the read/write exclusions of opaque connections.
function! s:CollectNames(p, l, r, code, locals) abort
  let t = a:p.t
  let connection = a:code!=# 'D14'
  if a:l>=a:r || (!connection && !a:p.portScope) | return | endif
  let skip = a:l
  for i in range(a:l,a:r-1)
    if i<skip | continue | endif
    let x = t[i]
    if x==# '(' && t[i+1]==# '*'
      let skip = s:AfterAttributes(a:p,i)
      continue
    endif
    if x !~# s:id || has_key(a:p.literalEnd,i) || x==# 'escaped_id' || x==# '__sv_string__'
          \ || (i>a:l && index(['.','::',"'"],t[i-1])>=0)
          \ || index(['::','(',"'"],t[i+1])>=0
      continue
    endif
    " Pattern keys, time units and exponents are not signal references.
    if (i>a:l && t[i+1]==# ':' && index(['{',','],t[i-1])>=0)
          \ || (i>a:l && t[i-1]=~# '^\d' && x=~# '^\%([munpf]\?s\|[eE][0-9_]*\)$')
      continue
    endif
    if connection | let a:p.shadow[x] = 1 | endif
    if empty(a:code) || !a:p.portScope || has_key(a:p.decls,x) || has_key(a:locals,x)
          \ || index(s:keywords,x)>=0 || (a:p.sv && index(s:svkeys,x)>=0)
      continue
    endif
    let after = i+1
    while after<a:r && t[after]==# '[' && has_key(a:p.pair,after)
      let after = a:p.pair[after]+1
    endwhile
    if after<a:r && t[after]==# '.' | continue | endif
    if a:p.sv && index(['null','this','super','default','inside','with','type','iff','matches','tagged','shortreal'],x)>=0
      continue
    endif
    call add(a:p.uses,[i,a:code])
  endfor
endfunction

function! s:Ports(p,l,r,param,gen) abort
  let t = a:p.t
  let names = {}
  let style = ''
  let code = !a:param && !a:gen ? 'P09' : ''
  for [i,j] in s:Parts(a:p,a:l,a:r,',')
    let mode = t[i]==# '.' ? 'named' : 'pos'
    if !empty(style) && style!=#mode
      call s:Flag(a:p,i,'P03','同一连接表混用了位置和命名关联')
      return
    endif
    let style = mode
    if mode==# 'pos'
      call s:CollectNames(a:p,i,j,code,{})
      continue
    endif
    while i<j && t[i]==# '.'
      let x = t[i+1]
      if x==# '*'
        let a:p.complete=0
        let next = i+2
      elseif x =~# s:id
        if has_key(names,x)
          call s:Flag(a:p,i,a:param?'P02':'10.02',(a:param?'参数 ':'端口 ').x.' 重复绑定，首次在第 '.names[x].' 行')
        endif
        let names[x] = a:p.lines[i]
        if t[i+2]==# '('
          let close = get(a:p.pair,i+2,j)
          if close>=j | break | endif
          call s:CollectNames(a:p,i+3,close,code,{})
          let next = close+1
        else
          " SystemVerilog .name is a connection, .name() is open.
          call s:CollectNames(a:p,i+1,i+2,a:p.sv ? code : '',{})
          let next = i+2
        endif
      else
        break
      endif
      if a:param || next>=j || t[next]!=# '.' | break | endif
      call s:PortComma(a:p,next-1,next+1)
      let i = next
    endwhile
  endfor
endfunction

" Only resolve against a complete parent module, including later declarations.
function! s:CheckNames(p) abort
  let t = a:p.t
  for i in a:p.headerPairs
    if !a:p.sv || (!empty(get(get(a:p.decls,t[i],{}),'dir','')) && !empty(get(get(a:p.decls,t[i+1],{}),'dir','')))
      call s:PortComma(a:p,i,i+1)
    else
      " A SystemVerilog interface/type name followed by a port is legal.
      let a:p.portScope = 0
    endif
  endfor
  if !a:p.portScope || empty(a:p.uses) || s:Opaque(a:p,a:p.firstline,a:p.lastline)
    return
  endif
  for [i,code] in a:p.uses
    let x = t[i]
    if !has_key(a:p.decls,x) && !has_key(a:p.enumNames,x) && !has_key(a:p.instances,x)
          \ && !has_key(a:p.types,x) && !has_key(a:p.calls,x)
      let prefix = code==# 'P09' ? '例化连接信号 ' : '信号 '
      call s:Flag(a:p,i,code,prefix.x.' 未在当前模块声明')
    endif
  endfor
endfunction

" Look ahead without binding ports or emitting diagnostics. The same syntax
" identifies the next statement after a missing ';' and parses the instance.
function! s:InstanceHead(p,start,stop) abort
  let t = a:p.t
  let j = a:start
  if t[j]==# '#' && t[j+1]==# '(' && has_key(a:p.pair,j+1)
    let j = a:p.pair[j+1]+1
  endif
  if j>=a:stop || t[j]!~# s:id | return [] | endif
  let open = j+1
  while open<a:stop && t[open]==# '[' && has_key(a:p.pair,open)
    let open = a:p.pair[open]+1
  endwhile
  if open>=a:stop || t[open]!=# '(' || get(a:p.pair,open,a:stop)>=a:stop
    return []
  endif
  return [j,open]
endfunction

function! s:Instance(p,i,end,gen) abort
  let t = a:p.t
  let head = s:InstanceHead(a:p,a:i+1,a:end)
  if empty(head) | return 0 | endif
  if t[a:i+1]==# '#'
    call s:Ports(a:p,a:i+3,a:p.pair[a:i+2],1,a:gen)
  endif
  while !empty(head)
    let [j,open] = head
    let name = t[j]
    if !a:gen
      if has_key(a:p.instances,name)
        call s:Flag(a:p,j,'D13',name.' 实例重名，首次在第 '.a:p.instances[name].' 行')
      endif
      let a:p.instances[name] = a:p.lines[j]
    endif
    call s:Ports(a:p,open+1,a:p.pair[open],0,a:gen)
    let j = a:p.pair[open]+1
    if t[j]!=# ',' | break | endif
    let head = s:InstanceHead(a:p,j+1,a:end)
  endwhile
  if j==a:end && t[j]!=# ';'
    call s:Flag(a:p,j-1,'P08','例化语句末尾缺少分号')
  endif
  return 1
endfunction

function! s:Routine(p,i,stop) abort
  let t = a:p.t
  let j = a:i+1
  while j<a:stop && t[j]!=# '(' && t[j]!=# ';' | let j += 1 | endwhile
  if t[j] ==# '(' && has_key(a:p.pair,j)
    let args = []
    for [x,y] in s:Parts(a:p,j+1,a:p.pair[j],',')
      let eq = index(t[x : y-1],'=')
      let id = eq<0 ? y-1 : x+eq-1
      if id<x || t[id]!~#s:id | let args=[] | break | endif
      call add(args,[t[id],eq<0])
    endfor
    let a:p.calls[t[j-1]] = args
  endif
  if t[a:i]==# 'function' && index(t[j : a:stop-1],'fork')<0
    for x in range(j,a:stop-1)
      if t[x]==# '@' || t[x]==# 'wait' || (t[x]==# '#' && t[x+1]!=# '(')
        call s:Flag(a:p,x,'09.02','函数同步路径不能等待事件或消耗仿真时间')
        break
      endif
    endfor
  endif
  let a:p.complete = 0
endfunction

function! s:Finish(p,full) abort
  let t = a:p.t
  for i in a:p.refs
    if !has_key(a:p.calls,t[i]) | continue | endif
    let bound = {}
    let args = a:p.calls[t[i]]
    let k = 0
    for [l,r] in s:Parts(a:p,i+2,a:p.pair[i+1],',')
      if l<r && t[l]==# '.'
        if r>l+4 | let bound[t[l+1]]=1 | endif
      elseif l<r && k<len(args)
        let bound[args[k][0]]=1
      endif
      let k += 1
    endfor
    for [name,required] in args
      if required && !has_key(bound,name)
        call s:Flag(a:p,i,'09.01',t[i].' 调用缺少必填参数 '.name)
      endif
    endfor
  endfor
  if !a:full || !a:p.complete | return | endif
  " A use preceding its declaration cannot be counted reliably in one pass.
  for [i,code] in a:p.uses
    if has_key(a:p.decls,t[i]) | let a:p.shadow[t[i]]=1 | endif
  endfor
  for ln in keys(a:p.c.errors)
    if str2nr(ln)>=a:p.firstline && str2nr(ln)<=a:p.lastline | return | endif
  endfor
  for d in values(a:p.decls)
    let x = t[d.idx]
    if has_key(a:p.writes,x) && len(a:p.writes[x])>1 && !d.read | continue | endif
    if has_key(a:p.shadow,x) || index(['wire','logic','reg','bit','int','integer'],d.kind)<0 | continue | endif
    if d.dir==# 'input' && !d.read && !d.write
      call s:Flag(a:p,d.idx,'05.07','本模块未读取输入 '.x)
    elseif d.dir==# 'output' && !d.write
      call s:Flag(a:p,d.idx,'05.05','本模块未驱动输出 '.x)
    elseif empty(d.dir)
      if !d.read && !d.write
        call s:Flag(a:p,d.idx,'05.10','内部变量 '.x.' 未使用')
      elseif !d.write
        call s:Flag(a:p,d.idx,'05.04',x.' 在本模块只读未写')
      elseif !d.read
        call s:Flag(a:p,d.idx,'05.08',x.' 在本模块只写未读')
      endif
    endif
  endfor
endfunction

function! s:Event(p,i,proc) abort
  let t = a:p.t
  if a:i+1>=a:p.limit | return a:p.limit | endif
  let j = get(a:p.pair,a:i+1,a:i+1)
  let l = a:i+1+(t[a:i+1]==# '(')
  let r = j+(t[a:i+1]!=# '(')
  let a:proc.events += 1
  if a:proc.kind==# 'always_comb'
    call s:Flag(a:p,a:i,'06.01','always_comb 中不能等待事件')
  endif
  if a:proc.kind==# 'always'
    if t[l]==# '*'
      let a:proc.style='comb'
    elseif index(['posedge','negedge'],t[l])>=0
      let a:proc.style='ff'
    endif
  endif
  if !a:proc.gen | call s:CollectNames(a:p,l,r,'D14',a:proc.locals) | endif
  call s:Expr(a:p,l,r,a:proc)
  let known = {}
  let plain = 1
  let k = l
  while k<r
    let start = k
    if index(['posedge','negedge'],t[k])>=0 | let k+=1 | let plain=0 | endif
    if t[k]!~#s:id || (k+1<r && index(['or',','],t[k+1])<0)
      if k+1<r && index(['&&','||'],t[k+1])>=0
        call s:Flag(a:p,k,'06.07','事件监听的是逻辑结果变化，独立事件请用 or 或逗号')
      endif
      let plain = 0
      break
    endif
    let key = join(t[start:k],' ')
    if has_key(known,key)
      call s:Flag(a:p,start,'A04','敏感列表重复事件 '.key)
    endif
    let known[key]=1
    let k += 2
  endwhile
  if plain && a:proc.kind==# 'always' | let a:proc.sens=known | endif
  return j+1
endfunction

function! s:Case(p,i,close,proc,gen,depth) abort
  let t=a:p.t
  let last=get(a:p.pair,a:i,-1)
  if last<0 | return a:p.limit | endif
  let [width,sg] = s:Width(a:p,a:i+2,a:close)
  let j=a:close+1
  let seen={}
  let default=0
  while j<last
    if t[j]==# 'default'
      if default | call s:Flag(a:p,j,'S14','重复 default，首次在第 '.default.' 行') | endif
      let default = a:p.lines[j]
      let j += 1
      if t[j]==# ':' | let j+=1 | endif
    else
      let start=j
      while j<last && t[j]!=# ':'
        if index([';','?','begin'],t[j])>=0 | let a:p.complete=0 | return last+1 | endif
        let j=get(a:p.pair,j,j)+1
      endwhile
      if j>=last | let a:p.complete=0 | return last+1 | endif
      for [x,y] in s:Parts(a:p,start,j,',')
        if !a:gen && !empty(a:proc) | call s:CollectNames(a:p,x,y,'D14',a:proc.locals) | endif
        call s:Expr(a:p,x,y,a:proc)
        if t[a:i]!=# 'case' | continue | endif
        let v=s:Num(a:p,x,y)
        if v is v:null | continue | endif
        let key=get(get(a:p.lit,x,{}),'w',-1).'/'.v
        if has_key(seen,key)
          call s:Flag(a:p,x,'07.03','重复 case 标签，首次在第 '.seen[key].' 行')
        elseif !sg && width>0 && width<63 && v>=(1 << width)
          call s:Flag(a:p,x,'07.04','标签值 '.v.' 超出 '.width.' 位选择量范围')
        endif
        let seen[key]=a:p.lines[x]
      endfor
      let j+=1
    endif
    let j=s:Item(a:p,j,a:proc,a:gen,a:depth+1)
  endwhile
  return last+1
endfunction

function! s:Process(p,i,gen,depth) abort
  let t=a:p.t
  let kind=t[a:i]
  let proc={'id':a:i,'kind':kind,'locals':{},'gen':a:gen,'ops':{},'styles':[],'mixed':{},'events':0,
        \ 'style':kind==# 'always_ff'?'ff':kind==# 'always_comb'?'comb':''}
  let i=a:i+1
  if t[i]==# '@' | let i=s:Event(a:p,i,proc) | endif
  let proc.body=i
  let after=s:Item(a:p,i,proc,a:gen,a:depth+1)
  " One mixed-assignment finding supersedes the two style checks.
  for [target,pos] in proc.styles
    if has_key(proc.mixed,target) | continue | endif
    if proc.style==# 'ff'
      call s:Flag(a:p,pos,'06.08',kind.' 时序块对 '.target.' 使用阻塞赋值 =，请确认是否应使用 <=')
    else
      call s:Flag(a:p,pos,'06.09',kind.' 组合块对 '.target.' 使用非阻塞赋值 <=，建议使用 =')
    endif
  endfor
  if kind==# 'always_ff' && proc.events!=1
    call s:Flag(a:p,a:i,'06.02','always_ff 需要一个事件控制，实际为 '.proc.events.' 个')
  endif
  return after
endfunction


" Keep top-level declaration ranges even after a bad separator. Only report
" the first list error, but recover the names on both sides for D14 and P09.
function! s:HeaderParts(p,open,param) abort
  let t=a:p.t
  let i=a:open+1
  let stop=a:p.pair[a:open]
  let first=i
  let parts=[]
  let reported=0
  while i<stop
    let x=t[i]
    let param=index(['parameter','localparam'],x)>=0
    let dir=index(['input','output','inout'],x)>=0 || (a:p.sv && x==# 'ref')
    if !reported
      if x==# ';'
        call s:Flag(a:p,i,'S23',(a:param?'参数':'端口').'列表内不能使用分号，各项之间用逗号分隔')
        let reported=1
      elseif param && !a:param
        call s:Flag(a:p,i,'S23',x.' 不能放在端口列表中，请移入模块名后的 #(...) 或模块体')
        let reported=1
      elseif param && i>first
        call s:Flag(a:p,i-1,'S23','参数声明之间缺少逗号')
        let reported=1
      elseif dir && a:param
        call s:Flag(a:p,i,'S23',x.' 端口声明应放在 #(...) 后的端口列表中')
        let reported=1
      endif
    endif
    if x==# ',' || x==# ';'
      call add(parts,[first,i])
      let first=i+1
    elseif i>first && (param || (dir && (a:param || index(['parameter','localparam'],t[first])>=0)))
      " A new declaration after a missing comma. Ordinary port-to-port
      " boundaries stay with PortDeclParts so P10 retains its own location.
      call add(parts,[first,i])
      let first=i
    endif
    let i=get(a:p.pair,i,i)+1
  endwhile
  if first<stop | call add(parts,[first,stop]) | endif
  if reported | let a:p.complete=0 | endif
  return parts
endfunction

function! s:ModuleHeader(p,i,end) abort
  call s:Reset(a:p)
  let t=a:p.t
  let a:p.firstline=a:p.lines[a:i]
  let a:p.complete=!a:p.uncertain
  let a:p.portScope=t[a:end]==# ';'
  let j=a:i+1
  if a:p.sv && index(['automatic','static'],t[j])>=0 | let j+=1 | endif
  if t[j]==# '#'
    call s:Flag(a:p,j,'S22','模块名必须在 #(...) 之前，例如 module dff #(parameter DW = 8) (...)')
    " Recover the misplaced name so the port list can still be checked.
    let a:p.complete=0
    if t[j+1]!=# '(' || !has_key(a:p.pair,j+1)
      let a:p.portScope=0
      return
    endif
    call s:Decl(a:p,s:HeaderParts(a:p,j+1,1),2)
    let j=a:p.pair[j+1]+1
    if t[j]=~#s:id
      let j+=1
    else
      let a:p.portScope=0
    endif
  elseif j>=a:end || t[j]!~#s:id || index(s:keywords,t[j])>=0 || (a:p.sv && index(s:svkeys,t[j])>=0)
    call s:Flag(a:p,a:i,'S22','module 后缺少有效的模块名')
    let a:p.complete=0
    let a:p.portScope=0
    return
  else
    let j+=1
  endif
  if t[j]==# '#'
    if t[j+1]!=# '(' || !has_key(a:p.pair,j+1)
      if t[j+1]!=# '(' | call s:Flag(a:p,j,'S22','模块参数列表应使用 #(...)') | endif
      let a:p.complete=0
      let a:p.portScope=0
      return
    endif
    call s:Decl(a:p,s:HeaderParts(a:p,j+1,1),2)
    let j=a:p.pair[j+1]+1
  endif
  if t[j]==# '(' && has_key(a:p.pair,j)
    let parts=s:HeaderParts(a:p,j,0)
    if j+1<a:p.pair[j] && index(s:directions,t[j+1])<0 && index(s:types,t[j+1])<0
      let a:p.nonansi=1
      let a:p.complete=0
      for [l,r] in parts
        if l>=r || !empty(filter(t[l:r-1],{_,x->x!~#s:id}))
          let a:p.portScope=0
          continue
        endif
        for pos in range(l,r-1)
          let a:p.headerNames[t[pos]]=1
          if pos+1<r | call add(a:p.headerPairs,pos) | endif
        endfor
      endfor
    else
      call s:Decl(a:p,parts,1)
    endif
    let j=a:p.pair[j]+1
  endif
  if j!=a:end
    if t[j]==# '#' | call s:Flag(a:p,j,'S22','模块参数列表必须放在端口列表之前') | endif
    let a:p.portScope=0
    let a:p.complete=0
  endif
endfunction

" Keep only the declared names local, not the signals in their initializers.
function! s:LocalDecl(p,l,r,proc) abort
  let t = a:p.t
  for [i,stop] in s:Parts(a:p,a:l,a:r,',')
    while i<stop && (index(s:types,t[i])>=0 || has_key(a:p.types,t[i])
          \ || index(['automatic','static','var','signed','unsigned'],t[i])>=0)
      let i+=1
    endwhile
    while i<stop && t[i]==# '[' && has_key(a:p.pair,i)
      let i=a:p.pair[i]+1
    endwhile
    if i>=stop || t[i]!~#s:id | continue | endif
    let a:proc.locals[t[i]]=1
    if !a:proc.gen | call s:CollectNames(a:p,i+1,stop,'D14',a:proc.locals) | endif
  endfor
endfunction

function! s:Statement(p,i,end,proc,gen) abort
  let t=a:p.t
  let i=a:i
  let k=t[i]
  let end=a:end
  let procedural=!empty(a:proc)
  if k==# 'module' || k==# 'macromodule'
    call s:ModuleHeader(a:p,i,end)
    return
  elseif k==# 'typedef'
    call s:Type(a:p,i,end)
    return
  elseif index(s:types,k)>=0 || has_key(a:p.types,k) || index(['automatic','static','var'],k)>=0
    if procedural
      call s:LocalDecl(a:p,i,end,a:proc)
      let a:p.complete=0
    elseif !a:gen
      call s:Decl(a:p,s:Parts(a:p,i,end,','),0)
    endif
    return
  elseif !procedural && k!=# 'assign' && k=~#s:id && s:Instance(a:p,i,end,a:gen)
    return
  endif
  let start=i+(k==# 'assign')
  " Check both sides, including selects, concatenations and multi-assigns.
  " An incomplete statement is left to the syntax checks.
  if !a:gen && t[end]==# ';' && (k==# 'assign' || procedural)
    call s:CollectNames(a:p,start,end,'D14',get(a:proc,'locals',{}))
  endif
  let op=start+1
  while op<end
    if t[op]==# '.' | let op+=2
    elseif t[op]==# '[' && has_key(a:p.pair,op) | let op=a:p.pair[op]+1
    else | break | endif
  endwhile
  if start<end && op<end && t[start]=~#s:id && index(['=','<='],t[op])>=0 && (procedural || k==# 'assign')
    let proc=procedural?a:proc:{'kind':'assign','id':i}
    if index(t[op+1:end-1],',')>=0 && len(s:Parts(a:p,op+1,end,','))>1
      let a:p.complete=0
      return
    endif
    if !a:gen
      if index(['#','@'],t[op+1])>=0
        if proc.kind==# 'always_comb' && t[op]==# '='
          call s:Flag(a:p,op+1,'06.01','always_comb 中不能使用阻塞式时序控制')
        elseif proc.kind==# 'always_ff' && t[op+1]==# '@'
          let proc.events+=1
        endif
      endif
      call s:Checks(a:p,start,op,end,proc)
      if proc.kind==# 'assign' || proc.kind=~#'^always'
        call s:Drive(a:p,start,end,proc)
      endif
    endif
  elseif k!=# ';'
    if !procedural && !a:gen && k!=# 'assign' | let a:p.portScope=0 | endif
    let a:p.complete=0
    call s:Expr(a:p,i,end,a:proc)
  endif
endfunction

let s:moduleStarts = s:types + s:netKinds + split('assign always always_ff always_comb always_latch initial final generate if for case casez casex function task typedef')

" An attribute preceding an instance belongs to that instance, not the RHS.
function! s:AfterAttributes(p,i) abort
  let t = a:p.t
  let i = a:i
  while t[i]==# '(' && t[i+1]==# '*'
    let close = get(a:p.pair,i,-1)
    if close<i+4 || t[close-1]!=# '*' | break | endif
    let i = close+1
  endwhile
  return i
endfunction

function! s:Item(p,i,proc,gen,depth) abort
  let t=a:p.t
  let i=a:i
  if i<a:p.limit && t[i]==# '(' | let i=s:AfterAttributes(a:p,i) | endif
  if i>=a:p.limit || a:depth>22 | let a:p.complete=0 | return a:p.limit | endif
  let k=t[i]
  let procedural=!empty(a:proc)
  if k==# ';' | return i+1 | endif
  if k==# 'begin' || k==# 'generate'
    let closing=k==# 'begin'?'end':'endgenerate'
    if k==# 'generate' && (procedural || a:gen)
      call s:Flag(a:p,i,procedural?'G03':'G02',procedural?'过程块内不能使用 generate':'不能嵌套显式 generate 区域')
    endif
    let i+=1
    let label=''
    if t[i]==# ':' | let label=t[i+1] | let i+=2 | endif
    let gen=a:gen?a:gen:(k==# 'generate'?1:(!procedural?2:0))
    if gen | let a:p.complete=0 | endif
    if procedural
      let outer=a:proc.locals
      let a:proc.locals=copy(outer)
    endif
    while i<a:p.limit && t[i]!=#closing
      if t[i]==# 'endmodule' | break | endif
      let i=s:Item(a:p,i,a:proc,gen,a:depth+1)
    endwhile
    if procedural | let a:proc.locals=outer | endif
    if t[i]==# 'endmodule' | return i | endif
    if get(t,i+1,'')==# ':'
      if !empty(label) && label!=#t[i+2]
        call s:Flag(a:p,i+2,'S19','结束标签 '.t[i+2].' 与起始标签 '.label.' 不一致')
      endif
      return i+3
    endif
    return i+1
  endif
  if k =~# '^\%(always\|always_ff\|always_comb\|always_latch\|initial\|final\)$'
    return s:Process(a:p,i,a:gen,a:depth)
  endif
  if procedural && index(['@','#','wait'],k)>=0
    if k==# '@'
      let i=s:Event(a:p,i,a:proc)
    else
      let a:proc.delay=1
      if a:proc.kind==# 'always_comb'
        call s:Flag(a:p,i,'06.01','always_comb 中不能等待或延时')
      endif
      let after=get(a:p.pair,i+1,i+1)+1
      if !a:gen | call s:CollectNames(a:p,i+1,after,'D14',a:proc.locals) | endif
      let i=after
    endif
    return s:Item(a:p,i,a:proc,a:gen,a:depth+1)
  endif
  if index(['unique','unique0','priority','else'],k)>=0
    if k==# 'else' && !a:p.uncertain && i>0 && index([';','end','endcase'],t[i-1])>=0
      call s:Flag(a:p,i,'S12','else 缺少匹配的 if')
    endif
    return s:Item(a:p,i+1,a:proc,a:gen,a:depth+1)
  endif
  if index(['if','for','case','casez','casex','while','repeat'],k)>=0 && t[i+1]==# '('
    let close=get(a:p.pair,i+1,-1)
    if close<0 | let a:p.complete=0 | return a:p.limit | endif
    if k==# 'if' && close==i+2
      call s:Flag(a:p,i,'S11','if 条件不能为空')
    elseif k==# 'if' && t[close+1]==# ';'
      call s:Flag(a:p,close+1,'07.09','if 分支为空，后续语句不受该条件控制')
    endif
    if !procedural
      let a:p.complete=0
      if a:gen<2 | call s:GenHeader(a:p,i,close) | endif
    elseif k==# 'for'
      let outer=a:proc.locals
      let a:proc.locals=copy(outer)
      let first=i+2
      if index(['integer','int','logic','bit','reg'],t[first])>=0
        let parts=s:Parts(a:p,first,close,';')
        call s:LocalDecl(a:p,first,parts[0][1],a:proc)
        let first=parts[0][1]+1
      endif
      if !a:gen | call s:CollectNames(a:p,first,close,'D14',a:proc.locals) | endif
    else
      if !a:gen | call s:CollectNames(a:p,i+2,close,'D14',a:proc.locals) | endif
      call s:Expr(a:p,i+2,close,a:proc)
    endif
    let gen=procedural?a:gen:2
    if k =~# '^case'
      return s:Case(a:p,i,close,a:proc,gen,a:depth)
    endif
    let after=s:Item(a:p,close+1,a:proc,gen,a:depth+1)
    if k==# 'if' && get(t,after,'')==# 'else'
      let after=s:Item(a:p,after+1,a:proc,gen,a:depth+1)
    elseif k==# 'for' && procedural
      let a:proc.locals=outer
      let a:p.complete=0
      let h=join(t[i+2:close-1],' ')
      let m=matchlist(h,'^\%(\%(integer\|int\) \)\?\(\h\w*\) = \d\+ ; \1 [<>]=\? \w\+ ; \(\h\w*\) \%(++\|--\)$')
      if !empty(m) && m[1]!=#m[2] && join(t[close+1:after-1],' ') !~# '\<'.m[1].'\> \%(=\|++\|--\|+=\|-=\|<=\)' && index(t[close+1:after-1],'(')<0
        call s:Flag(a:p,i,'09.05','循环判断使用 '.m[1].'，步进更新了 '.m[2])
      endif
    endif
    return after
  endif
  if index(['function','task','class','fork','property','sequence','covergroup','clocking','specify'],k)>=0
    let stop=get(a:p.pair,i,a:p.limit)
    if k==# 'function' || k==# 'task' | call s:Routine(a:p,i,stop) | endif
    let a:p.complete=0
    return stop+1
  endif
  let end=i
  " An assign may wrap before its target. Only recover after seeing '='.
  let canSplit = k!=# 'assign'
  while end<a:p.limit && t[end]!=# ';'
    if index(['endmodule','end','endgenerate','endcase'],t[end])>=0 | break | endif
    if canSplit && end>i && t[end-1]=~# '^[[:alnum:]_$)}\]]'
      if k==# 'assign' && !procedural
        let next = t[end]==# '(' ? s:AfterAttributes(a:p,end) : end
        if t[next]=~#s:id && (index(s:moduleStarts,t[next])>=0 || !empty(s:InstanceHead(a:p,next+1,a:p.limit)))
          break
        endif
      endif
      if (a:p.lines[end]>a:p.lines[end-1] || t[end]==# 'assign')
            \ && (index(['assign','always','always_ff','always_comb','wire','logic','reg','input','output','localparam'],t[end])>=0
            \ || (t[end]=~#s:id && index(['=','<='],t[end+1])>=0 && index(s:types,k)<0))
        break
      endif
    endif
    if t[end]==# '=' | let canSplit=1 | endif
    let end=get(a:p.pair,end,end)+1
  endwhile
  if end<=i | return i+1 | endif
  let lhs=i+1
  while lhs<end && t[lhs]==# '[' && has_key(a:p.pair,lhs)
    let lhs=a:p.pair[lhs]+1
  endwhile
  if t[end]!=# ';' && (index(s:types,k)>=0 || k==# 'assign' || index(['=','<='],t[lhs])>=0 || k==# 'module')
        \ && !has_key(a:p.c.broken,a:p.lines[end-1]) && t[end-1]!=# ','
        \ && (!a:p.uncertain || (end<a:p.limit && !s:Opaque(a:p,a:p.lines[i],a:p.lines[end])))
    call s:Flag(a:p,end-1,'S01','语句可能缺少分号')
  endif
  call s:Statement(a:p,i,end,a:proc,a:gen)
  return end+(t[end]==# ';')
endfunction

function! s:Static(c, src, offset) abort
  if !exists('*matchstrlist') | return | endif
  let p = {'c':a:c,'pair':{},'t':[],'lines':[],'pos':[],'lit':{},'literalEnd':{},
        \ 'sv':expand('%:e') =~? '^sv','uncertain':a:c.uncertain}
  call s:Reset(p)
  let quotes = []
  let opens = {'(':')','[':']','{':'}','case':'endcase','casez':'endcase','casex':'endcase',
        \ 'function':'endfunction','task':'endtask','class':'endclass','fork':'join',
        \ 'property':'endproperty','sequence':'endsequence','covergroup':'endgroup',
        \ 'clocking':'endclocking','specify':'endspecify'}
  let stack = []
  let tokens = matchstrlist(a:src,s:tokpat)
  let p.lines = mapnew(tokens,{_,m -> a:offset+m.idx+1})
  let p.pos = mapnew(tokens,{_,m -> m.byteidx})
  let p.t = mapnew(tokens,{_,m -> m.text})
  let i = -1
  for k in p.t
    let i += 1
    if has_key(opens,k)
      call add(stack,[i,opens[k]])
    elseif !empty(stack) && k ==# stack[-1][1]
      let p.pair[remove(stack,-1)[0]] = i
    elseif k ==# 'endmodule'
      let stack = []
    endif
    if k ==# "'" | call add(quotes,i) | endif
    if char2nr(k)>127 && k =~# '[；，：。！？（）【】｛｝‘’“”＝＋－＊／＆｜]'
      call s:Report(a:c,'C10',p.lines[i],'E','代码含全角标点 '.k)
      if k ==# '；' | let p.t[i]=';' | endif
    endif
  endfor
  let p.limit = len(p.t)
  call extend(p.t,repeat([''],8))
  call extend(p.lines,repeat([0],8))
  call extend(p.pos,repeat([-1],8))
  for q in quotes | call s:Literal(p,q) | endfor
  let i = 0
  while i < p.limit
    if p.t[i] ==# 'endmodule'
      let p.lastline=p.lines[i]
      call s:Finish(p,1)
      call s:CheckNames(p)
      call s:Reset(p)
      let i += p.t[i+1] ==# ':' ? 3 : 1
    else
      let i = s:Item(p,i,{},0,0)
    endif
  endwhile
  call s:Finish(p,0)
endfunction


function! s:Scan() abort
  let c = {'issues':{}, 'blocks':[], 'brackets':[], 'comment':0, 'quote':0,
        \ 'errors':{}, 'seen':{},'broken':{},'uncertain':0,'opaque':[]}
  let c.rules = copy(get(g:,'svlint_rules',{}))
  for [alias,code] in items(s:aliases)
    if has_key(c.rules,alias) && !has_key(c.rules,code)
      let c.rules[code] = c.rules[alias]
    endif
  endfor
  let guards = []
  let src = repeat([''], line('$'))
  let continued = 0
  let n = 0
  let guarded = {}
  for raw in getline(1, '$')
    let n += 1
    let line = trim(s:Clean(c, raw, n))
    if continued || line =~# '^`\%(define\|include\|timescale\|pragma\|undef\|default_nettype\|resetall\)\>'
      if line =~# '^`include' | let c.uncertain=1 | call add(c.opaque,n) | endif
      let continued = raw =~# '\\$'
      continue
    endif
    if empty(line) | continue | endif
    if line =~# '`' | call add(c.opaque,n) | endif
    if line =~# '^`\%(ifdef\|ifndef\)\>'
      let c.uncertain=1
      call add(guards, [n, deepcopy([c.blocks,c.brackets]),0,n])
    elseif line =~# '^`\%(else\|elsif\|endif\)\>'
      if empty(guards)
        call s:Report(c,'ifdef',n,'E','条件编译指令缺少对应的 ifdef 或 ifndef')
      elseif line =~# '^`endif\>'
        call remove(guards,-1)
      else
        let [c.blocks,c.brackets] = deepcopy(guards[-1][1])
        let guards[-1][3] = n
        let iselse = line =~# '^`else\>'
        if guards[-1][2]
          call s:Report(c,iselse?'S20':'S21',n,'E',iselse?'同一条件编译块内重复 else':'else 后不能再使用 elsif')
        endif
        if iselse | let guards[-1][2] = 1 | endif
      endif
    else
      if empty(guards) && line !~# '`'
        let src[n-1] = line
      elseif !empty(guards) && line !~# '`'
        " Isolate conditional arms, never compare their drivers.
        let branch = guards[-1][3]
        if !has_key(guarded,branch) | let guarded[branch] = [n,[]] | endif
        call add(guarded[branch][1],[n,line])
      endif
      if line =~# '`' | let c.uncertain=1 | endif
      if !has_key(c.broken,n) | call s:Structure(c,line,n) | endif
    endif
  endfor
  for guard in guards
    call s:Report(c,'ifdef',guard[0],'E','条件编译缺少 endif')
  endfor
  for item in c.blocks + c.brackets
    call s:Report(c, has_key(s:braces,item.key) ? 'bracket_match' : 'block_match',
          \ item.n, 'E', item.key . ' 缺少 ' . item.end)
  endfor
  if c.comment
    call s:Report(c,'comment',c.comment,'E','块注释缺少 */')
  endif
  if c.quote
    call s:Report(c,'string',c.quote,'E','字符串缺少结束双引号')
  endif
  call s:Static(c,src,0)
  for [first,rows] in values(guarded)
    let chunk = []
    let start = first
    for [num,code] in rows
      if num>start+len(chunk)
        call s:Static(c,chunk,start-1)
        let chunk=[]
        let start=num
      endif
      call add(chunk,code)
    endfor
    call s:Static(c,chunk,start-1)
  endfor
  return c.issues
endfunction

function! s:Hide() abort
  if s:popup
    call popup_close(s:popup)
    let s:popup = 0
  endif
  if get(w:, 'svlint_echo', 0)
    echo ''
    let w:svlint_echo = 0
  endif
endfunction

" Each sign ID is the original line number in the last scan. Vim moves the
" sign as lines change. Resolve its current position without rescanning.
function! s:Entries(lnum) abort
  let issues = get(b:, 'svlint_issues', {})
  if empty(issues) | return [] | endif
  let opts = {'group': s:group}
  if a:lnum | let opts.lnum = a:lnum | endif
  let entries = []
  for sign in sign_getplaced(bufnr('%'), opts)[0].signs
    for item in get(issues, sign.id, [])
      call add(entries, extend(copy(item), {'lnum': sign.lnum}))
    endfor
  endfor
  return entries
endfunction

function! s:Show() abort
  call s:Hide()
  let items = s:Entries(line('.'))
  if empty(items) || mode() =~# '^[iR]' | return | endif
  let messages = map(copy(items), {_, v -> '[' . v.type . '] ' . v.text})
  if has('popupwin') && get(g:, 'svlint_show_popup', 1) && !pumvisible()
    let s:popup = popup_atcursor(messages, {'padding':[0,1,0,1], 'maxwidth':75,
          \ 'moved':[line('.'), 1, 2147483647], 'mapping':0, 'highlight':'Pmenu'})
  else
    echo join(messages, ' | ')
    let w:svlint_echo = 1
  endif
endfunction

function! s:Clear() abort
  call s:Hide()
  call sign_unplace(s:group, {'buffer':bufnr('%')})
  let b:svlint_issues = {}
endfunction

function! s:Supported() abort
  return &l:buftype ==# '' && index(['v', 'vh', 'sv', 'svh'], tolower(expand('%:e'))) >= 0
endfunction

function! s:Run(trigger) abort
  if !s:Supported()
    return
  endif
  if a:trigger !=# 'manual' && (!get(b:, 'svlint_enable', get(g:, 'svlint_enable', 1))
        \ || (a:trigger ==# 'save' && !get(g:, 'svlint_check_on_save', 1)))
    return
  endif
  let issues = s:Scan()
  call s:Clear()
  let b:svlint_issues = issues
  for [n, items] in items(issues)
    let err = !empty(filter(copy(items), {_, v -> v.type ==# 'E'}))
    call sign_place(str2nr(n), s:group, err ? 'SVLintError' : 'SVLintWarning',
          \ bufnr('%'), {'lnum':str2nr(n), 'priority':err ? 90 : 80})
  endfor
  if a:trigger !=# 'open' | call s:Show() | endif
endfunction

function! s:List() abort
  if !s:Supported() | return | endif
  let entries = s:Entries(0)
  call setloclist(0, [], ' ', {'title':'SVLint', 'items':entries})
  if empty(entries)
    echo 'SVLint 未记录问题'
  else
    lopen
  endif
endfunction

command! SVLint call <SID>Run('manual')
command! SVLintClear call <SID>Clear()
command! SVLintDisable let b:svlint_enable = 0 | call <SID>Clear()
command! SVLintEnable let b:svlint_enable = 1 | call <SID>Run('manual')
command! SVLintList call <SID>List()
augroup SVLint
  autocmd!
  autocmd ColorScheme * call <SID>Colors()
  autocmd BufFilePost * if exists("b:svlint_issues") && !<SID>Supported() | call <SID>Clear() | endif
  autocmd BufReadPost *.v,*.vh,*.sv,*.svh call <SID>Run('open')
  autocmd BufWritePost *.v,*.vh,*.sv,*.svh call <SID>Run('save')
  autocmd CursorMoved,BufWinEnter,TextChanged,InsertLeave *.v,*.vh,*.sv,*.svh call <SID>Show()
  autocmd InsertEnter,BufLeave,WinLeave * call <SID>Hide()
augroup END
let &cpo = s:save_cpo
unlet s:save_cpo

