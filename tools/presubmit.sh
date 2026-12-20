#!/bin/bash
# The check that stands in for CI: run it before a pull request is pushed or merged.
#
#   tools/presubmit.sh                 check the commit that is checked out
#   tools/presubmit.sh --no-build      skip Bazel, to try the other steps. This is never a pass.
#   tools/presubmit.sh --install-hook  make `git push` refuse a commit that hasn't passed
#
# A pass writes the commit's hash to build/presubmit.ok, which the hook reads.

set -euo pipefail
cd "$(dirname "$0")/.."

reference_julia=1.13.5
stamp=build/presubmit.ok

if [ "${1:-}" = --install-hook ]; then
  hook=$(git rev-parse --git-path hooks/pre-push)
  cat > "$hook" <<'EOF'
#!/bin/bash
# Installed by tools/presubmit.sh. Refuses to push a commit that the presubmit hasn't passed.
root=$(git rev-parse --show-toplevel)
passed=$(cat "$root/build/presubmit.ok" 2> /dev/null || true)
while read -r _ local_hash _ _; do
  case $local_hash in
    0000000000000000000000000000000000000000 | "$passed") ;;
    *)
      echo "error: $local_hash hasn't passed tools/presubmit.sh (the last pass was ${passed:-none})" >&2
      exit 1
      ;;
  esac
done
EOF
  chmod +x "$hook"
  echo "Installed $hook"
  exit 0
fi

build=yes
[ "${1:-}" = --no-build ] && build=no
rm -f "$stamp"

step() { echo; echo "== $1"; }
fail() { echo "error: $1" >&2; exit 1; }

step "The working tree is clean"
[ -z "$(git status --porcelain)" ] || fail "there are changes that aren't committed, so what passes isn't what is pushed"

step "Rattle is at its pin"
pin=$(grep -oE '\b[0-9a-f]{40}\b' docs/TOOLCHAIN.md | head -1)
rattle=$(sed -En 's|^common --override_module=rattle=(.*)/rattle$|\1|p' user.bazelrc 2> /dev/null || true)
rattle=${rattle:-../rattle}
[ -d "$rattle/.git" ] || fail "there is no Rattle checkout at $rattle (see docs/TOOLCHAIN.md)"
found=$(git -C "$rattle" rev-parse HEAD)
[ "$found" = "$pin" ] || fail "Rattle is at $found, and docs/TOOLCHAIN.md pins $pin"
if [ $build = yes ]; then
  [ -x "$rattle/rattle/build/rattle" ] || fail "the compiler isn't built: $rattle/rattle/build/rattle is missing"
fi
echo "$pin"

step "No shipped target skips its proofs"
# A target may skip proofs only if its name ends in _unproved, which marks one for running and timing.
python3 - <<'EOF' || fail "a target skips proofs: name it NAME_unproved if it is only for development"
import pathlib, re, subprocess, sys
bad = 0
for path in subprocess.run(["git", "ls-files", "*BUILD.bazel"], capture_output=True, text=True).stdout.split():
    for rule in re.split(r"^\)", pathlib.Path(path).read_text(), flags=re.M):
        skips = re.search(r"proved\s*=\s*False|\bunproved(_tests)?\s*=|\baxioms\s*=", rule)
        name = re.search(r'name\s*=\s*"([^"]*)"', rule)
        if skips and not (name and name.group(1).endswith("_unproved")):
            print(f"{path}: {name.group(1) if name else '?'}: {skips.group(0)}", file=sys.stderr)
            bad += 1
sys.exit(1 if bad else 0)
EOF
echo "none"

if [ $build = yes ]; then
  step "Everything builds, and every proof checks"
  bazel build //...

  step "The tests pass"
  bazel test //...
fi

step "The tools' own tests pass"
python3 -m unittest discover -s tools -p '*_test.py' 2>&1 | tail -3
python3 -m unittest discover -s tools -p '*_test.py' > /dev/null 2>&1 || fail "a test of tools/ fails"
for known in tests/mutants/*.txt; do
  name=$(basename "$known" .txt)
  tools/mutants.py "//crates/$name:$name" "crates/$name/src/lib.rt" --check-known > /dev/null || fail "$known lists a mutant that the source no longer makes"
done

step "The differential tests agree with Julia $reference_julia"
if [ $build = yes ] && [ "$(julia --startup-file=no -e 'print(VERSION)' 2> /dev/null || true)" = "$reference_julia" ]; then
  for crate in $(python3 -c 'import sys; sys.path.insert(0, "tools"); import difftest; print(" ".join(sorted(difftest.CRATES)))'); do
    tools/difftest.py "$crate" --fuzz 5000 --seed 1 || fail "$crate differs from Julia"
  done
else
  echo "warning: skipped, since julia $reference_julia isn't on the path or Bazel was skipped" >&2
fi

step "The conformance expectations are what Julia $reference_julia gives"
if [ "$(julia --startup-file=no -e 'print(VERSION)' 2> /dev/null || true)" = "$reference_julia" ]; then
  tests/conformance/regenerate.sh
  [ -z "$(git status --porcelain tests/conformance)" ] ||
    fail "regenerating changed the expected output: $(git status --porcelain tests/conformance | head -5)"
  echo "unchanged"
else
  echo "warning: skipped, since julia $reference_julia isn't on the path" >&2
fi

echo
if [ $build = no ]; then
  echo "The steps that ran passed, but Bazel was skipped: this is NOT a pass."
  exit 2
fi
mkdir -p build
git rev-parse HEAD > "$stamp"
echo "Presubmit passed for $(cat "$stamp")."
