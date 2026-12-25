# #917's fix, evaluated into a running rc1 with -L: `pow_body` from base/special/pow.jl:126-152 at v1.14.0-rc1
# with the one-line change of branch verne/pow-fused-step: its last muladd is an fma.
Core.eval(Base.Math, quote
@assume_effects :terminates_locally @noinline function pow_body(x::Float64, n::Integer)
    y = 1.0
    xnlo = 0.0
    ynlo = 0.0
    n == 3 && return x*x*x # keep compatibility with literal_pow
    if n < 0
        rx = inv(x)
        n==-2 && return rx*rx #keep compatibility with literal_pow
        isfinite(x) && (xnlo = -fma(x, rx, -1.) * rx)
        x = rx
        n = -n
    end
    while n > 1
        if n&1 > 0
            err = muladd(y, xnlo, x*ynlo)
            y, ynlo = two_mul(x,y)
            ynlo += err
        end
        err = x*2*xnlo
        x, xnlo = two_mul(x, x)
        xnlo += err
        n >>>= 1
    end
    err = muladd(y, xnlo, x*ynlo)
    # x*y when err is zero, to keep the sign of a zero result
    # `fma` and not `muladd`, which may round twice, and so lose what `err` is kept for
    return ifelse(isfinite(x) & isfinite(err) & !iszero(err), fma(x, y, err), x*y)
end
end)
