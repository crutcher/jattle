# Runs one of Julia's own test files, ENV["SUITE_FILE"], a top-level statement at a time, and prints a line after each: its number,
# and how many tests passed, failed and threw so far. Statements in ENV["SUITE_SKIP"] are left out. Works on rc1 and on the kernel.
using Test, Random
let path = ENV["SUITE_FILE"], skip = split(get(ENV, "SUITE_SKIP", ""), ',')
    task_local_storage(:SOURCE_PATH, path)
    tests = Test.DefaultTestSet(basename(path))
    program = Meta.parseall(read(path, String); filename = path)
    n = 0
    for x in program.args
        x isa LineNumberNode && continue
        n += 1
        string(n) in skip && continue
        println(stderr, "START ", n)
        broke = ""
        try
            Test.@with_testset tests Core.eval(Main, x)
        catch e
            while e isa LoadError
                e = e.error
            end
            broke = string(" threw ", typeof(e))
        end
        c = Test.get_test_counts(tests)
        println(stderr, "DONE ", n, " ", c.passes + c.cumulative_passes, " ", c.fails + c.cumulative_fails, " ", c.errors + c.cumulative_errors, broke)
    end
    println(stderr, "END ", n)
end
