#!/usr/bin/env bash
# new-task.sh <task-id>: tasks/backlog/<id>.json -> sibling git worktree on branch task/<id>.
set -euo pipefail
id="${1:?usage: harness/new-task.sh <task-id>}"
root="$(git rev-parse --show-toplevel)"
cd "$root"
source ./harness.config.sh

contract="tasks/backlog/$id.json"
[ -f "$contract" ] || { echo "no contract at $contract"; exit 1; }
jq -e '(.goal|length>0) and (.why|length>0) and (.done_when|length>0)' "$contract" >/dev/null \
  || { echo "$contract needs non-empty goal, why and done_when"; exit 1; }
git rev-parse --verify -q HEAD >/dev/null || { echo "commit the harness first: worktrees branch from HEAD"; exit 1; }

wt="$(dirname "$root")/$(basename "$root")-$id"
git worktree add "$wt" -b "task/$id" "$MAIN_BRANCH"

mkdir -p "$wt/.harness" "$wt/state/progress"
cp "$contract" "$wt/.harness/task.json"           # marks the worktree as a fenced task run
git -C "$wt" rev-parse HEAD > "$wt/.harness/base"  # lets close-task tell "merged" from "never committed"
[ -f "$wt/state/progress/$id.md" ] || printf '# Progress: %s\n\n## Done\n\n## In progress\n\n## Dead ends (do not retry)\n' "$id" > "$wt/state/progress/$id.md"
mkdir -p tasks/active && mv "$contract" tasks/active/

if [ -n "$INSTALL_CMD" ]; then (cd "$wt" && bash -c "$INSTALL_CMD"); fi
echo "worktree ready: $wt  (branch task/$id)"
echo "next: harness/run-task.sh $id"
