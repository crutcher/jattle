#!/usr/bin/env bash
# Put pull requests into Handoff: the `handoff` label, and Status "Handoff" in the Verne schedule
# project (FLOW.md#handoff). An agent runs it on its own PRs before reporting its work done.
#
#   tools/shell/handoff.sh PR [PR...]
#
# Options are looked up by name, so renaming or reordering the project's Status options is safe.
set -euo pipefail
[ $# -ge 1 ] || { sed -n '2,7p' "$0"; exit 2; }
REPO=crutcher/verne OWNER=crutcher NUMBER=4
PROJECT=$(gh project view $NUMBER --owner $OWNER --format json --jq .id)
read -r FIELD OPTION < <(gh project field-list $NUMBER --owner $OWNER --format json \
  --jq '.fields[] | select(.name=="Status") | "\(.id) \([.options[] | select(.name|ascii_downcase=="handoff") | .id][0] // "")"')
[ -n "$OPTION" ] || { echo "handoff.sh: the project has no Status option named Handoff" >&2; exit 1; }
for PR in "$@"; do
  URL=$(gh pr view "$PR" -R $REPO --json url --jq .url)
  gh pr edit "$PR" -R $REPO --add-label handoff >/dev/null
  ITEM=$(gh project item-add $NUMBER --owner $OWNER --url "$URL" --format json --jq .id)
  gh project item-edit --id "$ITEM" --project-id "$PROJECT" --field-id "$FIELD" --single-select-option-id "$OPTION" >/dev/null
  echo "handoff: $URL"
done
