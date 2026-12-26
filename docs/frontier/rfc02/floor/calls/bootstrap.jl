# Run as the main input of an image build. Core exists. Base does not.
baremodule Cold
function lower(x)
    result = ccall(:jl_lower, Any, (Any, Any, Core.UInt, Int32, Any),
                   Cold, x, Core.Intrinsics.not_int(Core.Intrinsics.bitcast(Core.UInt, 0)), Int32(0), LineNumberNode(1, :cold))
    Core._svec_ref(result, 1)
end
evaluate(x) = ccall(:jl_toplevel_eval_in, Any, (Any,Any), Cold, x)
Core.println("jl_lower\tlower(7)\t", lower(7))
Core.println("jl_lower\tlower(:(x = 1)).head\t", getfield(lower(:(x = 1)), :head))
Core.println("jl_lower\tlower(:(export foo)).head\t", getfield(lower(:(export foo)), :head))
Core.println("jl_toplevel_eval_in\tevaluate(:(const marker = 8))\t", evaluate(:(const marker = 8)))
Core.println("jl_toplevel_eval_in\tevaluate(:marker)\t", evaluate(:marker))
Core.println("jl_toplevel_eval_in\tevaluate(:(marker === 8))\t", evaluate(:(marker === 8)))
end
