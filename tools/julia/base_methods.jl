# Writes crates/verne/eval/src/base_methods.rt and crates/verne/eval/specs/BaseMethods.antt: the closest
# candidates Julia lists for a builtin operator's `MethodError` when every argument is foreign to the
# operator's methods (#1675, #1457), as Julia's own `show_method_candidates` prints them.
#
#   tools/shell/julia_probe.sh tools/julia/base_methods.jl
#
# Run it under the reference Julia (tools/reference_julia) only, and check the result in.
#
# A value is foreign to a function when its type meets no parameter of any of the function's methods but
# `Any` (`meets` is empty). `show_method_candidates` scores a method by the arguments that meet its
# parameters; for foreign arguments only the `Any` parameters match, so every method's score, its text and
# so the list are the same whatever the foreign types are: the first three of the best score, in method
# table order. Verne doesn't model Base's method tables (#1682), so a call with any other argument keeps
# the list out (and a string or character in it is refused). This script checks that sameness on samples of
# each kind of value, and stops if any list differs.

const REFERENCE = VersionNumber(strip(read(joinpath(dirname(@__DIR__), "reference_julia"), String)))
VERSION == REFERENCE || error("the reference is Julia $REFERENCE, and this is $VERSION")

const ROOT = dirname(dirname(@__DIR__))

# The operations, by Verne's codes (eval's `builtins::canon`) and the names Julia reports.
const OPS = [(1, "+", +), (2, "-", -), (3, "*", *), (4, "div", div), (5, "rem", rem), (6, "mod", mod),
    (7, "fld", fld), (8, "cld", cld), (9, "&", &), (10, "|", |), (11, "xor", xor), (12, "<<", <<),
    (13, ">>", >>), (14, ">>>", >>>), (24, "~", ~), (27, "/", /), (49, "^", ^), (56, "isless", isless)]
# Not `!` (23): `lower`'s `for` calls it on a value its proofs don't know (`Reval.iter_r`), and a test of
# that value's kind in `Builtins.text_refusing` is more than their tactic proves (#1675).

# Verne's kinds of value that may be foreign: the spec's constructor, the Rattle variant's pattern, the
# Julia type every value of the kind has, and samples.
const KINDS = [("nothing", "nothing", "Value::Nothing", Nothing, Any[nothing]),
    ("str", "(str b)", "Value::Str(_)", String, Any["a", ""]),
    ("chr", "(chr c)", "Value::Char(_)", Char, Any['b']),
    ("symbol", "(symbol s)", "Value::Symbol(_)", Symbol, Any[:s]),
    ("tuple", "(tuple t)", "Value::Tuple(_)", Tuple, Any[(1, 2), (), (1, "a")]),
    ("range", "(range a z)", "Value::Range(_, _)", UnitRange{Int64}, Any[1:3, 2:1])]

# The methods of `f` with a parameter, other than `Any`, that `T` meets.
function meets(f, T)
    hits = Method[]
    for m in methods(f)
        for p in Base.unwrap_unionall(m.sig).parameters[2:end]
            q = Base.rewrap_unionall(Base.isvarargtype(p) ? Base.unwrapva(p) : p, m.sig)
            q === Any && continue
            if typeintersect(q, T) !== Union{}
                push!(hits, m)
                break
            end
        end
    end
    hits
end

struct Foreign end

# What `showerror` writes for `f(args...)`'s `MethodError`, from "Closest candidates are:" on; nothing if
# the call doesn't throw that `MethodError`.
function closest_text(f, args)
    e = try
        f(args...)
        return nothing
    catch e
        e
    end
    # The call itself, not one it makes: `fld(x, y)` calls `div(x, y, RoundDown)`, whose `MethodError` names
    # three arguments.
    (e isa MethodError && e.f === f && e.args === args) || return nothing
    s = sprint(showerror, e)
    i = findfirst("Closest candidates are:", s)
    i === nothing ? nothing : s[first(i):end]
end

