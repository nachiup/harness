#!/usr/bin/env bash
# run-task.sh <task-id>: the multi-role graph for one task, run from the MAIN checkout.
#
#   planner ──► implementer ⟲ gate ──► verifier ──► reviewer ──► PR ──► human
#                  ▲   red / FAIL / CHANGES  │           │
#                  └─────────────────────────┴───────────┘   (max budget.rounds)
#                              same gate failure twice ──► STALL, stop for a human
#
# Each role is a separate headless `claude -p --agent <role>` session: a fresh context, its own
# model (harness.config.sh) and its own tools (.claude/agents/<role>.md). Planner, verifier and
# reviewer have no Edit/Write tools, so the checkers can never change what they check.
# Exit codes: 0 ready for review | 1 usage | 3 blocked | 4 stalled | 5 budget used up
# Env: NO_PR=1 skips push/PR (used by evals). Every run writes traces/<id>.<run>.summary.json (tokens, cost).
set -uo pipefail
id="${1:?usage: harness/run-task.sh <task-id>}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"     # main checkout harness: it judges the worktree
source "$here/../harness.config.sh"
main_root="$(cd "$here/.." && pwd)"
wt="$(dirname "$main_root")/$(basename "$main_root")-$id"
task="$wt/.harness/task.json"
[ -f "$task" ] || { echo "no task worktree for $id: run harness/new-task.sh $id"; exit 1; }
cd "$wt" || exit 1

minutes="$(jq -r ".budget.minutes // $DEFAULT_MINUTES" "$task")"
rounds="$(jq -r ".budget.rounds // $DEFAULT_ROUNDS" "$task")"
base="$(cat .harness/base 2>/dev/null || git merge-base HEAD "$MAIN_BRANCH")"
traces="$main_root/traces/$id"; mkdir -p "$traces"
start="$(date +%s)"
rm -f .harness/BLOCKED.md
run="$(date +%Y%m%d-%H%M%S)" round=0
trap '"$here/report.sh" summarize "$id" "$run" multi-role "$?" "$round" $(( ($(date +%s) - start) / 60 ))' EXIT

READONLY=(--disallowedTools "Edit,Write,NotebookEdit")
role() {  # role <agent> <model> <prompt> <trace-name> [extra claude args...]  -> prints the agent's answer
  local agent="$1" model="$2" prompt="$3" name="$4"; shift 4
  echo "$agent" > .harness/role                   # hooks read this to know who is running
  local m=(); [ -n "$model" ] && m=(--model "$model")
  claude -p "$prompt" --agent "$agent" ${m[@]+"${m[@]}"} --effort "$EFFORT" --output-format json "$@" \
    > "$traces/$run-$name.json" 2> "$traces/$run-$name.err"
  echo none > .harness/role
  jq -r '.result // empty' "$traces/$run-$name.json" 2>/dev/null
}
first_word() { head -n 1 | tr -d '[:space:]*#`'; }

# 1. PLAN (once per task; delete .harness/plan.md to re-plan)
if [ ! -s .harness/plan.md ]; then
  echo "[$id] planner (${PLANNER_MODEL:-default})"
  role planner "$PLANNER_MODEL" "Task $id. Write the blueprint for the contract in .harness/task.json." plan \
    --permission-mode dontAsk "${READONLY[@]}" > .harness/plan.md
  if [ "$(first_word < .harness/plan.md)" = BLOCKED ]; then cp .harness/plan.md .harness/BLOCKED.md; echo "BLOCKED by planner:"; cat .harness/plan.md; exit 3; fi
  [ -s .harness/plan.md ] || { echo "planner returned nothing, see $traces/$run-plan.err"; exit 3; }
fi

