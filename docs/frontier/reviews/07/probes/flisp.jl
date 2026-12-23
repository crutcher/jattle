# Runs another probe on 1.14.0-rc1 with flisp lowering switched back on (JuliaLowering is the default in
# 1.14), to tell a lowerer difference from a version difference. Usage: julia +1.14.0-rc1 flisp.jl PROBE.jl
Base.JuliaLowering.activate!(false)
include(abspath(ARGS[1]))