# The candidates of a list: each signature and where it is, after `@ Base `. Exactly three, then `...`.
function parse_list(text)
    lines = split(rstrip(text, '\n'), '\n')
    lines[1] == "Closest candidates are:" || error("unexpected list: $text")
    lines[end] == "  ..." || error("a list without `...`: $text")
    body = lines[2:end-1]
    length(body) == 6 || error("not three candidates: $text")
    out = Tuple{String,String}[]
    for i in 1:2:5
        startswith(body[i], "  ") || error("unexpected signature line: $(body[i])")
        startswith(body[i+1], "   @ Base ") || error("unexpected place line: $(body[i+1])")
        push!(out, (body[i][3:end], body[i+1][length("   @ Base ")+1:end]))
    end
    out
end

foreign_kinds = Dict{Int,Vector{String}}()
lists = Dict{Tuple{Int,Int},Vector{Tuple{String,String}}}()
for (o, name, f) in OPS
    kinds = [k for k in KINDS if isempty(meets(f, k[4]))]
    foreign_kinds[o] = [k[1] for k in kinds]
    samples = reduce(vcat, [k[5] for k in kinds]; init = Any[])
    for n in 1:2
        base = closest_text(f, ntuple(_ -> Foreign(), n))
        combos = n == 1 ? [(v,) for v in samples] : [(a, b) for a in samples for b in samples]
        for c in combos
            closest_text(f, c) == base || error("$name$(c): its list differs from a foreign type's")
        end
        base === nothing || (lists[(o, n)] = parse_list(base))
    end
end

esc(s) = replace(s, "\\" => "\\\\", "\"" => "\\\"")

code = IOBuffer()
println(code, """
//! The closest candidates Julia $(VERSION) lists for a builtin operator's `MethodError` when every argument
//! is foreign to it (#1675): of a kind whose type meets no parameter of the operator's methods but `Any`.
//! Every method then scores alike, so the list is the same for any such arguments, the first three in
//! the method table's order.
//!
//! Generated by tools/julia/base_methods.jl from Julia's own methods and `showerror`: don't edit it by hand.

ghost { use Rattle.eval.specs.BaseMethods as spec };

use base::values::Value;

/// One candidate: its signature, then where it is, after `@ Base ` (`spec.line`), as `show_method_candidates`
/// writes one of Base's methods.
pub fn line(sig: &[u8], at: &[u8], out: &mut Vec<u8>)
    ensures { out.new ≡ out.old ++ spec.line sig.now at.now }
{
    base::print::append(out, b"  ");
    base::print::append(out, sig);
    out.push(10);
    base::print::append(out, b"   @ Base ");
    base::print::append(out, at);
    out.push(10);
}

/// Whether every value is foreign to operation `o` (`spec.all_foreign`).
pub fn all_foreign(o: u64, vs: &[Value]) -> bool
    ensures { result ≡ spec.all_foreign o vs.now }
{
    let mut i = 0;
    while i < vs.len() {
        if !foreign(o, &vs[i]) {
            return false;
        }
        i += 1;
    }
    true
}

/// A call of operation `o` whose `MethodError` lists the candidates here (`spec.foreign_call`): one or two
/// arguments, each foreign to it.
pub fn foreign_call(o: u64, vs: &[Value]) -> bool
    ensures { result ≡ spec.foreign_call o vs.now }
{
    listed(o, vs.len() as u64) & all_foreign(o, vs)
}
""")

# A test of `o` against a list of codes, in Rattle and in the spec.
rt_any(os) = isempty(os) ? "false" : join(["(o == $o)" for o in os], " | ")
antt_any(os) = isempty(os) ? "false" : join(["eqb o $o" for o in os], " || ")

println(code, "/// Whether a value is of a kind foreign to operation `o` (`spec.foreign`).")
println(code, "pub fn foreign(o: u64, v: &Value) -> bool\n    ensures { result ≡ spec.foreign o v.now }\n{\n    match v {")
for k in KINDS
    os = sort([o for (o, _, _) in OPS if k[1] in foreign_kinds[o]])
    println(code, "        $(k[3]) => $(rt_any(os)),")
end
println(code, "        _ => false,\n    }\n}\n")

listed_keys = sort(collect(keys(lists)))
println(code, "/// Whether a call of operation `o` with `k` foreign arguments has a list here (`spec.listed`).")
println(code, "pub fn listed(o: u64, k: u64) -> bool\n    ensures { result ≡ spec.listed o k }\n{")
println(code, "    ", join(["((o == $o) & (k == $k))" for (o, k) in listed_keys], "\n        | "))
println(code, "}\n")

