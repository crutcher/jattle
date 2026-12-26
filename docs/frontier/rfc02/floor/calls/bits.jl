include("probe.inc")
# Call through dispatch to exercise the runtime implementations even for constant inputs.
function examples(name, cases...)
    op = getglobal(Core.Intrinsics, name)
    for args in cases
        check(() -> Core.invokelatest(op, args...), name,
              "Core.Intrinsics.$name(" * join(repr.(args), ", ") * ")")
    end
end
for n in (:add_int, :sub_int, :mul_int, :udiv_int, :eq_int, :ult_int, :slt_int, :sle_int,
          :and_int, :or_int, :xor_int, :flipsign_int)
    examples(n, (7, 2), (0xff, 0x02), (0x80, 0xff), (1, 0x01))
end
for n in (:shl_int, :lshr_int, :ashr_int)
    examples(n, (0x81, 1), (0x81, 8), (0x81, -1), (0x81, nothing))
end
for n in (:not_int, :neg_int, :ctlz_int, :cttz_int)
    examples(n, (0x00,), (0x80,), (0x0c,), (nothing,))
end
examples(:not_int, (true,))
examples(:bitcast, (Int8, 0xff), (UInt64, -0.0), (Int16, 0xff))
for n in (:sext_int, :zext_int)
    examples(n, (Int16, 0x7f), (Int16, 0x80), (UInt16, 0xff), (Int16, nothing))
end
examples(:trunc_int, (UInt8, 0xff01), (Int8, 0x00ff), (Int8, 0x0180), (Int8, nothing))
for n in (:sitofp, :uitofp)
    examples(n, (Float64, 0x80), (Float32, 0xff), (Float32, 16777217), (Float32, nothing))
end
examples(:fptrunc, (Float32, 1.25), (Float16, -0.0), (Float32, 1.0 + 2.0^-24), (Float32, 1.0f0))
examples(:neg_float, (1.25,), (0.0,), (-Inf,), (nothing,))
for n in (:add_float, :sub_float)
    examples(n, (1.25, 1.0), (-0.0, 0.0), (Inf, Inf), (1.0, 2.0f0))
end
@trycall(cglobal, typeof(cglobal(:jl_uv_stdout, Ptr{Cvoid})))
@trycall(cglobal, typeof(cglobal(:jl_options, Base.JLOptions)))
@trycall(cglobal, cglobal(:jl_uv_stdout, Ptr{Cvoid}) == cglobal(:jl_uv_stderr, Ptr{Cvoid}))
