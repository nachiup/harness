#!/usr/bin/env bash
# evals/run.sh [runs-per-task=3]: score THE HARNESS, not the project.
# Identical in both harnesses, so their scores compare: each eval task goes through the real
# new-task.sh + run-task.sh (NO_PR=1) N times, then its check command runs in the worktree.
# A task passes only if every run passes. Results: harness/evals/results/<timestamp>.md
# Run it before and after any change to CLAUDE.md, RULES.md, hooks, prompts, agents, settings or models.
set -uo pipefail
runs="${1:-3}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
main_root="$(cd "$here/../.." && pwd)"
cd "$main_root" || exit 1
source ./harness.config.sh
tasks="$here/tasks.json"
n="$(jq length "$tasks")"
[ "$n" -gt 0 ] || { echo "no eval tasks in $tasks (copy the format from tasks.example.json)"; exit 1; }

mkdir -p "$here/results"
out="$here/results/$(date +%Y%m%d-%H%M%S).md"
printf '# Eval run %s: %s\n\nHEAD %s, %s runs per task\n\n| task | passed | avg min | avg cost $ | avg output tokens | exit codes |\n|---|---|---|---|---|---|\n' \
  "$(date '+%F %T')" "$(basename "$main_root")" "$(git rev-parse --short HEAD)" "$runs" > "$out"
all=0

for i in $(seq 0 $((n - 1))); do
  t="$(jq ".[$i]" "$tasks")"; id="$(jq -r .id <<<"$t")"; check="$(jq -r .check <<<"$t")"
  pass=0 secs=0 cost=0 outtok=0 codes=""
  for r in $(seq 1 "$runs"); do
    tid="eval-$id-$r-$$"
    jq --arg id "$tid" '.contract + {id: $id}' <<<"$t" > "tasks/backlog/$tid.json"
    t0="$(date +%s)"
    harness/new-task.sh "$tid" >/dev/null 2>&1
    NO_PR=1 harness/run-task.sh "$tid" >/dev/null 2>&1; codes="$codes $?"
    secs=$(( secs + $(date +%s) - t0 ))
    s="$(cat traces/"$tid".*.summary.json 2>/dev/null || echo '{}')"
    cost="$(echo "$cost + $(jq -r '.cost_usd // 0' <<<"$s")" | bc)"
    outtok=$(( outtok + $(jq -r '.output_tokens // 0' <<<"$s") ))
    wt="$(dirname "$main_root")/$(basename "$main_root")-$tid"
    if (cd "$wt" && bash -c "$check" >/dev/null 2>&1); then pass=$((pass + 1)); fi
    git worktree remove --force "$wt" 2>/dev/null; git branch -D -q "task/$tid" 2>/dev/null
    rm -f "tasks/active/$tid.json" "tasks/backlog/$tid.json"
  done
  [ "$pass" = "$runs" ] && all=$((all + 1))
  printf '| %s | %s/%s | %s | %s | %s |%s |\n' "$id" "$pass" "$runs" "$(( secs / runs / 60 ))" \
    "$(echo "scale=3; $cost / $runs" | bc)" "$(( outtok / runs ))" "$codes" | tee -a "$out"
done
printf '\n**Score: %s/%s tasks passed every run.** Exit codes: 0 ready, 3 blocked, 4 stalled, 5 budget.\n' "$all" "$n" | tee -a "$out"
echo "results: $out"
