#!/usr/bin/env bash
# close-task.sh <task-id>: after the PR is merged, remove the worktree and branch,
# flip the feature, archive the contract. Refuses to touch anything that is not merged.
set -euo pipefail
id="${1:?usage: harness/close-task.sh <task-id>}"
root="$(git rev-parse --show-toplevel)"
cd "$root"
source ./harness.config.sh
wt="$(dirname "$root")/$(basename "$root")-$id"
contract="tasks/active/$id.json"
base="$(cat "$wt/.harness/base" 2>/dev/null || true)"
tip="$(git rev-parse -q --verify "task/$id" || true)"
[ -n "$tip" ] || { echo "no branch task/$id"; exit 1; }

git fetch -q origin "$MAIN_BRANCH" 2>/dev/null || true
merged=0
# A branch that never got a commit is trivially an ancestor of main: that is not "merged".
if [ "$tip" != "$base" ] && git merge-base --is-ancestor "$tip" "$MAIN_BRANCH"; then merged=1; fi
# Squash merges are not ancestors, so ask GitHub when available.
if [ "$merged" = 0 ] && command -v gh >/dev/null && [ "$(gh pr view "task/$id" --json state -q .state 2>/dev/null)" = MERGED ]; then merged=1; fi
[ "$merged" = 1 ] || { echo "task/$id is not merged into $MAIN_BRANCH; nothing changed"; exit 1; }
feature="$(jq -r '.feature_id // empty' "$contract" "$wt/.harness/task.json" 2>/dev/null | head -n 1 || true)"

# Remove first: it refuses if the worktree has uncommitted work, and then nothing else has changed.
git worktree remove "$wt"
git branch -D "task/$id"           # -D because squash-merged branches look unmerged to git

if [ -n "$feature" ] && [ -f project/features.json ]; then
  tmp="$(mktemp)"
  jq --arg f "$feature" 'map(if .id == $f then .passes = true else . end)' project/features.json > "$tmp" && mv "$tmp" project/features.json
  echo "feature $feature -> passes: true"
fi
if [ -f "$contract" ]; then mkdir -p tasks/done && mv "$contract" tasks/done/; fi
echo "closed $id. Commit project/features.json and tasks/ on $MAIN_BRANCH."
