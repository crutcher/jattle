#!/bin/bash
# A PreToolUse hook on Bash (#794, item 4; spill 040): refuses `git checkout [REV] -- PATH…` and
# `git restore PATH…` when a path named has uncommitted changes, which they would throw away. To undo
# an experiment, copy the file back from a copy taken before it (`cp`); to really discard changes, run
# the command by hand.
#
# The changes are looked for where the git command runs (#2392, spill 068): the hook's own cwd is the
# session's main checkout, but an agent in a pool worktree writes `cd WORKTREE && git checkout -- P`,
# so the guard follows the command's directory changes:
# - it starts in the hook JSON's `cwd` when that is a directory, else its own cwd, as before;
# - each `cd DIR` or `pushd DIR` part (split at ; && || |) moves it, relative to where it is;
# - `git -C DIR` (one or more) moves that one git command, as git does.
# Paths are relative to that directory, as git takes them. A `cd` whose target it can't work out
# (`$VAR`, `cd -`, no such directory) puts it back at the start, which is what the guard did before;
# a `git -C` it can't work out leaves that command unchecked, as before.
#
# Reads the hook's JSON on standard input; prints a deny decision, or nothing.
# tools/shell/guard_restore_test.sh tests it; the presubmit's static checks run that.

# A word without the quotes around it.
unquote() {
  local w=$1
  if [[ ${#w} -ge 2 && ( ( "$w" == \"*\" ) || ( "$w" == \'*\' ) ) ]]; then
    w=${w:1:${#w}-2}
  fi
  printf '%s' "$w"
}

# The directory that TARGET names from BASE (empty: this process's cwd), or nothing if it can't be
# worked out: a variable or substitution, `-`, or no such directory.
resolve() {
  local base=$1 t
  t=$(unquote "$2")
  case "$t" in
    *'$'* | *'`'* | - | '') return 0 ;;
    '~') t=$HOME ;;
    '~/'*) t=$HOME/${t#\~/} ;;
  esac
  [[ "$t" == /* ]] || t="${base:-$PWD}/$t"
  [ -d "$t" ] && printf '%s' "$t"
  return 0
}

main() {
  local input cmd start
  input=$(cat)
  cmd=$(jq -r '.tool_input.command // empty' <<<"$input" 2>/dev/null)
  [ -n "$cmd" ] || return 0
  start=$(jq -r '.cwd // empty' <<<"$input" 2>/dev/null)
  [ -n "$start" ] && [ -d "$start" ] || start=""
  local dir=$start dirty=() part
  while IFS= read -r part; do
    # Subshell parentheses around a part: `(cd D && git checkout -- P)`.
    part=$(sed -E 's/^[[:space:]]*\(+//; s/\)+[[:space:]]*$//' <<<"$part")
    local words=()
    read -ra words <<<"$part"
    [ ${#words[@]} -gt 0 ] || continue
    local n=${#words[@]} i=0
    # `cd`/`pushd`, with any options, moves the directory for the parts after it.
    if [[ "${words[0]}" == cd || "${words[0]}" == pushd ]]; then
      i=1
      while [ $i -lt $n ] && [[ "${words[i]}" == -?* ]]; do
        [[ "${words[i]}" == -- ]] && { i=$((i + 1)); break; }
        i=$((i + 1))
      done
      local to
      if [ $i -ge $n ]; then to=$HOME; else to=$(resolve "$dir" "${words[i]}"); fi
      dir=${to:-$start}
      continue
    fi
    # The first `git` word (or a path ending in /git), then git's own options before its subcommand.
    i=0
    while [ $i -lt $n ] && [[ "${words[i]}" != git && "${words[i]}" != */git ]]; do i=$((i + 1)); done
    [ $i -lt $n ] || continue
    i=$((i + 1))
    local here=$dir known=1
    while [ $i -lt $n ]; do
      case "${words[i]}" in
        -C)
          local to
          to=$(resolve "$here" "${words[i + 1]:-}")
          if [ -n "$to" ]; then here=$to; else known=0; fi
          i=$((i + 2)) ;;
        -c) i=$((i + 2)) ;;
        -*) i=$((i + 1)) ;;
        *) break ;;
      esac
    done
    [ $i -lt $n ] || continue
    local sub=${words[i]} paths=()
    i=$((i + 1))
    case "$sub" in
      checkout)
        # Only the form with `--`: what follows it is paths.
        while [ $i -lt $n ] && [[ "${words[i]}" != -- ]]; do i=$((i + 1)); done
        [ $i -lt $n ] || continue
        paths=("${words[@]:i+1}") ;;
      restore)
        paths=("${words[@]:i}")
        # `--staged` alone only unstages, which keeps the changes.
        [[ " ${paths[*]} " == *" --staged "* && " ${paths[*]} " != *" --worktree "* ]] && continue ;;
      *) continue ;;
    esac
    # A `git -C` it couldn't work out: left unchecked, as before #2392.
    [ $known -eq 1 ] || continue
    local p
    for p in "${paths[@]}"; do
      [[ "$p" == -* ]] && continue
      p=$(unquote "$p")
      local status
      if [ -n "$here" ]; then
        status=$(git -C "$here" status --porcelain -- "$p" 2>/dev/null)
      else
        status=$(git status --porcelain -- "$p" 2>/dev/null)
      fi
      [ -z "$status" ] || dirty+=("$p")
    done
  done < <(printf '%s\n' "$cmd" | sed -E 's/(;|&&|\|\||\|)/\n/g')
  [ ${#dirty[@]} -gt 0 ] || return 0
  local reason="This would discard uncommitted changes in: ${dirty[*]}. To undo an experiment, copy the file back from a copy you took before it (cp); to keep the work, commit it on your own branch first (never git stash: its list is shared by every worktree). If discarding is really meant, ask the user to run it."
  jq -n --arg r "$reason" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
}
main "$@"
