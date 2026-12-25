# One `gnorm` case of types.jl in a process of its own (#1370): Julia's type caches give the first
# spelling of `==` parameters to every later one, so a case must not see an earlier case's types.
#
#   echo HEX | julia gnorm_case.jl
#
# It reads its case after it has loaded, so that types.jl can start the next case's process early.

include(joinpath(@__DIR__, "types.jl"))

# The process started for a case that never came reads nothing, and ends.
line = readline(stdin)
isempty(line) || println(gnorm_here(prog_bytes(line)))
