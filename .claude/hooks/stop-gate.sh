#!/usr/bin/env bash
# Stop: in a task worktree, run the gate before Claude may stop.
# Exit 2 = keep working (stderr is fed back to Claude). Retries are capped, then a human decides.
dir="${CLAUDE_PROJECT_DIR:-$(pwd)}"
[ -f "$dir/.harness/task.json" ] || exit 0      # interactive/main checkout: no gate
[ -f "$dir/.harness/BLOCKED.md" ] && exit 0     # the agent reported a blocker: let it stop
[ "$(cat "$dir/.harness/role" 2>/dev/null || echo implementer)" = implementer ] || exit 0   # only the implementer is gated

source "$dir/harness.config.sh"
session="$(jq -r '.session_id // "unknown"')"
counter="$dir/.harness/stop-retries-$session"

if out="$(cd "$dir" && "$dir/harness/gate.sh" 2>&1)"; then
  rm -f "$counter"; exit 0
fi

n=$(( $(cat "$counter" 2>/dev/null || echo 0) + 1 ))
echo "$n" > "$counter"
if [ "$n" -gt "$GATE_MAX_RETRIES" ]; then
  echo "Gate still failing after $GATE_MAX_RETRIES retries; stopping so the harness can decide." >&2
  exit 0
fi
{
  echo "harness/gate.sh failed (retry $n of $GATE_MAX_RETRIES). Fix the cause in the code, not the check. Last lines:"
  tail -n 40 <<<"$out"
} >&2
exit 2
