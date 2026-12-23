#!/bin/bash
# Checks Demo.antt as a module of lower's proofs/, the way `bazel run //crates/verne/lower:lower.dev`
# would, without a Bazel build: it reuses the runfiles of a `lower.dev` that some Bazel output base has
# already built at 7f00e9a (any worktree's), repointing its sources at this checkout and its
# dependencies' artefacts at an output base that holds them, and adds Demo.antt beside the proofs.
#
#   DEV=/path/to/bazel-bin/crates/verne/lower/lower.dev ARTEFACTS=/path/to/output_base/ \
#     docs/frontier/reviews/11/check_demo.sh [STATE_DIR]
#
# DEV's own output base is the prefix its runfiles' links start with; ARTEFACTS (with a trailing slash)
# replaces it, so that a session that rebuilds DEV's base mid-run doesn't change what this reads. The
# theorem step runs as a trial (`--trial`), with antt's cache in STATE_DIR (seed it with a copy of
# ARTEFACTS' `lower.theorem.cache` to skip rechecking lower's own proofs: a seeded run takes seconds).
# It runs at nice 19 on CPUs 16-31, as docs/frontier/reviews/README.md asks.
#
# Measured on 2026-12-23 (review of RFC 11): the whole file adds about one second of wall time to a
# 1.8 s run that loads lower's cached proofs, at about 1 GB peak.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../../.." && pwd)
state=${1:-$here/.state}
: "${DEV:?set DEV to a built lower.dev script}"
: "${ARTEFACTS:?set ARTEFACTS to a Bazel output base, with a trailing slash}"
runfiles=$DEV.runfiles
devbase=$(readlink "$runfiles/rattle+/rattle" | sed -E 's#(.*/_bazel_[^/]+/[0-9a-f]+/).*#\1#')
devsrc=$(readlink "$runfiles/_main/crates/verne/lower/src/lib.rt" | sed 's#crates/verne/lower/src/lib.rt$##')
forest=$state/runfiles
mkdir -p "$state"
rm -rf "$forest"
(cd "$runfiles" && find . -type l) | while read -r link; do
  target=$(readlink "$runfiles/$link")
  case "$target" in
    "$devbase"*) target=$ARTEFACTS${target#"$devbase"} ;;
    "$devsrc"*) target=$root/${target#"$devsrc"} ;;
  esac
  mkdir -p "$forest/$(dirname "$link")"
  ln -s "$target" "$forest/$link"
done
proofs=$forest/_main/crates/verne/lower/proofs
rm "$proofs/Lib.antt"
sed 's/^pub mod Front$/pub mod Front\npub mod Demo/' "$root/crates/verne/lower/proofs/Lib.antt" > "$state/ProofsLib.antt"
ln -s "$state/ProofsLib.antt" "$proofs/Lib.antt"
ln -s "$here/Demo.antt" "$proofs/Demo.antt"
command=$(grep -o "^\./\.\./rattle+/rattle theorem.*src/lib.rt'" "$DEV" \
  | sed "s|--threads \"\$(nproc)\" \"\$@\"|--threads 6|; s|--output \"\$state/theorem\"|--output '$state/theorem'|" \
  | sed "s|'crates/verne/lower/src/lib.rt'$|'--antt' 'Demo.antt=crates/verne/lower/proofs/Demo.antt' 'crates/verne/lower/src/lib.rt'|")
cd "$forest/_main"
cmp -s ../rattle+/bazel/logic.hashes "$state/logic" || { rm -rf "$state/theorem.cache"; cat ../rattle+/bazel/logic.hashes > "$state/logic"; }
mkdir -p "$state/theorem.cache"
eval "exec nice -n 19 taskset -c 16-31 $command"
