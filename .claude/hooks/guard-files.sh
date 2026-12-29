#!/usr/bin/env bash
# PreToolUse (Edit|Write|NotebookEdit): in a task worktree, allow writes only to the contract's
# files_to_change, new tests, this task's progress file and .harness/.
# Exit 2 = blocked; stderr goes to Claude. Shell writes bypass this hook; harness/gate.sh catches those.
dir="${CLAUDE_PROJECT_DIR:-$(pwd)}"
task="$dir/.harness/task.json"
[ -f "$task" ] || exit 0                         # interactive/main checkout: humans decide

source "$dir/harness.config.sh"
path="$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty')"
[ -z "$path" ] && exit 0
case "$path" in /*) ;; *) path="$dir/$path" ;; esac
case "$path" in
  "$dir"/*) rel="${path#"$dir"/}" ;;
  *) echo "Blocked: $path is outside this task's worktree ($dir)." >&2; exit 2 ;;
esac

id="$(jq -r .id "$task")"
[[ "$rel" == .harness/* || "$rel" == "state/progress/$id.md" ]] && exit 0

for p in $PROTECTED_PATHS; do
  if [[ "$rel" == "$p" || "$rel" == "$p"* ]]; then
    echo "Blocked: $rel is human-owned (it defines the goal or the checks). If it is wrong, write .harness/BLOCKED.md and stop." >&2
    exit 2
  fi
done
case "$rel" in .env*|secrets/*) echo "Blocked: $rel holds credentials." >&2; exit 2 ;; esac

base="$(cat "$dir/.harness/base" 2>/dev/null)"
existed=0; [ -n "$base" ] && (cd "$dir" && git cat-file -e "$base:$rel" 2>/dev/null) && existed=1
for g in $TEST_GLOBS; do
  # shellcheck disable=SC2053
  if [[ "$rel" == $g ]]; then
    [ "$existed" = 1 ] && { echo "Blocked: $rel is an existing test. Add a new test file instead." >&2; exit 2; }
    exit 0                                       # new test files are always allowed
  fi
done

if jq -e --arg f "$rel" '(.files_to_change // []) | length == 0 or index($f) != null' "$task" >/dev/null; then exit 0; fi
echo "Blocked: $rel is not in files_to_change ($(jq -r '.files_to_change | join(", ")' "$task")). If the task needs it, write .harness/BLOCKED.md explaining why." >&2
exit 2
