#!/usr/bin/env bash
# SessionStart (startup|resume|clear|compact): stdout is added to Claude's context.
# Re-injects what must survive compaction: rules, the role, the contract, the plan, progress.
dir="${CLAUDE_PROJECT_DIR:-$(pwd)}"
cat "$dir/RULES.md" 2>/dev/null

task="$dir/.harness/task.json"
[ -f "$task" ] || exit 0          # not a task worktree: rules only

id="$(jq -r .id "$task")"
echo; echo "## Your role: $(cat "$dir/.harness/role" 2>/dev/null || echo interactive)"
echo; echo "## Task contract (.harness/task.json)"; cat "$task"
if [ -s "$dir/.harness/plan.md" ]; then echo; echo "## Plan (.harness/plan.md)"; cat "$dir/.harness/plan.md"; fi
echo; echo "## Progress (state/progress/$id.md)"; cat "$dir/state/progress/$id.md" 2>/dev/null || echo "(none yet)"
exit 0
