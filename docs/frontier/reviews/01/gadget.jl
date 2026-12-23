# RFC 01 review: the PLDI 2024 gadget (Belyakova, Chung, Tate, Vitek, §4 and footnotes 6-7), where Julia's
# subtyping overflows. Run each case in a fresh process: `julia +1.14.0-rc1 gadget.jl CASE`, CASE in
# sub, dispatch, define. The paper's Theta and Kappa use `Pair`; `P` is a fresh two-parameter struct.
struct P{A,B} end
Neg(T) = Ref{>:T}
Kappa(T) = P{Y, <:Neg(Y)} where Y>:T
const Theta = P{Z, <:Neg(Kappa(Z))} where Z

case = isempty(ARGS) ? "sub" : ARGS[1]
if case == "sub"          # the query itself
    r = try Kappa(Theta) <: Theta catch e typeof(e) end
    println("sub => ", r)
elseif case == "dispatch" # the paper: a method on Ref{<:Theta}, called with a Ref{Kappa(Theta)}
    f(::Ref{<:Theta}) = 1
    f(::Any) = 0
    r = try f(Ref{Kappa(Theta)}()) catch e typeof(e) end
    println("dispatch => ", r)
elseif case == "define"   # the paper: a second method, on Ref{Kappa(Theta)}, ordered by subtyping
    g(::Ref{<:Theta}) = 1
    r = try
        @eval g(::Ref{Kappa(Theta)}) = 2
        "defined"
    catch e
        typeof(e)
    end
    println("define => ", r)
    r2 = try g(Ref{Kappa(Theta)}()) catch e typeof(e) end
    println("define, then call => ", r2)
end
