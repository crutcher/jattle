#!/bin/bash
# Checks WorldFrame.antt and StoreFrame.antt as modules of dispatch's proofs/, by dispatch's theorem step as a trial, with no
# Bazel build. It reuses the runfiles forest that check_demo.sh made in STATE_DIR (Rattle, its logic and
# its library), adds dispatch's sources from this checkout and its dependencies' artefacts from
# ARTEFACTS, and adds WorldFrame.antt and StoreFrame.antt beside dispatch's proofs.
#
#   ARTEFACTS=/path/to/output_base/ docs/frontier/reviews/11/check_worldframe.sh STATE_DIR
#
# ARTEFACTS must hold `bazel build //crates/verne/dispatch` at 7f00e9a; its dispatch.theorem.cache seeds
# the trial's cache, so the run rechecks only the two files. Measured on 2026-12-23 (review of RFC 11):
# 1.8-2.8 s wall for WorldFrame.antt; with it cached, 0.9 s for a run that checks StoreFrame.antt. Nice 19, CPUs 16-31.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../../.." && pwd)
state=${1:?give the STATE_DIR check_demo.sh used}
: "${ARTEFACTS:?set ARTEFACTS to a Bazel output base, with a trailing slash}"
bin=${ARTEFACTS}execroot/_main/bazel-out/k8-fastbuild/bin
main=$state/runfiles/_main
[ -x "$main/../rattle+/rattle" ] || { echo "run check_demo.sh with STATE_DIR=$state first" >&2; exit 2; }
for c in crates/verne/types/types crates/rattle/facts/facts; do
  for x in "$bin/$c".rti "$bin/$c".contracts "$bin/$c".contracts.below "$bin/$c".contracts.cache "$bin/$c".contracts.layouts; do
    [ -e "$x" ] && ln -sfn "$x" "$main/$(dirname "$c")/$(basename "$x")"
  done
done
d=$main/crates/verne/dispatch
rm -rf "$d"
mkdir -p "$d/src" "$d/specs" "$d/lemmas" "$d/proofs"
for f in src/lib.rt src/tests.rt specs/Lemmas.antt specs/Lib.antt lemmas/Dispatch.antt proofs/Answers.antt proofs/Invariants.antt; do
  ln -s "$root/crates/verne/dispatch/$f" "$d/$f"
