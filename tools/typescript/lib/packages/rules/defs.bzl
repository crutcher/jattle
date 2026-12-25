"""Rattle's rules, for crates and AnTT libraries that come from packages.

A crate that uses an AnTT library has to list it in its logic, and so does every crate above it, with all of the libraries
in one order. No package can know what is below the others, so these rules collect that as Bazel loads the build.
"""

load("@rattle//bazel:antt.bzl", "AnttLibraryInfo", "antt_library")
load("@rattle//bazel:logic.bzl", "LogicInfo")
load("@rattle//bazel:proofs.bzl", "checked_logic")
load("@rattle//bazel:rules.bzl", _binary = "rattle_binary", _library = "rattle_library", _test = "rattle_test")

TheoryInfo = provider(
    doc = "An AnTT library with a name.",
    fields = {
        "below": "A dict from the name of each library below it to its TheoryInfo.",
        "depth": "The length of the longest chain of libraries below it.",
        "name": "What texts call it.",
        "is_toolchain": "Whether it comes with Rattle, whose own logic may have it.",
        "srcs": "The Files of its src/.",
    },
)

TheoriesInfo = provider(
    doc = "The AnTT libraries that a crate and all the crates below it use.",
    fields = {"theories": "A dict from each one's name to its TheoryInfo."},
)

def _merged(dicts):
    """One dict of them all. Two libraries of one name can't be in one proof."""
    found = {}
    for one in dicts:
        for name, theory in one.items():
            if name in found and found[name].srcs != theory.srcs:
                fail("two AnTT libraries are named %s" % name)
            found[name] = theory
    return found

def _with_below(theories):
    return _merged([it[TheoryInfo].below | {it[TheoryInfo].name: it[TheoryInfo]} for it in theories])

def _theory_impl(ctx):
    library, below = ctx.attr.library[AnttLibraryInfo], _with_below(ctx.attr.deps)
    for target in ctx.attr.toolchain:
        name = target.label.name
        below[name] = TheoryInfo(below = {}, depth = 0, is_toolchain = True, name = name, srcs = target[AnttLibraryInfo].srcs)
    depth = 1 + max([it.depth for it in below.values()] + [0])
    own = TheoryInfo(below = below, depth = depth, is_toolchain = False, name = ctx.attr.library_name, srcs = library.srcs)
    return [ctx.attr.library[DefaultInfo], library, own]

_theory = rule(
    implementation = _theory_impl,
    attrs = {
        "deps": attr.label_list(providers = [TheoryInfo]),
        "library": attr.label(mandatory = True, providers = [AnttLibraryInfo]),
        "library_name": attr.string(mandatory = True),
        "toolchain": attr.label_list(providers = [AnttLibraryInfo]),
    },
)

def antt_theory(name, library_name, folder, theories = [], toolchain = [], axioms = [], jobs = 4, visibility = ["//visibility:public"]):
    """A package that is an AnTT library, from its src/ and antt-project.json.

    Args:
      name: the target's name.
      library_name: what AnTT texts call it.
      folder: where its project file stands, whose mounts are relative to that.
      theories: the packages that it mounts.
      toolchain: the libraries of @rattle//antt that it mounts, but for those that antt_library always has.
      axioms: those that it declares or rests on.
      jobs: how many modules AnTT checks at a time.
      visibility: Bazel's visibility.
    """
    antt_library(
        name = name + ".library",
        axioms = axioms,
        deps = theories + toolchain,
        folder = folder,
        jobs = jobs,
    )
    _theory(name = name, deps = theories, library = name + ".library", library_name = library_name, toolchain = toolchain, visibility = visibility)

def _collect_impl(target, ctx):
    if TheoriesInfo in target:
        return []
    logic = getattr(ctx.rule.attr, "logic", None)
    if type(logic) == "Target" and TheoriesInfo in logic:
        return [logic[TheoriesInfo]]
    below = [it for name in ["deps", "crate"] for it in _as_list(getattr(ctx.rule.attr, name, None))]
    return [TheoriesInfo(theories = _merged([it[TheoriesInfo].theories for it in below if TheoriesInfo in it]))]

