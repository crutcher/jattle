# Operations of types' driver, for oracle.jl: types built by small programs, printed (#561).

const LEAVES = Any[Int64, Int8, Float64, Bool, Nothing, Real, Integer, Signed, Any, Union{}, Number]

bytes_of(t) = iszero(t) ? UInt8[] : UInt8.(reverse(digits(t, base = 256)))

# The program's top type as `repr` prints it, as hex bytes; `error` if building it throws; `empty`.
function normal_of(t)
    st = Any[]
    try
        for b in bytes_of(t)
            kind, n = b ÷ 16, Int(b % 16)
            if b < 11
                push!(st, LEAVES[b + 1])
            elseif kind == 1 && 1 <= n <= 4
                length(st) >= n || continue
                xs = st[end-n+1:end]; resize!(st, length(st) - n)
                push!(st, Union{xs...})
            elseif kind == 2 && n <= 4
                length(st) >= n || continue
                xs = st[end-n+1:end]; resize!(st, length(st) - n)
                push!(st, Tuple{xs...})
            elseif kind == 3 && n <= 3
                length(st) >= n + 1 || continue
                xs = st[end-n:end]; resize!(st, length(st) - n - 1)
                push!(st, Tuple{xs[1:n]..., Vararg{xs[end]}})
            end
        end
    catch
        return "error"
    end
    isempty(st) ? "empty" : bytes2hex(codeunits(repr(st[end])))
end

const OPS = Dict(
    # Unions and tuples of builtins, nested, in normal form and printed.
    "normal" => normal_of,
)
