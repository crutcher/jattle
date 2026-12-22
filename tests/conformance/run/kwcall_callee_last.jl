# A keyword call reads its callee last, just before `Core.kwcall` (#700): the arguments print, then the
# undefined callee's `UndefVarError`.
nope(print(1); x = print(2))