done
sed 's/^pub mod Answers$/pub mod Answers\npub mod WorldFrame\npub mod StoreFrame/' "$root/crates/verne/dispatch/proofs/Lib.antt" > "$state/DispatchProofsLib.antt"
ln -s "$state/DispatchProofsLib.antt" "$d/proofs/Lib.antt"
ln -s "$here/WorldFrame.antt" "$d/proofs/WorldFrame.antt"
ln -s "$here/StoreFrame.antt" "$d/proofs/StoreFrame.antt"
ds=$state/dispatch
mkdir -p "$ds"
cmp -s "$main/../rattle+/bazel/logic.hashes" "$ds/logic" || { rm -rf "$ds/theorem.cache"; cat "$main/../rattle+/bazel/logic.hashes" > "$ds/logic"; }
[ -d "$ds/theorem.cache" ] || { cp -r "$bin/crates/verne/dispatch/dispatch.theorem.cache" "$ds/theorem.cache"; chmod -R u+w "$ds/theorem.cache"; }
cd "$main"
exec nice -n 19 taskset -c 16-31 ./../rattle+/rattle theorem --threads 6 --untracked --output "$ds/theorem" '--trial' '--crate-name' 'dispatch' '--logic-hashes' '../rattle+/bazel/logic.hashes' '--checked-logic' '../rattle+/bazel/checked_logic' \
  '--logic' 'std=../rattle+/antt/lib/src' \
  '--logic' 'native=../rattle+/antt/lib/native/src' \
  '--logic' 'collections=../rattle+/antt/port/collections/src' \
  '--logic' 'seplogic=../rattle+/antt/port/seplogic/src' \
  '--logic' 'RattleIntegers=../rattle+/logic/semantics/integers/src' \
  '--logic' 'RattleTrees=../rattle+/logic/semantics/trees/src' \
  '--logic' 'RattleIeee=../rattle+/logic/semantics/ieee/src' \
  '--logic' 'RattleLanguage=../rattle+/logic/semantics/language/src' \
  '--logic' 'RattleTypeCheck=../rattle+/logic/guarantees/typecheck/src' \
  '--logic' 'RattleMemory=../rattle+/logic/semantics/memory/src' \
  '--logic' 'RattleDenotation=../rattle+/logic/semantics/denotation/src' \
  '--logic' 'RattleMachine=../rattle+/logic/semantics/machine/src' \
  '--logic' 'RattleGuarantees=../rattle+/logic/guarantees/src' \
  '--logic' 'RattleLinuxInputs=../rattle+/logic/linux/inputs/src' \
  '--logic' 'RattleAssembly=../rattle+/logic/assembly/src' \
  '--logic' 'RattleRoutines=../rattle+/logic/routines/src' \
  '--logic' 'RattleCallTable=../rattle++call_table+call_table/src' \
  '--logic' 'RattleLinux=../rattle+/logic/linux/calls/src' \
  '--logic' 'RattleAssertions=../rattle+/logic/assertions/src' \
  '--logic' 'RattleTriples=../rattle+/logic/triples/src' \
  '--logic' 'RattleOwnership=../rattle+/logic/ownership/src' \
  '--logic' 'RattleSpecs=../rattle+/logic/specs/src' \
  '--logic' 'RattleLinuxSignatures=../rattle+/logic/linux/signatures/src' \
  '--logic' 'RattleDescriptions=../rattle+/logic/descriptions/src' \
  '--logic' 'RattleGenerated=../rattle+/logic/generated/src' \
  '--logic' 'RattleSep=../rattle+/logic/sep/src' \
  '--logic' 'RattleTypes=../rattle+/logic/types/src' \
  '--logic' 'RattleContracts=../rattle+/logic/contracts/src' \
  '--logic' 'RattleStatements=../rattle+/logic/statements/src' \
  '--logic' 'RattleCoroutines=../rattle+/logic/coroutines/src' \
  '--logic' 'RattleTyping=../rattle+/logic/typing/src' \
  '--logic' 'RattleFutures=../rattle+/logic/futures/src' \
  '--logic' 'RattleGlue=../rattle+/logic/glue/src' \
  '--logic' 'reals=../rattle+/antt/lib/reals/src' \
  '--logic' 'RattleFloats=../rattle+/logic/floats/src' \
  '--logic' 'RattleForeign=../rattle+/logic/foreign/src' \
  '--logic' 'RattleSwapping=../rattle+/logic/swapping/src' \
  '--logic' 'text=../rattle+/antt/lib/native-text/src' \
  '--logic' 'RattleChecker=../rattle+/logic/checker/src' \
  '--logic' 'RattleLinuxDescriptors=../rattle+/logic/linux/descriptors/src' \
  '--logic' 'RattleReordering=../rattle+/logic/reordering/src'  \
  --interface ../rattle+/library/core/core.rti \
  --interface crates/rattle/facts/facts.rti \
  --interface crates/verne/types/types.rti \
  --interface ../rattle+/library/std/std.rti  \
  --contracts ../rattle+/library/core/core.contracts \
  --contracts ../rattle+/library/os/os.contracts \
  --contracts ../rattle+/library/access/access.contracts \
  --contracts ../rattle+/library/global/global.contracts \
  --contracts ../rattle+/library/alloc/alloc.contracts \
  --contracts ../rattle+/library/heap/heap.contracts \
  --contracts ../rattle+/library/std/std.contracts  \
  --contracts crates/rattle/facts/facts.contracts \
  --contracts crates/verne/types/types.contracts  \
  --records ../rattle+/library/core/core.contracts.records \
  --records ../rattle+/library/os/os.contracts.records \
  --records ../rattle+/library/access/access.contracts.records \
  --records ../rattle+/library/global/global.contracts.records \
  --records ../rattle+/library/alloc/alloc.contracts.records \
  --records ../rattle+/library/heap/heap.contracts.records \
  --records ../rattle+/library/std/std.contracts.records  \
  --records crates/rattle/facts/facts.contracts.records \
  --records crates/rattle/show/show.contracts.records \
  --records crates/math/nat/nat.contracts.records \
  --records crates/verne/base/base.contracts.records \
  --records crates/verne/types/types.contracts.records  \
  --spec Lemmas/Dispatch.antt=crates/verne/dispatch/lemmas/Dispatch.antt \
  --spec Lemmas.antt=crates/verne/dispatch/specs/Lemmas.antt \
  --spec Lib.antt=crates/verne/dispatch/specs/Lib.antt  \
  --antt Answers.antt=crates/verne/dispatch/proofs/Answers.antt \
  --antt Invariants.antt=crates/verne/dispatch/proofs/Invariants.antt \
  --antt Lib.antt=crates/verne/dispatch/proofs/Lib.antt \
  --antt WorldFrame.antt=crates/verne/dispatch/proofs/WorldFrame.antt \
  --antt StoreFrame.antt=crates/verne/dispatch/proofs/StoreFrame.antt crates/verne/dispatch/src/lib.rt
