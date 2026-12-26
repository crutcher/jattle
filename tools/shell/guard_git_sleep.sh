#!/bin/bash
# A PreToolUse hook on Bash (#1745, the maintainer's answer of 2026-12-25): refuses three things the
# agent brief forbids, which agents kept doing anyway.
# - `git stash` in any form: the stash stack is shared by every worktree, so one agent's stash can be
#   popped by another.
# - `git reset --soft|--hard|--mixed` onto `origin/main`, `origin/HEAD` or `@{u}`: origin/main moves
#   whenever any agent fetches, so the reset silently reverts work merged meanwhile (three times on
#   2026-12-24, each caught before merge).
# - a foreground `sleep N` with N over 60 seconds: polling by sleep cost 6.8 agent-hours on
#   2026-12-24. A background command notifies when it exits.
#
# Only the command's code is judged, not its data (#2398): the command is split into parts at ; && ||
# | $( and backticks, and a backtick inside a PR body written as a quoted heredoc made the body's text
# a part, so `gh pr create` bodies that named the guarded commands were refused. `code_of` takes out:
# - single-quoted strings ('…' and $'…'): a plain word ('stash') is kept unquoted, anything else
#   becomes '';
# - the bodies of quoted heredocs (<<'X', <<"X", <<\X, <<-'X');
# - comments.
# Double-quoted strings and unquoted heredoc bodies are kept whole, as before: the `$(…)` and backticks
# in them run. It fails safe, judging the whole command as before, when the command doesn't scan (an
# unterminated quote, substitution or heredoc), and when its code names a word that could run quoted
# text as commands (sh, bash, eval, ssh, watch, xargs, `-c`, `--exec` …: `bash -c 'git stash'`,
# `bash <<'EOF'`).
#
# Reads the hook's JSON on standard input; prints a deny decision, or nothing.
# tools/shell/guard_git_sleep_test.sh tests it; the presubmit's static checks run that.

