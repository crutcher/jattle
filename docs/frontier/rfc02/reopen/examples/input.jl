# A normal return, one byte of input, and two writes of the same value.
function keep()
    cells = [0, 1, 2]
    alias = cells
    v = Int(read(stdin, UInt8))
    cells[3] = v
    alias[3] = v
    note = (amount=v, values=cells)
    return cells[3]
end

keep()
