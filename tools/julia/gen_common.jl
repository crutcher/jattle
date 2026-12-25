# What the table generators share (#1773): the repository's root, the check that this is the reference
# Julia (`tools/reference_julia`), and a crate's directory, wherever its group puts it (#778). Each
# generator includes it first.
const ROOT = dirname(dirname(@__DIR__))
const REFERENCE = VersionNumber(strip(read(joinpath(ROOT, "tools", "reference_julia"), String)))
VERSION == REFERENCE || error("the reference is Julia $REFERENCE, and this is $VERSION")
crate_path(name) = readchomp(`bun $(joinpath(ROOT, "tools", "typescript", "src", "crate_dirs.ts")) $name`)
