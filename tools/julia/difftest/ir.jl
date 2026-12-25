# Operations of ir's driver (crates/verne/ir/driver) for oracle.jl (#1905): Julia's own lowered code,
# checked against `ir`'s model of it. A program's codes are each top-level statement's `CodeInfo`, lowered
# by `Meta.lower` in the module the statements before it left (then run, as `include` runs it), and the
# method bodies each defines, in the order irshow.jl's `ir_code` writes them.
#
#   code t    each code as `ir`'s `Show` writes it (irshow.jl), after `code ok`; `code refused` for one
#             with a form `ir` has no model of (`modeled`); `error` where lowering stops. In hex.
#   xcode t   the same: the driver takes its codes through xir and back (`embed`, `erase`) first.
#   wire t    the codes in the driver's input form (`wire_code`), which tools/python/difftest.py puts in
#             place of the program before the driver reads a `code` or `xcode` case.
#
# Julia's code is well formed by its own lowering, so every modeled code is `ok`: the driver answers
# `ill` where `ir.well_formed` refuses it, which is a difference.

using Logging

include(joinpath(@__DIR__, "irshow.jl"))

# ---- The codes of a program

# A code as a tuple of its statements, slot names, argument count and whether the last argument is a
# vararg.
code_parts(c::Core.CodeInfo) = (c.code, c.slotnames, Int(c.nargs), c.isva)

# `c`'s parts, then each body its statements define, depth first, as `ir_code` orders them.
function push_code!(cs, c::Core.CodeInfo)
    push!(cs, code_parts(c))
    for s in c.code
        s isa Expr && foreach(b -> push_code!(cs, b), [a for a in s.args if a isa Core.CodeInfo])
    end
end

# The program's codes, whether lowering stopped with an error, and its module; `nothing` if it doesn't
# parse.
function codes_of(t)
    m = Module()
    Core.eval(m, :(println(xs...) = nothing))
    Core.eval(m, :(print(xs...) = nothing))
    top = try
        Meta.parseall(text_of(t))
    catch
        return nothing
    end
    stmts = Any[]
    flat(x) = x isa Expr && x.head === :toplevel ? foreach(flat, x.args) : x isa LineNumberNode || push!(stmts, x)
    flat(top)
    cs = Any[]
    err = false
    with_logger(NullLogger()) do
        for ex in stmts
            if ex isa Expr && ex.head in (:error, :incomplete)
                err = true
                break
            end
            lw = try
                Meta.lower(m, ex)
            catch
                err = true
                break
            end
            if lw isa Expr && lw.head in (:error, :incomplete)
                err = true
                break
            end
            # What lowers to no thunk (a literal, a name) has no `CodeInfo` to read.
            lw isa Expr && lw.head === :thunk && push_code!(cs, lw.args[1])
            try
                Core.eval(m, ex)
            catch
                break
            end
        end
    end
    (cs, err, m)
end

# ---- What `ir` models

# A module `ir` names (`ir::Module`): the program's (`Main`), `Base` and `Core`.
mod_code(x::Module, m) = x === m ? "M" : x === Base ? "B" : x === Core ? "C" : nothing

# Whether `ir` has an operand for `x`: an SSA value, a slot or an argument, a global of a module it names,
# or a literal of a kind `base`'s `Value` holds (Int64, Float64, Bool, nothing, a symbol, a string, a
# character). A module, a line, a `CodeInfo` and an `Expr` aren't operands of `ir`'s.
op_ok(x, m) = x isa Core.SSAValue || x isa Core.SlotNumber || x isa Core.Argument ||
    (x isa GlobalRef && mod_code(x.mod, m) !== nothing) ||
    x isa Int64 || x isa Float64 || x isa Bool || x === nothing || x isa Symbol ||
    (x isa QuoteNode && x.value isa Symbol) || x isa String || x isa Char

ops_ok(xs, m) = all(a -> op_ok(a, m), xs)

# Whether `ir` has a statement for `s` (`ir::Stmt`): a call, an operand read, an assignment of either to a
# slot or a global, `goto`, `goto … if not`, `return` with or without a value, `newvar`, `isdefined` of a
# slot, `latestworld` and `new`. Its definitions (`declare_function`, `define_method`, `declare_type`,
# `declare_struct`) stand for several of Julia's statements, so Julia's code never has them as they are.
function stmt_ok(s, m)
    s isa Core.GotoNode && return true
    s isa Core.GotoIfNot && return op_ok(s.cond, m)
    s isa Core.ReturnNode && return !isdefined(s, :val) || op_ok(s.val, m)
    s isa Core.NewvarNode && return s.slot isa Core.SlotNumber
    s isa Expr || return op_ok(s, m)
    s.head === :call && return !isempty(s.args) && ops_ok(s.args, m)
    s.head === :new && return !isempty(s.args) && ops_ok(s.args, m)
    s.head === :latestworld && return isempty(s.args)
    s.head === :isdefined && return length(s.args) == 1 && s.args[1] isa Core.SlotNumber
    if s.head === :(=) && length(s.args) == 2
        l, r = s.args
        l isa Core.SlotNumber || (l isa GlobalRef && mod_code(l.mod, m) !== nothing) || return false
        r isa Expr && return r.head === :call && !isempty(r.args) && ops_ok(r.args, m)
        return op_ok(r, m)
    end
    false
