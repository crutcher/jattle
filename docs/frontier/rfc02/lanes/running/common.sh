# Where the toolchain, its library and its logic are. Everything can be set from outside.
: "${RATTLE_SOURCE:=/home/dev/src/crutcher/rattle/rattle}"  # a checkout of Rattle: the logic's sources
: "${BAZEL_ROOT:=/home/dev/.cache/bazel/_bazel_dev/9c900c50044b4014bbae3f78a41e2b7c}"  # any Bazel output root that has built Rattle's std
: "${RATTLE_OUT:=$BAZEL_ROOT/execroot/_main/bazel-out/k8-fastbuild/bin/external/rattle+}"
: "${CALL_TABLE:=$BAZEL_ROOT/external/rattle++call_table+call_table}"
: "${RATTLE:=/home/dev/.local/share/rattle-toolchains/3237c149/rattle}"
: "${THREADS:=6}"
LOGIC=(--logic-hashes "$RATTLE_OUT/bazel/logic.hashes" --checked-logic "$RATTLE_OUT/bazel/checked_logic")
logic() { for pair in "$@"; do LOGIC+=(--logic "${pair%%=*}=$RATTLE_SOURCE/${pair#*=}/src"); done; }
logic std=antt/lib native=antt/lib/native collections=antt/port/collections seplogic=antt/port/seplogic \
  RattleIntegers=logic/semantics/integers RattleTrees=logic/semantics/trees RattleIeee=logic/semantics/ieee \
  RattleLanguage=logic/semantics/language RattleTypeCheck=logic/guarantees/typecheck RattleMemory=logic/semantics/memory \
  RattleDenotation=logic/semantics/denotation RattleMachine=logic/semantics/machine RattleGuarantees=logic/guarantees \
  RattleLinuxInputs=logic/linux/inputs RattleAssembly=logic/assembly RattleRoutines=logic/routines
LOGIC+=(--logic "RattleCallTable=$CALL_TABLE/src")
logic RattleLinux=logic/linux/calls RattleAssertions=logic/assertions RattleTriples=logic/triples \
  RattleOwnership=logic/ownership RattleSpecs=logic/specs RattleLinuxSignatures=logic/linux/signatures \
  RattleDescriptions=logic/descriptions RattleGenerated=logic/generated RattleSep=logic/sep RattleTypes=logic/types \
  RattleContracts=logic/contracts RattleStatements=logic/statements RattleCoroutines=logic/coroutines \
  RattleTyping=logic/typing RattleFutures=logic/futures RattleGlue=logic/glue reals=antt/lib/reals \
  RattleFloats=logic/floats RattleForeign=logic/foreign RattleSwapping=logic/swapping text=antt/lib/native-text \
  RattleChecker=logic/checker RattleLinuxDescriptors=logic/linux/descriptors RattleReordering=logic/reordering
BELOW=(core os access global alloc heap std)
CRATE=(); for l in core std; do CRATE+=(--interface "$RATTLE_OUT/library/$l/$l.rti"); done
for l in "${BELOW[@]}"; do CRATE+=(--contracts "$RATTLE_OUT/library/$l/$l.contracts"); done
files() { local f; for f in "$2"/*.antt; do [ -f "$f" ] && CRATE+=("$1" "$(basename "$f")=$f"); done; }
: "${BLOCKS:=/home/dev/src/crutcher/jattle/.claude/worktrees/rfc-meta-write/docs/frontier/meta/rfc02/blocks/antt/src}"  # the model of blocks: `Together`
STATE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/.state

# Adds the model to the logic, so that a proof about the code can name it. Only its own modules are checked here, once.
model() {
  local own=$STATE/logic && mkdir -p "$own"
  { cat "$RATTLE_OUT/bazel/logic.hashes"; (cd "$BLOCKS" && bash "$RATTLE_SOURCE/bazel/hash_library.sh" blocks . $(ls *.antt | sort)); } > "$own/new"
  LOGIC[1]=$own/hashes; LOGIC+=(--logic "blocks=$BLOCKS")
  if ! cmp -s "$own/new" "$own/hashes"; then
    rm -rf "$own/checked"; cp "$own/new" "$own/hashes"; cp -RL "${LOGIC[3]}" "$own/checked"; chmod -R u+w "$own/checked"
    nice -n 19 "$RATTLE" logic --crate-name logic --threads "$THREADS" --output "$own/checked" "${LOGIC[@]:0:2}" "${LOGIC[@]:4}" || { rm "$own/hashes"; return 1; }
  fi
  LOGIC[3]=$own/checked
}
