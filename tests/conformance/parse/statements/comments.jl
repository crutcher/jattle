# a line comment
a # after code
#= a block =# b
c #= in the middle =# + d
#= outer #= inner =# still outer =# e
#=
many
lines
=#
f(a, # first
  b) # second
[1, # one
 2]
begin # a block
    g # inside
end # after
h #= one =# #= two =#
#
#=#=#==#=#=#
i
# the last line has no newline at the end