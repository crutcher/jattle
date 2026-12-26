# Cross-check the function being compiled against the fixed interpreter image.
# Only the instructions used in this fragment have a spelling here.
VERSION == v"1.14.0-rc1" || error("expected Julia 1.14.0-rc1")
include(abspath(first(ARGS)))

operand(x::Core.SSAValue) = "ssa $(x.id)"
operand(x::Core.SlotNumber) = "slot $(x.id)"
operand(x::Int) = "lit (bits Int64 $(reinterpret(UInt64, x)))"
operand(x::QuoteNode) = "lit (sym '$(x.value)')"
function operand(x::GlobalRef)
    home = x.mod === Main ? 2 : x.mod === Base ? 1 : x.mod === Core ? 0 : error("other module")
    "global $home '$(x.name)'"
end
rhs(x) = "arg ($(operand(x)))"
function rhs(x::Expr)
    x.head === :static_parameter && return "arg (static $(only(x.args)))"
    x.head === :call || error("unsupported expression $x")
    "call [ " * join(operand.(x.args), ", ") * " ]"
end
instruction(x::Core.GotoNode) = "goto $(x.label)"
instruction(x::Nothing) = "skip"
instruction(x::Core.GotoIfNot) = "gotoifnot ($(operand(x.cond))) $(x.dest)"
instruction(x::Core.ReturnNode) = "return ($(operand(x.val)))"
function instruction(x)
    if x isa Expr && x.head === :(=)
        return "assign $(x.args[1].id) ($(rhs(x.args[2])))"
    end
    "eval ($(rhs(x)))"
end

for arg in ARGS[2:end]
    name, arity = split(arg, '/')
    method = startswith(name, "Base.") ? getfield(Base, Symbol(name[6:end])) : getfield(Main, Symbol(name))
    types = arity == "vector" ? (Vector{Int},) : ntuple(_ -> Int, parse(Int, arity))
    ir = only(code_lowered(method, types))
    println(name, " ", length(ir.slotnames))
    foreach(println ∘ instruction, ir.code)
end
