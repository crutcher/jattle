# RFC 01 review: `showerror` is an ordinary method a program extends, and Julia's report of an uncaught
# exception calls it. Run: `julia +1.14.0-rc1 showerror.jl` (exit status 1, the custom text on stderr).
struct MyError <: Exception end
Base.showerror(io::IO, ::MyError) = print(io, "custom text from the program")
throw(MyError())
