try catch end
try a catch end
try a catch e end
try a catch e b end
try a catch e; b end
try a catch; b end
try
    a
catch
end
try
    a
catch
    b
end
try
    a
catch e
    b
end
try
    a
catch e
end
try
    a
catch e
    b
    c
end
try
    a
finally
    b
end
try
    a
catch
    b
finally
    c
end
try
    a
catch e
    b
finally
    c
end
try
    a
catch
    b
else
    c
end
try
    a
catch e
    b
else
    c
end
try
    a
catch e
    b
else
    c
finally
    d
end
try a finally b end
try a catch e b finally c end
try a catch e b else c end
try a catch e b else c finally d end
try; a; catch; b; finally; c; end
try
catch
else
finally
end
try
    try
        a
    catch
        b
    end
catch e
    c
end
x = try a catch; b end
x = try
    a
catch
    b
end
f(try a catch; b end)
try a catch (e) b end
try a catch $e b end
try a catch e
    rethrow(e) end
try
    a
catch e # comment
    b
end
try
    return a
catch
    return b
finally
    c
end
