function t005()
    parent = current_task()
    child = Task(() -> begin
        n = yieldto(parent, 19)
        yieldto(parent, n + 2)
    end)
    first = yieldto(child)
    return yieldto(child, first * 2)
end