# Prints the code of command $1 (see above) and returns 0, or prints nothing and returns 1 when the
# command doesn't scan or names a word that runs quoted text. A scan in awk, by runs of plain
# characters, so a long PR body costs milliseconds (bash's ${s:i:1} is linear in i).
code_of() {
  printf '%s' "$1" | LC_ALL=C awk '
    { line[NR] = $0; start[NR] = length(s) + 1 + (NR > 1); at[start[NR]] = NR
      s = s (NR > 1 ? "\n" : "") $0 }
    function emit(t) { out = out t; words = words t }
    function pop() { stack = substr(stack, 1, length(stack) - 1) }
    END {
      Q = "\047"; B = "`"; n = length(s); i = 1; nh = 0
      while (i <= n) {
        c = substr(s, i, 1); top = substr(stack, length(stack), 1)
        if (top == "D") {
          # Inside "…": only \, the closing ", $( and backticks mean anything.
          if (match(substr(s, i, 512), /^[^\\"`$]+/)) { out = out substr(s, i, RLENGTH); i += RLENGTH; continue }
          if (c == "\\") { out = out substr(s, i, 2); i += 2; continue }
          if (c == "\"") { pop(); words = words " \"" }
          else if (c == B) { stack = stack "B"; words = words " " B }
          else if (c == "$" && substr(s, i + 1, 1) == "(") { stack = stack "S"; out = out "$("; words = words " $("; i += 2; continue }
          out = out c; i++; continue
        }
        # Code: the top level, $(…), (…) or backticks.
        if (match(substr(s, i, 512), /^[^\\"`$()#<\n\047]+/)) { emit(substr(s, i, RLENGTH)); i += RLENGTH; continue }
        if (c == "\\") { emit(substr(s, i, 2)); i += 2; continue }
        if (c == Q) {
          j = index(substr(s, i + 1), Q); if (!j) exit 1
          str = substr(s, i + 1, j - 1)
          # A plain word is kept, unquoted: git '"'stash'"' runs git stash.
          if (str != "" && str !~ /[[:space:]`$;&|()<>"\\#]/) emit(str); else emit(Q Q)
          i += j + 1; continue
        }
        if (c == "\"") { stack = stack "D"; out = out c; words = words " \""; i++; continue }
        if (c == B) { if (top == "B") pop(); else stack = stack "B" }
        else if (c == "(") stack = stack "P"
        else if (c == ")") { if (top == "P" || top == "S") pop() }
        else if (c == "$" && substr(s, i + 1, 1) == "(") { stack = stack "S"; emit("$("); i += 2; continue }
        else if (c == "$" && substr(s, i + 1, 1) == Q) {
          # $'"'…'"', where \'"'"' does not end the string.
          j = i + 2
          while (j <= n && substr(s, j, 1) != Q) j += (substr(s, j, 1) == "\\") ? 2 : 1
          if (j > n) exit 1
          emit(Q Q); i = j + 1; continue
        }
        else if (c == "#" && (i == 1 || substr(s, i - 1, 1) ~ /[[:space:];&|()`]/)) {
          # A comment starts a word and runs to the end of the line.
          while (i <= n && substr(s, i, 1) != "\n") i++
          continue
        }
        else if (substr(s, i, 3) == "<<<") { emit("<<<"); i += 3; continue }
        else if (substr(s, i, 2) == "<<") {
          # A heredoc: its delimiter word, quoted if any part of it is.
          strip = 0; quoted = 0; delim = ""; j = i + 2
          if (substr(s, j, 1) == "-") { strip = 1; j++ }
          while (substr(s, j, 1) ~ /[ \t]/) j++
          while (j <= n) {
            ch = substr(s, j, 1)
            if (ch ~ /[[:space:];&|<>()]/) break
            if (ch == Q || ch == "\"") {
              k = index(substr(s, j + 1), ch); if (!k) exit 1
              delim = delim substr(s, j + 1, k - 1); quoted = 1; j += k + 1
            } else if (ch == "\\") { delim = delim substr(s, j + 1, 1); quoted = 1; j += 2 }
            else { delim = delim ch; j++ }
          }
          if (delim == "") exit 1
          nh++; hd[nh] = delim; hs[nh] = strip; hq[nh] = quoted
          emit(substr(s, i, j - i)); i = j; continue
        }
        else if (c == "\n") {
          emit(c); i++
          if (!nh) continue
          # The bodies of the heredocs this line opened, in order, a line at a time.
          r = at[i]; if (r == "") exit 1
          for (h = 1; h <= nh; h++) {
            body = ""; found = 0
            while (r <= NR) {
              ln = line[r++]; cmp = ln
              if (hs[h]) sub(/^\t+/, "", cmp)
              if (cmp == hd[h]) { found = 1; break }
              body = body ln "\n"
            }
            if (!found) exit 1
            if (!hq[h]) out = out body
            out = out "\n"
          }
          i = (r <= NR) ? start[r] : n + 1; nh = 0
          continue
        }
        emit(c); i++
      }
      if (stack != "" || nh) exit 1
      # A word that could run quoted text as commands: then the quoted text is judged too.
      if (words ~ /(^|[[:space:];&|()`])(([^[:space:];&|()`]*\/)?(sh|bash|zsh|dash|ksh|fish|eval|ssh|watch|xargs|parallel|su|source)|-[A-Za-z]*c|--?exec(dir)?|-x)([[:space:];&|()`]|$)/) exit 1
      printf "%s", out
    }'
}

main() {
  local input cmd bg code
  input=$(cat)
  cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
  bg=$(jq -r '.tool_input.run_in_background // false' <<<"$input")
  [ -n "$cmd" ] || return 0
  code=$(code_of "$cmd") || code=$cmd
  # A command word, after any leading `(`, assignments, and sudo/nohup/nice/exec/timeout N.
  local lead='^[[:space:](]*(((sudo|nohup|nice|exec)[[:space:]]+)|(timeout[[:space:]]+[0-9.]+[smh]?[[:space:]]+)|([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+))*([^[:space:]]*/)?'
  # `git` with any global options (-C DIR, -c K=V, --no-pager ...) before its subcommand.
  local git="${lead}git([[:space:]]+(-C[[:space:]]+[^[:space:]]+|-c[[:space:]]+[^[:space:]]+|--[a-z-]+(=[^[:space:]]+)?))*[[:space:]]+"
  # Where a guarded word ends: a blank, the end, or the `)`, backtick or quote that closes what holds it
  # (`"$(git stash)"`, `bash -c 'cd x; git stash'`, #2398).
  local end="([[:space:]()\`\"']|\$)"
  local reason=""
  while IFS= read -r part; do
    if [[ "$part" =~ ${git}stash${end} ]]; then
      reason="git stash is shared by every worktree, so another agent can pop your entry (AGENTS.md). Set work aside with a WIP commit on your own branch instead, and amend or reset it away later."
    elif [[ "$part" =~ ${git}reset([[:space:]].*)?[[:space:]](origin/main|origin/HEAD|@\{u\}|@\{upstream\})${end} ]]; then
      reason="A reset onto origin/main (or @{u}) silently reverts whatever merged since your branch was cut, because origin/main moves on every fetch. Use git rebase origin/main, or reset onto a commit hash you have checked."
    elif [[ "$bg" != "true" && "$part" =~ ${lead}sleep[[:space:]]+([0-9]+)(\.[0-9]+)?([smhd]?)${end} ]]; then
      local n u
      [[ "$part" =~ sleep[[:space:]]+([0-9]+)(\.[0-9]+)?([smhd]?) ]]
      n=${BASH_REMATCH[1]}; u=${BASH_REMATCH[3]}
      case "$u" in m) n=$((n * 60)) ;; h) n=$((n * 3600)) ;; d) n=$((n * 86400)) ;; esac
      if [ "$n" -gt 60 ]; then
        reason="A foreground sleep over 60 s polls (#1745: 13% of agent time on 2026-12-24). Run the thing you are waiting for with run_in_background, which notifies you when it exits, or use Monitor with an until-loop."
      fi
    fi
  done < <(printf '%s\n' "$code" | sed -E 's/(;|&&|\|\||\||\$\(|`)/\n/g')
  [ -n "$reason" ] || return 0
  jq -n --arg r "$reason" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
}
main "$@"
