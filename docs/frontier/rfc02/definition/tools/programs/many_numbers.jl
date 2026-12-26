# When an object gets its number and its address. Run with tools/compare.py. Compare identities and arithmetic,
# since rc1 may choose different addresses and object numbers on each run.

mutable struct AskedBox
    value::Int
end

struct Wrapped
    box::AskedBox
    text::String
end

# The old main task gave its first object 2^40 + 16. Neither pointer is used
# for a load. Merely allocating a box must not change this equality.
function same_guess()
    n = UInt(1099511627792)
    Ptr{UInt8}(n) === Ptr{UInt8}(0) + n
end
t001() = same_guess()
t002() = (AskedBox(3); same_guess())

# Ask in reverse order, then ask again after a write and an unrelated query.
function t003()
    a = AskedBox(4)
    b = AskedBox(4)
    x = objectid(b)
    b.value = 9
    y = objectid(a)
    (x == objectid(b), y == objectid(a), a !== b, x != y)
end

# Equal bytes from different strings and the same box in two wrappers.
function t004()
    s = String(UInt8[0x61, 0x62])
    a = AskedBox(7)
    w = Wrapped(a, s)
    x = objectid(w)
    a.value = 3
    v = Wrapped(a, "ab")
    (objectid(s) == objectid("ab"), w === v, x == objectid(v))
end

# Keep the arithmetic relative, including a temporary trip past either end.
function t005()
    a = [10, 20]
    GC.@preserve a begin
        p = pointer(a)
        u = UInt(p)
        v = UInt(p + 8)
        (p != C_NULL, u != 0, u < v, v - u, u - v, u + UInt(8) === v, unsafe_load(Ptr{Int}(v)))
    end
end

function t006()
    a = [17]
    GC.@preserve a begin
        p = pointer(a)
        u = UInt(p) - UInt(16)
        v = UInt(p) + UInt(48)
        (Ptr{Int}(u) === p - 16, Ptr{Int}(v) === p + 48, v - u, unsafe_load(Ptr{Int}(u) + 16))
    end
end

# A symbol and a layout have places of their own.
function t007()
    p = Base.unsafe_convert(Ptr{UInt8}, :abcd)
    u = UInt(p)
    q = Ptr{UInt8}(UInt(2) + u)
    (u != 0, q === p + 2, UInt(q) - u, unsafe_load(q))
end

function t008()
    p = Ptr{UInt8}(Core.getfield(Int64, :layout))
    q = Ptr{UInt8}(UInt(p) + UInt(4))
    (p != C_NULL, q === p + 4, q - p, UInt(q) > UInt(p))
end

# Signed casts and whole words held in memory.
function t009()
    p = Base.unsafe_convert(Ptr{UInt8}, :letters)
    q = Ptr{UInt8}(Int(p))
    (p === q, objectid(p) == objectid(q), Int(p) == Int(q))
end

function t010()
    p = Base.unsafe_convert(Ptr{UInt8}, :letters)
    r = Ref(UInt(p) + UInt(1))
    q = Ptr{UInt8}(r[])
    (q === p + 1, unsafe_load(q))
end

# An XOR asks for digits. Undo it and compare with a fresh question.
digits_again(u) = (u ⊻ UInt(85)) ⊻ UInt(85)
function t011()
    a = [37]
    GC.@preserve a begin
        p = pointer(a)
        u = digits_again(UInt(p))
        (u === UInt(p), objectid(u) == objectid(UInt(p)), Ptr{Int}(u) === p, unsafe_load(Ptr{Int}(u)))
    end
end

# Both live buffers need digits. Ask about the second one first.
function t012()
    a = [1]
    b = [2]
    GC.@preserve a b begin
        x = digits_again(UInt(pointer(b)))
        y = digits_again(UInt(pointer(a)))
        (x != y, x == digits_again(UInt(pointer(b))), UInt(pointer(a)) - UInt(pointer(b)) == y - x)
    end
end

# A byte read also asks for digits. This profile is little endian.
function t013()
    p = Base.unsafe_convert(Ptr{UInt8}, :digits)
    r = Ref(UInt(p))
    GC.@preserve r begin
        q = Base.unsafe_convert(Ptr{UInt}, r)
        low = unsafe_load(Ptr{UInt8}(q))
        (low == (UInt(p) & UInt(255)), Ptr{UInt8}(r[]) === p)
    end
end

# Places outside the heap must not share an address.
function t014()
    p = Base.unsafe_convert(Ptr{UInt8}, :digits)
    q = Ptr{UInt8}(Core.getfield(Int64, :layout))
    x = digits_again(UInt(p))
    y = digits_again(UInt(q))
    (x != y, x == digits_again(UInt(p)), y == digits_again(UInt(q)))
end

# Reading an intact word through a pointer keeps the symbol usable.
function t015()
    p = Base.unsafe_convert(Ptr{UInt8}, :alphabet)
    r = Ref(p + 2)
    GC.@preserve r begin
        src = Base.unsafe_convert(Ptr{Ptr{UInt8}}, r)
        q = Ptr{UInt8}(unsafe_load(Ptr{UInt}(src)))
        (p + 2 === q, unsafe_load(q))
    end
end

# Write a word through a raw pointer and read it as a field.
function t016()
    p = Base.unsafe_convert(Ptr{UInt8}, :keyboard)
    r = Ref(UInt(0))
    GC.@preserve r unsafe_store!(Base.unsafe_convert(Ptr{UInt}, r), UInt(p) + UInt(3))
    unsafe_load(Ptr{UInt8}(r[]))
end

# Both a symbolic word and a word made concrete give the same type.
function t017()
    p = Base.unsafe_convert(Ptr{UInt8}, :width)
    u = UInt(p)
    Val{u} === Val{digits_again(u)}
end

# Materialize a symbol pointer as a sequence of bytes and recover the digits.
function t018()
    p = Base.unsafe_convert(Ptr{UInt8}, :hundred)
    r = Ref(UInt(p))
    GC.@preserve r begin
        src = Ptr{UInt8}(Base.unsafe_convert(Ptr{UInt}, r))
        word = UInt(0)
        for i in 1:8
            word |= UInt(unsafe_load(src, i)) << (8 * (i - 1))
        end
        word === UInt(p)
    end
end

# Addition can wrap through zero. A comparison here needs the real digits.
function t019()
    p = Base.unsafe_convert(Ptr{UInt8}, :offset)
    a = digits_again(UInt(p))
    q = p - a
    (q == C_NULL, UInt(q) === UInt(0), UInt(q) < UInt(p))
end

# A pointer and its word in an immutable value. Only one copy has digits.
function t020()
    a = [18]
    GC.@preserve a begin
        p = pointer(a)
        x = (p, UInt(p))
        n = digits_again(UInt(p))
        y = (Ptr{Int}(n), n)
        (x === y, objectid(x) == objectid(y))
    end
end

# Two free variables have separate identities. A bound variable is local
# to its binder, so its private allocation index must not affect the hash.
function t021()
    v = TypeVar(:T)
    w = TypeVar(:T)
    x = objectid(w)
    y = objectid(v)
    (x != y, x == objectid(w), y == objectid(v))
end

# A symbolic pointer can have the same digits as null. The two
# parameters should then describe the same type.
function t022()
    a = [1]
    GC.@preserve a begin
        p = pointer(a)
        q = p - digits_again(UInt(p))
        (q === Ptr{Int}(0), Val{q} === Val{Ptr{Int}(0)})
    end
end