println(code, "/// The three candidates of operation `o` called with `k` foreign arguments (`spec.closest`).")
println(code, "pub fn closest(o: u64, k: u64, out: &mut Vec<u8>)\n    ensures { out.new ≡ out.old ++ spec.closest o k }\n{")
for (i, (o, k)) in enumerate(listed_keys)
    println(code, i == 1 ? "    if " : " else if ", "(o == $o) & (k == $k) {")
    for (sig, at) in lists[(o, k)]
        println(code, "        line(b\"$(esc(sig))\", b\"$(esc(at))\", out);")
    end
    print(code, "    }")
end
println(code, "\n}")

spec = IOBuffer()
println(spec, """
-- The closest candidates Julia $(VERSION) lists for a builtin operator's `MethodError` when every argument
-- is foreign to it (#1675): of a kind whose type meets no parameter of the operator's methods but `Any`, so
-- that every method scores alike and the list is the first three in the method table's order, whatever the
-- foreign types are. Generated by tools/julia/base_methods.jl with src/base_methods.rt: don't edit it by hand.
from Prim.Native.Nat use ℕ
from native.Bool use eqb
from native.List use length
from std.Bool use Bool, cond, true, false, ◌&&◌, ◌||◌
from std.List use List, [], ◌∷◌, ◌++◌
from text.TextBytes use bytes
from Rattle.base.specs use Value, nothing, str, chr, symbol, tuple, range

-- One candidate: its signature, then where it is, after `@ Base `.
abbrev pub line : List ℕ → List ℕ → List ℕ
line sig at = bytes "  " ++ sig ++ (10 ∷ []) ++ bytes "   @ Base " ++ at ++ (10 ∷ [])

-- Whether a value is of a kind foreign to operation `o`.
abbrev pub foreign : ℕ → Value → Bool""")
for k in KINDS
    os = sort([o for (o, _, _) in OPS if k[1] in foreign_kinds[o]])
    println(spec, "foreign o $(k[2]) = $(antt_any(os))")
end
println(spec, "foreign o other = false\n")
println(spec, """
-- Whether every value is foreign to operation `o`.
abbrev pub all_foreign : ℕ → List Value → Bool
all_foreign o [] = true
all_foreign o (v ∷ vs) = foreign o v && all_foreign o vs

-- Whether a call of operation `o` with `k` foreign arguments has a list here.
abbrev pub listed : ℕ → ℕ → Bool""")
println(spec, "listed o k = ", join(["(eqb o $o && eqb k $k)" for (o, k) in listed_keys], "\n  || "), "\n")
println(spec, """
-- A call of operation `o` whose `MethodError` lists the candidates here: one or two arguments, each foreign
-- to it.
abbrev pub foreign_call : ℕ → List Value → Bool
foreign_call o vs = listed o (length vs) && all_foreign o vs

-- The three candidates of operation `o` called with `k` foreign arguments, each as `show_method_candidates`
-- writes it.
abbrev pub closest : ℕ → ℕ → List ℕ""")
print(spec, "closest o k =")
for (o, k) in listed_keys
    l = lists[(o, k)]
    print(spec, "\n  cond (eqb o $o && eqb k $k) (",
        join(["line (bytes \"$(esc(sig))\") (bytes \"$(esc(at))\")" for (sig, at) in l], "\n      ++ "), ") (")
end
println(spec, "[]", ")"^length(listed_keys))

crate_path(name) = readchomp(`bun $(joinpath(ROOT, "tools", "typescript", "src", "crate_dirs.ts")) $name`)
if "--print" in ARGS
    print(String(take!(code)))
    print(String(take!(spec)))
else
    write(joinpath(ROOT, crate_path("eval"), "src", "base_methods.rt"), take!(code))
    write(joinpath(ROOT, crate_path("eval"), "specs", "BaseMethods.antt"), take!(spec))
end
for (o, name, f) in OPS
    println(stderr, name, ": foreign ", join(foreign_kinds[o], " "), "; lists for ",
        join([string(k) for k in 1:2 if haskey(lists, (o, k))], " and "), " arguments")
end
