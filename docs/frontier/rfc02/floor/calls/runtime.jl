include("probe.inc")
baremodule Sandbox end
const isolated = Module(:Isolated, false, false)
modname(m) = ccall(:jl_module_name, Ref{Symbol}, (Any,), m)
parent(m) = ccall(:jl_module_parent, Ref{Module}, (Any,), m)
reference(m, s) = ccall(:jl_module_globalref, Any, (Any, Any), m, s)
top(m, primary) = (ccall(:jl_set_istopmod, Cvoid, (Any, Bool), m, primary);
                   ccall(:jl_istopmod, Bool, (Any,), m))
@trycall(jl_module_name, modname(Core))
@trycall(jl_module_name, modname(Sandbox))
@trycall(jl_module_name, modname(isolated))
@trycall(jl_module_parent, parent(Sandbox))
@trycall(jl_module_parent, parent(Main) === Main)
@trycall(jl_module_parent, parent(isolated) === isolated)
@trycall(jl_module_globalref, reference(Core, :tuple))
@trycall(jl_module_globalref, reference(isolated, :ghost) === reference(isolated, :ghost))
@trycall(jl_module_globalref, (reference(Sandbox, :missing_name).name, isdefined(Sandbox, :missing_name)))
# Keep the active primary at Base.
@trycall(jl_set_istopmod, top(isolated, false))
@trycall(jl_set_istopmod, top(isolated, false))
@trycall(jl_set_istopmod, top(Base, true))

fields(t) = ccall(:jl_get_fieldtypes, Any, (Any,), t)
hasvar(t, v) = ccall(:jl_has_typevar, Cint, (Any, Any), t, v)
const v = TypeVar(:T)
@trycall(jl_get_fieldtypes, fields(Tuple{Int,String}))
@trycall(jl_get_fieldtypes, fields(Tuple{}))
@trycall(jl_get_fieldtypes, fields(Base.unwrap_unionall(Pair)))
@trycall(jl_has_typevar, hasvar(Tuple{v}, v))
@trycall(jl_has_typevar, hasvar(Tuple{v}, TypeVar(:T)))
@trycall(jl_has_typevar, hasvar(UnionAll(v, Tuple{v}), v))

function intern(s)
    GC.@preserve s ccall(:jl_symbol_n, Ref{Symbol}, (Ptr{UInt8}, Int), pointer(s), sizeof(s))
end
bytes(s) = unsafe_string(ccall(:jl_symbol_name, Ptr{UInt8}, (Any,), s))
@trycall(jl_symbol_n, intern("α") === :α)
@trycall(jl_symbol_n, intern(""))
@trycall(jl_symbol_n, intern("x\0y"))
@trycall(jl_symbol_name, bytes(:abc))
@trycall(jl_symbol_name, bytes(:α))
@trycall(jl_symbol_name, bytes(Symbol("")))

evaluate(ex) = ccall(:jl_toplevel_eval_in, Any, (Any, Any), Sandbox, ex)
@trycall(jl_toplevel_eval_in, evaluate(:(const marker = 8)))
@trycall(jl_toplevel_eval_in, evaluate(:marker))
@trycall(jl_toplevel_eval_in, evaluate(:ghost))
function lower(ex)
    ccall(:jl_lower, Any, (Any, Any, UInt, Int32, Any),
          Sandbox, ex, typemax(UInt), Int32(0), LineNumberNode(1, :probe))[1]
end
@trycall(jl_lower, lower(7))
@trycall(jl_lower, lower(:(x = 1)).head)
@trycall(jl_lower, lower(:(export foo)).head)
function method(f, t)
    # Reuse just the body from the front end and install a signature on our own generic.
    ci = Meta.lower(Main, :(idprobe(x) = x)).args[1].code
    body = only(s.args[end] for s in ci if s isa Expr && s.head === :call &&
        s.args[1] == GlobalRef(Core, :define_method) && length(s.args) == 5)
    data = Core.svec(Core.svec(typeof(f), t), Core.svec(), LineNumberNode(1, :probe))
    ccall(:jl_method_def, Any, (Any, Ptr{Nothing}, Any, Any), data, C_NULL, body, Main).sig
end
function idprobe end
@trycall(jl_method_def, method(idprobe, Int))
@trycall(jl_method_def, method(idprobe, Tuple{}))
@trycall(jl_method_def, method(idprobe, Any))
@assert idprobe(2) == 2 && idprobe(()) == () && idprobe(:a) === :a

sizeoptions() = ccall(:jl_sizeof_jl_options, Int, ())
@trycall(jl_sizeof_jl_options, sizeoptions())
@trycall(jl_sizeof_jl_options, sizeoptions() === sizeof(Base.JLOptions))
@trycall(jl_sizeof_jl_options, sizeoptions() === sizeof(Base.JLOptions) - 1)
function fenv(first, extra)
    a = fill(Cint(-1), 9 + extra)
    GC.@preserve a ccall(:jl_get_fenv_consts, Cvoid, (Ptr{Cint},), pointer(a, first))
    a
end
@trycall(jl_get_fenv_consts, fenv(1, 0))
@trycall(jl_get_fenv_consts, fenv(2, 1))
@trycall(jl_get_fenv_consts, fenv(1, 1))
