# A fresh process. Keep transcript paths independent of the checkout.
function probe(f, key, call)
    result = try
        repr(f())
    catch e
        sprint(showerror, e)
    end
    println(key, '\t', call, '\t', replace(result, '\n' => "\\n", '\t' => "\\t"))
end
macro sample(key, call)
    :(probe(() -> $(esc(call)), $(string(key)), $(string(call))))
end

baremodule Target end
jl_load_(m::Module, filename::String) = ccall(:jl_load_, Any, (Any, Any), m, filename)
function jl_prepend_cwd(filename::String)
    path = ccall(:jl_prepend_cwd, Any, (Any,), filename)
    @assert startswith(path, pwd())
    "<cwd>" * chop(path, head=length(pwd()), tail=0)
end
cd(@__DIR__) do
    @sample jl_load_ jl_load_(Target, "value.inc")
    @sample jl_load_ jl_load_(Target, "empty.inc")
    @sample jl_load_ jl_load_(Target, "")
    @sample jl_prepend_cwd jl_prepend_cwd("int.jl")
    @sample jl_prepend_cwd jl_prepend_cwd("/absolute")
    @sample jl_prepend_cwd jl_prepend_cwd("a/../b")
    @sample jl_prepend_cwd jl_prepend_cwd(repeat("x", 2048))
end
@assert Target.disk_value == 29

# Replace the address with bytes at offsets 0 through sizeof(s), inclusive.
function jl_string_ptr_bytes(s::String)
    GC.@preserve s begin
        p = ccall(:jl_string_ptr, Ptr{UInt8}, (Any,), s)
        [unsafe_load(p, i) for i in 1:(sizeof(s) + 1)]
    end
end
@sample jl_string_ptr jl_string_ptr_bytes("µ")
@sample jl_string_ptr jl_string_ptr_bytes("a\0b")
@sample jl_string_ptr jl_string_ptr_bytes("")

# Return the C result plus the bytes received on a fresh pipe after close.
function capture(f)
    p = Pipe()
    try
        result = redirect_stdout(p) do
            f(Core.io_pointer(Core.stdout))
        end
        close(p.in)
        (result, read(p.out))
    finally
        close(p)
    end
end
putb(stream, b::UInt8) = ccall(:jl_uv_putb, Cvoid, (Ptr{Cvoid}, UInt8), stream, b)
function puts(stream, s::String, n::Int)
    @assert 0 <= n <= sizeof(s)
    ccall(:jl_uv_puts, Cvoid, (Ptr{Cvoid}, Ptr{UInt8}, Csize_t), stream, s, n)
end
jl_uv_putb(b) = capture(stream -> putb(stream, b))
jl_uv_puts(s, n) = capture(stream -> puts(stream, s, n))
function flush_after(s)
    capture() do stream
        isempty(s) || puts(stream, s, sizeof(s))
        ccall(:jl_uv_flush, Cvoid, (Ptr{Cvoid},), stream)
    end
end
@sample jl_uv_putb jl_uv_putb(0x41)
@sample jl_uv_putb jl_uv_putb(0x00)
@sample jl_uv_putb jl_uv_putb(0xff)
@sample jl_uv_puts jl_uv_puts("abc", 2)
@sample jl_uv_puts jl_uv_puts("a\0b", 3)
@sample jl_uv_puts jl_uv_puts("abc", 0)
@sample jl_uv_flush flush_after("A")
@sample jl_uv_flush flush_after("B\n")
@sample jl_uv_flush flush_after("")