feedback="" last_sig="" verdict="" review=""
for round in $(seq 1 "$rounds"); do
  if [ $(( ($(date +%s) - start) / 60 )) -ge "$minutes" ]; then echo "BUDGET: $minutes minutes used"; exit 5; fi

  # 2. IMPLEMENT (the Stop hook re-runs the gate and retries inside the session)
  echo "[$id] round $round/$rounds: implementer (${IMPLEMENTER_MODEL:-default})"
  role implementer "$IMPLEMENTER_MODEL" "$(printf 'Task %s, round %s of %s. Implement the contract in .harness/task.json following .harness/plan.md.\n\n%s' "$id" "$round" "$rounds" "$feedback")" \
    "implement-$round" --permission-mode acceptEdits > /dev/null
  if [ -f .harness/BLOCKED.md ]; then echo "BLOCKED: the implementer reported:"; cat .harness/BLOCKED.md; exit 3; fi

  # 3. GATE (the main checkout's copy judges the worktree)
  gate_out="$("$here/gate.sh" 2>&1)"; gate=$?
  printf '%s\n' "$gate_out" > "$traces/$run-gate-$round.log"
  if [ "$gate" -ne 0 ]; then
    sig="$(tail -n 40 <<<"$gate_out" | shasum)"
    [ "$sig" = "$last_sig" ] && { echo "STALL: same gate failure two rounds in a row, see $traces"; exit 4; }
    last_sig="$sig"
    feedback="$(printf 'The gate failed after your last session. Exact output:\n```\n%s\n```' "$(tail -n 60 <<<"$gate_out")")"
    continue
  fi
  last_sig=""
  git add -A && { git diff --cached --quiet || git commit -q -m "task($id): round $round"; }

  # 4. VERIFY (read-only, fresh context)
  echo "[$id] round $round: verifier (${VERIFIER_MODEL:-default})"
  verdict="$(role verifier "$VERIFIER_MODEL" "Task $id. Base commit: $base. Verify the work against .harness/task.json." "verify-$round" \
    --permission-mode dontAsk --allowedTools "Read,Grep,Glob,Bash(harness/gate.sh),Bash(./harness/gate.sh),Bash(git diff *),Bash(git log *),Bash(git show *)" "${READONLY[@]}")"
  if [ "$(first_word <<<"$verdict")" != PASS ]; then
    feedback="$(printf 'The verifier failed your work:\n```\n%s\n```' "${verdict:-no verdict returned}")"; continue
  fi

  # 5. REVIEW (read-only, fresh context, a different model from the implementer)
  echo "[$id] round $round: reviewer (${REVIEWER_MODEL:-default})"
  review="$(role reviewer "$REVIEWER_MODEL" "Task $id. Base commit: $base. Review the diff against .harness/task.json." "review-$round" \
    --permission-mode dontAsk --allowedTools "Read,Grep,Glob,Bash(git diff *),Bash(git log *),Bash(git show *)" "${READONLY[@]}")"
  if [ "$(first_word <<<"$review")" != APPROVE ]; then
    feedback="$(printf 'The reviewer requested changes:\n```\n%s\n```' "${review:-no review returned}")"; continue
  fi

  # 6. PR for a human
  echo "[$id] APPROVED after $round round(s), $(( ($(date +%s) - start) / 60 )) min"
  if [ "${NO_PR:-0}" != 1 ] && command -v gh >/dev/null && git remote get-url origin >/dev/null 2>&1; then
    git push -q -u origin "task/$id"
    gh pr view "task/$id" >/dev/null 2>&1 || gh pr create --base "$MAIN_BRANCH" --head "task/$id" \
      --title "task($id): $(jq -r .goal "$task")" \
      --body "$(printf '## Goal\n%s\n\n## Done when\n%s\n\n## Verifier\n```\n%s\n```\n\n## Reviewer\n```\n%s\n```\n\nRounds: %s. Traces: traces/%s/ (run %s)' \
        "$(jq -r .goal "$task")" "$(jq -r '.done_when[] | "- " + .' "$task")" "$verdict" "$review" "$round" "$id" "$run")"
  else
    echo "ready for review: branch task/$id in $wt"
  fi
  exit 0
done
echo "BUDGET: $rounds rounds used without approval, see $traces"
exit 5
