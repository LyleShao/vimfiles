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

function! s:Report(ctx, rule, line, level, msg) abort
  if !get(get(g:, 'svlint_rules', {}), a:rule, 1)
    return
  endif
  let item = {'bufnr': bufnr('%'), 'lnum': a:line, 'type': a:level, 'text': a:msg}
  if !has_key(a:ctx.issues, a:line)
    let a:ctx.issues[a:line] = []
  endif
  call add(a:ctx.issues[a:line], item)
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
        endif
        return out
      endif
      let p = end
      let a:c.quote = 0
      let out .= '0'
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
      \ ['default','join_any','join_none','always_ff','always_comb','always_latch','always','initial','final'], '\|') . '\)\>'

function! s:Close(c, stack, key, n, rule) abort
  let i = len(a:stack)-1
  while i >= 0 && a:stack[i].end !=# a:key
    let i -= 1
  endwhile
  if i < 0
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
  if has_key(entry, 'process')
    let a:c.mode = ''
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
    elseif k =~# '^always\|^initial$\|^final$'
      let a:c.mode = k
      let a:c.pending = 1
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
      if a:c.pending && (k ==# 'begin' || item.end ==# 'endcase')
        let item.process = 1
        let a:c.pending = 0
      endif
      call add(a:c.blocks, item)
    else
      call s:Close(a:c, a:c.blocks, k =~# '^join' ? 'join' : k, a:n, 'block_match')
    endif
  endwhile
endfunction

" Require a simple left-hand side. Do not confuse comparisons with assignments.
let s:lhs = '^\s*\%(\%(else\|begin\)\s\+\|if\s*(.\{-})\s*\|always_\%(ff\|comb\|latch\)\s*\%(@\s*(.\{-})\s*\)\?\)*\h\w*\%(\.\h\w*\|\s*\[[^]]*\]\)*\s*'
function! s:Check(c, line, n) abort
  let line = a:line
  if !empty(a:c.unfinished)
    if line =~# '^\%(\h\|\$\)' && line !~# '^\%(inside\|dist\|with\|iff\|or\|and\|throughout\)\>'
      call s:Report(a:c, 'missing_semicolon', a:c.unfinished, 'E', '语句可能缺少分号')
    endif
    let a:c.unfinished = 0
  endif
  let nested = !empty(a:c.brackets)
  call s:Structure(a:c, line, a:n)
  let op = matchstr(line, s:lhs . '\zs\%(<=\|=\%([=>]\)\@!\)')
  if !nested && !empty(op)
    if op ==# '=' && a:c.mode ==# 'always_ff'
      call s:Report(a:c, 'blocking_in_ff', a:n, 'W', 'always_ff 中使用了阻塞赋值 =，请确认是否应使用 <=')
    elseif op ==# '<=' && a:c.mode ==# 'always_comb'
      call s:Report(a:c, 'nonblocking_comb', a:n, 'W', 'always_comb 中使用了非阻塞赋值 <=，建议使用 =')
    endif
  endif
  if !nested && empty(a:c.brackets) && (!empty(op) || line =~# '^assign\>.*=' || line =~# '^\%(wire\|reg\|logic\|integer\|localparam\|parameter\|module\)\s')
        \ && line =~# '[[:alnum:]_$)}\]]$' && line !~# '\<end\w*$' && line !~# '`'
    let a:c.unfinished = a:n
  endif
  if a:c.pending && line =~# ';\s*$' && empty(a:c.brackets)
    let a:c.pending = 0
    let a:c.mode = ''
  endif
endfunction

function! s:Scan() abort
  let c = {'issues':{}, 'blocks':[], 'brackets':[], 'comment':0, 'quote':0,
        \ 'mode':'', 'pending':0, 'unfinished':0}
  let guards = []
  let continued = 0
  let n = 0
  for raw in getline(1, '$')
    let n += 1
    let line = trim(s:Clean(c, raw, n))
    if continued || line =~# '^`\%(define\|include\|timescale\|pragma\|undef\|default_nettype\|resetall\)\>'
      let continued = raw =~# '\\$'
      continue
    endif
    if empty(line) | continue | endif
    if line =~# '^`\%(ifdef\|ifndef\)\>'
      call add(guards, [n, deepcopy([c.blocks,c.brackets,c.mode,c.pending])])
    elseif line =~# '^`\%(else\|elsif\|endif\)\>'
      if empty(guards)
        call s:Report(c,'ifdef',n,'E','条件编译指令缺少对应的 ifdef 或 ifndef')
      elseif line =~# '^`endif\>'
        call remove(guards,-1)
      else
        let [c.blocks,c.brackets,c.mode,c.pending] = deepcopy(guards[-1][1])
        let c.unfinished = 0
      endif
    else
      call s:Check(c, line, n)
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
  if c.unfinished
    call s:Report(c,'missing_semicolon',c.unfinished,'E','语句可能缺少分号')
  endif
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

