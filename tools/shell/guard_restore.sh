#!/bin/bash
# A PreToolUse hook on Bash (#794, item 4; spill 040): refuses `git checkout [REV] -- PATH…` and
# `git restore PATH…` when a path named has uncommitted changes, which they would throw away. To undo a
# planted bug, restore the file from the copy taken before it (`cp`), as the skill's "Plant bugs" says;
# to really discard changes, run the command by hand.
#
# Reads the hook's JSON on standard input; prints a deny decision, or nothing.
main() {
  local cmd
  cmd=$(jq -r '.tool_input.command // empty')
  [ -n "$cmd" ] || return 0
  # Each `git checkout … -- paths` or `git restore paths` in the command (split at ; && || |).
  local dirty=()
  while IFS= read -r part; do
    local paths=""
    if [[ "$part" =~ git[[:space:]]+checkout[[:space:]].*--[[:space:]]+(.+)$ ]]; then
      paths="${BASH_REMATCH[1]}"
    elif [[ "$part" =~ git[[:space:]]+restore[[:space:]]+(.+)$ ]]; then
      paths="${BASH_REMATCH[1]}"
      # `--staged` alone only unstages, which keeps the changes.
      [[ " $paths " == *" --staged "* && " $paths " != *" --worktree "* ]] && continue
    else
      continue
    fi
    local p
    for p in $paths; do
      [[ "$p" == -* ]] && continue
      if [ -n "$(git status --porcelain -- "$p" 2>/dev/null)" ]; then
        dirty+=("$p")
      fi
    done
  done < <(printf '%s\n' "$cmd" | sed -E 's/(;|&&|\|\||\|)/\n/g')
  [ ${#dirty[@]} -gt 0 ] || return 0
  local reason="This would discard uncommitted changes in: ${dirty[*]}. To undo a planted bug, copy the file back from the copy you took before planting (cp); to keep the work, commit or stash it first. If discarding is really meant, ask the user to run it."
  jq -n --arg r "$reason" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
}
main "$@"
