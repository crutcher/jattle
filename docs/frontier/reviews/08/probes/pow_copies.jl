# pow_body(::Float64, ::Integer) copied from base/special/pow.jl:126-152 at v1.14.0-rc1, three ways:
# with muladd as written, with every muladd an fma, and with every muladd a*b+c.
using Base.Math: two_mul
# pow_body copied from pow.jl:126-152, with muladd replaced by MA
for (name, MA) in ((:pb_muladd, :muladd), (:pb_fma, :fma), (:pb_plain, :((a,b,c)->a*b+c)))
  @eval function $name(x::Float64, n::Integer)
    ma = $MA
    y = 1.0; xnlo = 0.0; ynlo = 0.0
    n == 3 && return x*x*x
    if n < 0
        rx = inv(x); n==-2 && return rx*rx
        isfinite(x) && (xnlo = -fma(x, rx, -1.) * rx)
        x = rx; n = -n
    end
    while n > 1
        if n&1 > 0
            err = ma(y, xnlo, x*ynlo); y, ynlo = two_mul(x,y); ynlo += err
        end
        err = x*2*xnlo; x, xnlo = two_mul(x, x); xnlo += err; n >>>= 1
    end
    err = ma(y, xnlo, x*ynlo)
    return ifelse(isfinite(x) & isfinite(err) & !iszero(err), ma(x, y, err), x*y)
  end
end
