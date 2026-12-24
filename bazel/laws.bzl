"""`law_fixtures_test`: a crate's lemmas in use, and false claims that AnTT must refuse (#843)."""

def _law_fixtures_test_impl(ctx):
    package = ctx.label.package
    script = ctx.actions.declare_file(ctx.label.name + ".sh")
    ctx.actions.write(script, "#!/bin/sh\nexec python3 -B %s %s --antt %s --lib %s --crate-dir %s\n" % (
        ctx.file._runner.short_path,
        package.split("/")[-1],
        ctx.file._antt.short_path,
        ctx.file._antt.short_path.rpartition("/")[0] + "/lib",
        package,
    ), is_executable = True)
    files = [ctx.file._runner, ctx.file._antt] + ctx.files.srcs + ctx.files.lemmas + ctx.files._libraries
    return [DefaultInfo(executable = script, runfiles = ctx.runfiles(files))]

_law_fixtures_test = rule(
    implementation = _law_fixtures_test_impl,
    test = True,
    attrs = {
        "lemmas": attr.label_list(allow_files = [".antt"], mandatory = True),
        "srcs": attr.label_list(allow_files = [".antt"], mandatory = True),
        "_antt": attr.label(default = "@antt//:antt", allow_single_file = True),
        "_libraries": attr.label_list(default = ["@antt//:std", "@antt//:native"]),
        "_runner": attr.label(default = "//tools/python:law_fixtures.py", allow_single_file = True),
    },
)

def law_fixtures_test(name, **kwargs):
    """Checks each file of this crate's `laws/accept/` and `laws/reject/` against its header.

    tools/python/law_fixtures.py says what a header holds, and which of the crate's `lemmas/` a fixture can import.
    """
    _law_fixtures_test(
        name = name,
        size = "small",
        # A few seconds of CPU, but `small`'s minute is short on a crowded machine.
        timeout = "moderate",
        tags = ["cpu:4"],
        srcs = native.glob(["laws/**/*.antt"]),
        lemmas = native.glob(["lemmas/*.antt"]) + ["specs/Lemmas.antt"],
        **kwargs
    )