def _as_list(value):
    return value if type(value) == "list" else [value] if type(value) == "Target" else []

_collect = aspect(implementation = _collect_impl, attr_aspects = ["deps", "crate", "logic"])

def _sources_impl(ctx):
    base = ctx.attr.base[LogicInfo]
    theories = _merged([_with_below(ctx.attr.theories)] + [it[TheoriesInfo].theories for it in ctx.attr.crates])

    # A crate's logic has to have those of the crates below it, in the same order. A library's depth is its own.
    theories = {name: theories[name] for _, name in sorted([(it.depth, name) for name, it in theories.items()])}
    roots, lines, files = {}, ["cat " + base.hashes.path], []
    for name, theory in theories.items():
        if name in base.roots:
            if theory.is_toolchain:
                continue
            fail("Rattle's logic already has a library named %s" % name)
        root = sorted(theory.srcs, key = lambda file: len(file.dirname))[0]
        paths = [it.path.removeprefix(root.dirname + "/") for it in theory.srcs]
        roots[name] = root
        files += theory.srcs
        lines.append("bash %s %s '%s' %s" % (ctx.file._script.path, name, root.dirname, " ".join(paths)))
    hashes = ctx.actions.declare_file(ctx.label.name + ".hashes")
    ctx.actions.run_shell(
        command = "set -e\nexec > %s\n%s" % (hashes.path, "\n".join(lines)),
        inputs = [ctx.file._script, base.hashes] + files,
        outputs = [hashes],
    )
    sources = depset(files, transitive = [base.sources])
    return [
        DefaultInfo(files = sources),
        LogicInfo(bases = base.bases + [base.hashes], checked = None, hashes = hashes, roots = base.roots | roots, sources = sources),
        TheoriesInfo(theories = theories),
    ]

_sources = rule(
    implementation = _sources_impl,
    attrs = {
        "base": attr.label(default = "@rattle//bazel:linux_logic", providers = [LogicInfo]),
        "crates": attr.label_list(aspects = [_collect]),
        "theories": attr.label_list(providers = [TheoryInfo]),
        "_script": attr.label(default = "@rattle//bazel:hash_library.sh", allow_single_file = True),
    },
)

def _chosen_impl(ctx):
    theories = ctx.attr.sources[TheoriesInfo]
    chosen = ctx.attr.checked if theories.theories else ctx.attr.usual
    return [chosen[DefaultInfo], chosen[LogicInfo], theories]

_chosen = rule(
    implementation = _chosen_impl,
    attrs = {
        "checked": attr.label(providers = [LogicInfo]),
        "sources": attr.label(providers = [TheoriesInfo]),
        "usual": attr.label(default = "@rattle//bazel:checked_logic", providers = [LogicInfo]),
    },
)

def theories_logic(name, theories = [], crates = [], axioms = [], visibility = None):
    """A crate's `logic`: Rattle's own, with `theories` and those that `crates` use."""
    _sources(name = name + ".sources", crates = crates, theories = theories)
    checked_logic(name = name + ".checked", axioms = axioms, base = "@rattle//bazel:checked_linux_logic", logic = name + ".sources")
    _chosen(name = name, checked = name + ".checked", sources = name + ".sources", visibility = visibility)

# Rattle's own rules, with `theories`: the AnTT libraries that the crate's specs and proofs import.

def _logic_for(name, theories, crates, axioms):
    theories_logic(name + ".logic", theories, crates, [it for it in axioms if "." in it])
    return name + ".logic"

def rattle_library(name, theories = [], deps = [], test_deps = [], axioms = [], **kwargs):
    logic = _logic_for(name, theories, deps + test_deps, axioms)
    _library(name = name, axioms = axioms, deps = deps, logic = logic, test_deps = test_deps, **kwargs)

def rattle_binary(name, theories = [], deps = [], test_deps = [], axioms = [], **kwargs):
    logic = _logic_for(name, theories, deps + test_deps, axioms)
    _binary(name = name, axioms = axioms, deps = deps, logic = logic, test_deps = test_deps, **kwargs)

rattle_test = _test
