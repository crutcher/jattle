# Julia's lowered code as `ir`'s `Show` writes it (crates/verne/ir): the printer that
# tools/python/ir_parity.py compares verne's lowering with (lower.jl's `ir`), and that ir's difftest
# (ir.jl) checks against ir's own printer, so that the two can't drift apart (#1905).

# An operand as `ir`'s `Show` writes one (crates/verne/ir): `%3`, `_1`, `Main.x` (the program's
# module is `Main`), `Int64(0x1)`, `:k`. What verne has no form for is written so that it can't equal
# one of verne's: `$(head)(...)` for an `Expr`, `quote(...)` for a `QuoteNode` of anything but a symbol.
ir_operand(x::Core.SSAValue, m) = "%" * string(x.id)
ir_operand(x::Core.SlotNumber, m) = "_" * string(x.id)
ir_operand(x::Core.Argument, m) = "_" * string(x.n)
ir_operand(x::GlobalRef, m) = (x.mod === m ? "Main" : string(nameof(x.mod))) * "." * string(x.name)
ir_operand(x::Int64, m) = "Int64(0x" * string(reinterpret(UInt64, x), base = 16) * ")"
ir_operand(x::Float64, m) = "Float64(bits 0x" * string(reinterpret(UInt64, x), base = 16) * ")"
ir_operand(x::Bool, m) = string(x)
ir_operand(::Nothing, m) = "nothing"
ir_operand(x::Module, m) = x === m ? "Main" : string(x)
ir_operand(x::Symbol, m) = ":" * string(x)
# A string and a character as `base`'s `Show` writes them: the bytes as they are; the character's bytes
# left-aligned in 32 bits, which is its own layout in Julia.
ir_operand(x::String, m) = "String(" * x * ")"
ir_operand(x::Char, m) = "Char(0x" * string(reinterpret(UInt32, x), base = 16) * ")"
ir_operand(x::QuoteNode, m) = x.value isa Symbol ? ":" * string(x.value) :
    x.value isa LineNumberNode ? "quote(line)" : "quote(" * repr(x.value) * ")"
ir_operand(x::Core.CodeInfo, m) = "body"
ir_operand(x::Expr, m) = "\$(" * string(x.head) * ")(" * join([ir_operand(a, m) for a in x.args], ", ") * ")"
ir_operand(x, m) = "lit(" * replace(repr(x), "\n" => " ") * ")"

ir_call(f, args, m) = ir_operand(f, m) * "(" * join([ir_operand(a, m) for a in args], ", ") * ")"

# `ir`'s definitions (`ir::Stmt`), each of which stands for a run of Julia's statements (#1909). Julia's
# code never has them as they are: ir.jl's `definitions` puts them in place of the runs they stand for.
#   declare_function f                 `Core.define_method(Main, :f)`
#   define_method f(T…) body #k        a method of `f` whose arguments' types are `T…`, with the code's `k`th
#                                      body (from 0); with no name, the first type is the callee's
#   declare_type A <: S                an abstract type
#   declare_struct [mutable ]P <: S {a, b}(T, U)    a struct, its fields' names and their types
struct IrDeclareFunction
    name::Symbol
end
struct IrDefineMethod
    name::Symbol
    types::Vector{Any}
    body::Int
end
struct IrDeclareType
    name::Symbol
    super::Any
end
struct IrDeclareStruct
    name::Symbol
    super::Any
    mutable::Bool
    fields::Vector{Symbol}
    types::Vector{Any}
end

ir_list(xs, m) = join([ir_operand(x, m) for x in xs], ", ")

ir_stmt(s::IrDeclareFunction, m) = "declare_function " * string(s.name)
ir_stmt(s::IrDefineMethod, m) = "define_method " * string(s.name) * "(" * ir_list(s.types, m) * ") body #" * string(s.body)
ir_stmt(s::IrDeclareType, m) = "declare_type " * string(s.name) * " <: " * ir_operand(s.super, m)
ir_stmt(s::IrDeclareStruct, m) = "declare_struct " * (s.mutable ? "mutable " : "") * string(s.name) * " <: " *
    ir_operand(s.super, m) * " {" * join(string.(s.fields), ", ") * "}(" * ir_list(s.types, m) * ")"

# A statement as `ir`'s `Show` writes one: `Base.+(_1, 1)`, `_1 = %5`, `goto #7 if not %3`.
function ir_stmt(s, m)
    s isa Core.GotoNode && return "goto #" * string(s.label)
    s isa Core.GotoIfNot && return "goto #" * string(s.dest) * " if not " * ir_operand(s.cond, m)
    s isa Core.ReturnNode && return isdefined(s, :val) ? "return " * ir_operand(s.val, m) : "unreachable"
    s isa Core.NewvarNode && return "newvar " * ir_operand(s.slot, m)
    s isa Expr || return ir_operand(s, m)
    s.head === :call && return ir_call(s.args[1], s.args[2:end], m)
    s.head === :(=) && return ir_operand(s.args[1], m) * " = " * ir_stmt(s.args[2], m)
    s.head === :latestworld && return "latestworld"
    s.head === :new && return "new(" * join([ir_operand(a, m) for a in s.args], ", ") * ")"
    s.head === :isdefined && length(s.args) == 1 && s.args[1] isa Core.SlotNumber && return "isdefined " * ir_operand(s.args[1], m)
    ir_operand(s, m)
end

# A `CodeInfo`, as the driver writes one: its slots' names, its statements; then the method bodies
# its statements define, in order, each as `body` and its own.
function ir_code(io, c::Core.CodeInfo, m)
    println(io, "slots ", join(string.(c.slotnames), ","))
    bodies = Core.CodeInfo[]
    for s in c.code
        println(io, ir_stmt(s, m))
        s isa Expr && append!(bodies, [a for a in s.args if a isa Core.CodeInfo])
    end
    for b in bodies
        println(io, "body")
        ir_code(io, b, m)
    end
end

