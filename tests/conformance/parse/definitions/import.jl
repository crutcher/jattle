import A
import A.B
import A.B.C
import A, B
import A.B, C.D
import A: b
import A: b, c
import A: b, c, d
import A.B: c
import A.B: c, d
import A as B
import A.B as C
import A as B, C as D
import A, B as C
import A: b as c
import A: b as c, d
import A: b as c, d as e
import A.B: c as d
import .A
import ..A
import ...A
import ....A
import .A.B
import ..A.B
import .A: b
import ..A: b
import ...A.B: c, d
import .A as B
import .A, ..B
import A: .b
import A: ..b
import A: @m
import A: @m, @n
import A: @m as @n
import A.@m
import A: +
import A: +, -
import A: ==
import A.+
import A.==
import A: b.c
import A.B: c.d
import A:
    b,
    c
import A: b,
    c
import A,
    B
import A: var"b c"
import $A
import A: $b
import A.$b
import A: as
import as as as
import A.outer
using A
using A.B
using A, B
using A.B, C
using A: b
using A: b, c
using A.B: c
using A: b as c
using A: b as c, d
using A.B: c as d, e as f
using .A
using ..A
using ..A.B
using .A: b
using ..A: b, c
using A: @m
using A: @m as @n
using A: +
using A: ==, !=
using A:
    b,
    c
using A,
    B
export a
export a, b
export a, b, c
export @m
export @m, a
export +
export +, -, *
export ==
export a,
    b
export a,
       b,
       c
export A, b, @c, +
export var"a b"
export $a
export $(a...)
export outer
public a
public a, b
public a, b, c
public @m
public +
public a,
    b
public A, b, @c, +