end

modeled(c, m) = all(s -> stmt_ok(s, m), c[1])

# ---- `code`: Julia's answer

function code(t)
    r = codes_of(t)
    r === nothing && return "error"
    cs, err, m = r
    io = IOBuffer()
    for c in cs
        if modeled(c, m)
            println(io, "code ok")
            foreach(s -> println(io, ir_stmt(s, m)), c[1])
        else
            println(io, "code refused")
        end
    end
    err && println(io, "error")
    b = take!(io)
    isempty(b) ? "empty" : bytes2hex(b)
end

# ---- `wire`: the driver's input
#
#   code  := `C` nargs isva nslots name… nstmts stmt…   |  `R` (a code `ir` doesn't model)
#   stmt  := `call` n op…  | `atom` op  | `set` target rhs  | `goto` k  | `gin` op k  | `ret` op  | `unr`
#            | `newvar` k  | `isdef` k  | `lw`  | `new` n op…
#   target := `s` k  | `g` mod name          rhs := `call` n op…  | `atom` op
#   op    := `s` k  | `v` k  | `g` mod name  | `i` w  | `f` w  | `b0`  | `b1`  | `n`  | `q` name  | `t` bytes
#            | `c` w
#   mod   := `M`  | `B`  | `C`
#
# Numbers are in hex; a name and a string's bytes are `.` then their bytes in hex; and `E` after the
# codes says lowering stopped with an error.

name_word(x) = "." * bytes2hex(codeunits(string(x)))
hexw(x) = string(x, base = 16)

wire_op(x::Core.SSAValue, m) = "v " * hexw(x.id)
wire_op(x::Core.SlotNumber, m) = "s " * hexw(x.id)
wire_op(x::Core.Argument, m) = "s " * hexw(x.n)
wire_op(x::GlobalRef, m) = "g " * mod_code(x.mod, m) * " " * name_word(x.name)
wire_op(x::Int64, m) = "i " * hexw(reinterpret(UInt64, x))
wire_op(x::Float64, m) = "f " * hexw(reinterpret(UInt64, x))
wire_op(x::Bool, m) = x ? "b1" : "b0"
wire_op(::Nothing, m) = "n"
wire_op(x::Symbol, m) = "q " * name_word(x)
wire_op(x::QuoteNode, m) = "q " * name_word(x.value)
wire_op(x::String, m) = "t " * name_word(x)
wire_op(x::Char, m) = "c " * hexw(reinterpret(UInt32, x))

wire_ops(head, xs, m) = join([head, hexw(length(xs)), [wire_op(a, m) for a in xs]...], " ")

function wire_stmt(s, m)
    s isa Core.GotoNode && return "goto " * hexw(s.label)
    s isa Core.GotoIfNot && return "gin " * wire_op(s.cond, m) * " " * hexw(s.dest)
    s isa Core.ReturnNode && return isdefined(s, :val) ? "ret " * wire_op(s.val, m) : "unr"
    s isa Core.NewvarNode && return "newvar " * hexw(s.slot.id)
    s isa Expr || return "atom " * wire_op(s, m)
    s.head === :call && return wire_ops("call", s.args, m)
    s.head === :new && return wire_ops("new", s.args, m)
    s.head === :latestworld && return "lw"
    s.head === :isdefined && return "isdef " * hexw(s.args[1].id)
    l, r = s.args
    target = l isa Core.SlotNumber ? "s " * hexw(l.id) : "g " * mod_code(l.mod, m) * " " * name_word(l.name)
    rhs = r isa Expr ? wire_ops("call", r.args, m) : "atom " * wire_op(r, m)
    "set " * target * " " * rhs
end

function wire_code(c, m)
    modeled(c, m) || return "R"
    code, slots, nargs, isva = c
    join(["C", hexw(nargs), isva ? "1" : "0", hexw(length(slots)), name_word.(slots)...,
          hexw(length(code)), [wire_stmt(s, m) for s in code]...], " ")
end

function wire(t)
    r = codes_of(t)
    r === nothing && return "error"
    cs, err, m = r
    words = [wire_code(c, m) for c in cs]
    err && push!(words, "E")
    isempty(words) ? "empty" : bytes2hex(codeunits(join(words, " ")))
end

const OPS = Dict(
    "code" => code,
    "xcode" => code,
    "wire" => wire,
)
