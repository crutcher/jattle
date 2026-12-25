# Follow-up item 5: `pow_body` (base/special/pow.jl:126-152 at v1.14.0-rc1) in the subset that `verne`
# runs, with `fma` and `two_mul` as plain Julia functions. The control flow is Julia's; the last bits
# are not, since `fma_` here rounds twice. `pow_verne.py` appends the calls to time or count.

fma_(x, y, z) = x * y + z

function two_mul(x, y)
    xy = x * y
    return (xy, fma_(x, y, -xy))
end

isfinite_(x) = x - x == 0.0

function pow_body(x, n)
    y = 1.0
    xnlo = 0.0
    ynlo = 0.0
    if n == 3
        return x * x * x
    end
    if n < 0
        rx = 1.0 / x
        if n == -2
            return rx * rx
        end
        if isfinite_(x)
            xnlo = -fma_(x, rx, -1.0) * rx
        end
        x = rx
        n = -n
    end
    while n > 1
        if n % 2 == 1
            err = fma_(y, xnlo, x * ynlo)
            t = two_mul(x, y)
            y = t[1]
            ynlo = t[2] + err
        end
        err = x * 2.0 * xnlo
        t = two_mul(x, x)
        x = t[1]
        xnlo = t[2] + err
        n = div(n, 2)
    end
    err = fma_(y, xnlo, x * ynlo)
    if isfinite_(x) && isfinite_(err) && err != 0.0
        return fma_(x, y, err)
    end
    return x * y
end

function calls(k, x, n)
    s = 0.0
    i = 0
    while i < k
        s = s + pow_body(x, n)
        i = i + 1
    end
    return s
end

function empty_calls(k, x, n)
    s = 0.0
    i = 0
    while i < k
        s = s + x
        i = i + 1
    end
    return s
end

# `pow_body` with `fma_`, `two_mul` and `isfinite_` written in, run `k` times in one frame. Verne gives
# each callee its own fuel (eval/src/eval_ir.rt:541-558), so only statements in the frame that runs
# out count; this version puts every statement of a call in that frame.
function inline_calls(k, x0, n0)
    s = 0.0
    i = 0
    while i < k
        x = x0
        n = n0
        y = 1.0
        xnlo = 0.0
        ynlo = 0.0
        r = 0.0
        if n == 3
            r = x * x * x
        else
            done = false
            if n < 0
                rx = 1.0 / x
                if n == -2
                    r = rx * rx
                    done = true
                else
                    if x - x == 0.0
                        xnlo = -(x * rx + -1.0) * rx
                    end
                    x = rx
                    n = -n
                end
            end
            if done == false
                while n > 1
                    if n % 2 == 1
                        err = y * xnlo + x * ynlo
                        xy = x * y
                        lo = x * y + -xy
                        y = xy
                        ynlo = lo + err
                    end
                    err = x * 2.0 * xnlo
                    xx = x * x
                    lo = x * x + -xx
                    x = xx
                    xnlo = lo + err
                    n = div(n, 2)
                end
                err = y * xnlo + x * ynlo
                if x - x == 0.0 && err - err == 0.0 && err != 0.0
                    r = x * y + err
                else
                    r = x * y
                end
            end
        end
        s = s + r
        i = i + 1
    end
    return s
end

function inline_empty(k, x0, n0)
    s = 0.0
    i = 0
    while i < k
        r = x0
        s = s + r
        i = i + 1
    end
    return s
end
