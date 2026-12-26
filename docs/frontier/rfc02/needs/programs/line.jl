function t004()
    print("ready>")
    n = 0
    while read(stdin, UInt8) != 0x0a
        n = n + 1
    end
    return n
end
