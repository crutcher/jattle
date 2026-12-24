"""AnTT itself, for checking `.antt` files without the Rattle compiler: `@antt//:antt`, `@antt//:std` and `@antt//:native`."""

_BUILD = """
package(default_visibility = ["//visibility:public"])

exports_files(["antt"])

filegroup(name = "std", srcs = ["lib/antt-project.json"] + glob(["lib/src/**/*.antt"]))

filegroup(name = "native", srcs = ["lib/native/antt-project.json"] + glob(["lib/native/src/**/*.antt"]))
"""

def _antt_impl(rctx):
    rattle = rctx.path(Label("@rattle//:BUILD.bazel")).dirname
    antt = rattle.get_child("build", "cargo", "x86_64-unknown-linux-musl", "release", "antt")
    if not antt.exists:
        fail("%s is missing. `build_antt`, the first step of Rattle's bootstrap, builds it alone: see docs/TOOLCHAIN.md" % antt)
    rctx.symlink(antt, "antt")
    rctx.symlink(rattle.get_child("antt", "lib"), "lib")
    rctx.file("BUILD.bazel", _BUILD, executable = False)

# Rattle's own `@antt_src` would build AnTT again, with a Rust toolchain that only Rattle's workspace sets up.
antt = repository_rule(
    doc = "The `antt` that Rattle's bootstrap built, which tools/shell/spec_check.sh also runs, and its libraries.",
    implementation = _antt_impl,
    local = True,
)
