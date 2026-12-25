# A keyword call of a value that isn't callable (#1847): `Core.kwcall` throws what the call without
# keywords would, `objects of type … are not callable`, and the keywords don't show.
println(1)
t = (1, 2)
t(x = 0)
