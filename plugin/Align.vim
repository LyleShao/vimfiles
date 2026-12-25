" Normal or Visual mode: :[range]Align {pattern}
" Pad each line before its first Vim regex match so the matches start
" in the same display column. Lines without a match are left alone.
if exists('g:loaded_align_vim')
  finish
endif
let g:loaded_align_vim = 1

command! -range -nargs=1 Align call s:Align(<line1>, <line2>, <q-args>)

function! s:Align(first, last, pattern) abort
  " The full mode distinguishes Normal mode from Insert-mode Ctrl-O (niI).
  if index(['n', 'v', 'V', "\<C-V>"], mode(1)) < 0
    echohl WarningMsg
    echomsg 'Align: use Normal or Visual mode'
    echohl None
    return
  endif

  let lines = getline(a:first, a:last)
  let matches = []
  let target_column = 0

  for index in range(len(lines))
    let offset = match(lines[index], a:pattern)
    if offset < 0
      continue
    endif

    let column = strdisplaywidth(strpart(lines[index], 0, offset))
    let target_column = max([target_column, column])
    call add(matches, [index, offset, column])
  endfor

  let changed = 0
  for [index, offset, column] in matches
    if column < target_column
      let line = lines[index]
      let lines[index] = strpart(line, 0, offset)
            \ . repeat(' ', target_column - column) . strpart(line, offset)
      let changed = 1
    endif
  endfor

  if changed
    call setline(a:first, lines)
  endif
endfunction
