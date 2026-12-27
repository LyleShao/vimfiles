set nocp
syntax on

let g:filetype_v = 'verilog'
augroup hdl_filetype
  autocmd!
  autocmd BufRead,BufNewFile *.vh setfiletype verilog
augroup END

" Vim with all enhancements
source $VIMRUNTIME/vimrc_example.vim
filetype on
filetype plugin on
filetype indent on

set autoindent
set smartindent
set expandtab
set tabstop=4
set shiftwidth=4
set softtabstop=4

function! s:RunVerilogAuto() abort
    if &modified || !filereadable(expand('%:p'))
        echohl WarningMsg
        echomsg 'Verilog AUTO cancelled: save the file first (:w).'
        echohl None
        return
    endif
    !emacs --batch "%:p" -f verilog-batch-auto
    if v:shell_error == 0
        edit
    endif
endfunction

nnoremap -a :call <SID>RunVerilogAuto()<CR>

" automatic.vim commands. AutoArg needs Verilog-95 parsing only for this call.
function! s:RunAutoArg() abort
    let saved_95 = g:atv_autoinst_95_support
    try
        let g:atv_autoinst_95_support = 1
        call AutoArg()
    finally
        let g:atv_autoinst_95_support = saved_95
    endtry
endfunction

command! AD  call AutoDef()
command! AIT call AutoInst(0)
command! AIU call AutoInst(1)
command! AR  call <SID>RunAutoArg()
