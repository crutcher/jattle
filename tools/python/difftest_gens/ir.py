"""ir's operations for tools/python/difftest.py (#1905). Its programs are lowering's (`irprog`, in
lower.py). `GENERATORS` and `CRATE` have one entry a line, so that two layers' additions merge.
"""
from crate_dirs import crate_path
from difftest_gens.common import *  # noqa: F401,F403


def ir_wires(lines, julia):
    """ir's cases as its driver reads them (#1905): each program (`code T`, `xcode T`) replaced by Julia's
    lowered code for it in the wire form of tools/julia/difftest/ir.jl (`wire T`), which `julia` asks of
    the same oracle process that answers the cases. The driver checks and shows that code as `ir` does;
    Julia shows it from its own `CodeInfo`s."""
    wires = julia(["wire " + text.split()[1] for text in lines])
    return [text.split()[0] + " " + w for text, w in zip(lines, wires)]


GENERATORS = {
}

CRATE = {
    "driver": f"//{crate_path('ir')}/driver:ir_driver_unproved",
    "binary": f"bazel-bin/{crate_path('ir')}/driver/ir_driver_unproved",
    # Julia's lowered code of a program, read by `ir` (#1905): `code`, each code checked by `well_formed`
    # and shown by `ir`'s `Show`, which must agree with tools/julia/difftest/irshow.jl; `xcode`, the same
    # after a round trip through xir (`embed`, then `erase`).
    "ops": {
        "code": ["irprog"],
        "xcode": ["irprog"],
    },
    # The driver's cases: Julia's lowered code in place of each program.
    "prepare": ir_wires,
}
