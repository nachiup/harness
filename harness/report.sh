#!/usr/bin/env bash
# report.sh: token, cost and outcome accounting, identical in both harnesses so their numbers compare.
#   harness/report.sh                     table of every task run so far (from traces/*.summary.json)
#   harness/report.sh --json              the same rows as JSON lines
#   harness/report.sh summarize <id> <run> <design> <exit> <rounds> <minutes>
#                                         (called by run-task.sh on exit) sum every `claude -p` JSON
#                                         result of that run into traces/<id>.<run>.summary.json
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
traces="$(cd "$here/.." && pwd)/traces"

if [ "${1:-}" = summarize ]; then
  id="$2" run="$3" design="$4" code="$5" rounds="$6" minutes="$7"
  case "$code" in 0) outcome=ready-for-review ;; 3) outcome=blocked ;; 4) outcome=stalled ;; 5) outcome=budget ;; *) outcome="error($code)" ;; esac
  # One JSON object per agent session; unreadable files (a crashed session) are skipped.
  for f in "$traces/$id/$run"-*.json; do [ -s "$f" ] && jq -c 'select(type == "object")' "$f" 2>/dev/null; done |
    jq -s --arg id "$id" --arg run "$run" --arg design "$design" --arg outcome "$outcome" \
      --argjson rounds "$rounds" --argjson minutes "$minutes" '{
        task: $id, run: $run, design: $design, outcome: $outcome, rounds: $rounds, minutes: $minutes,
        sessions: length,
        turns: (map(.num_turns // 0) | add // 0),
        cost_usd: ((map(.total_cost_usd // 0) | add // 0) * 1000 | round / 1000),
        input_tokens: (map(.usage.input_tokens // 0) | add // 0),
        output_tokens: (map(.usage.output_tokens // 0) | add // 0),
        cache_read_tokens: (map(.usage.cache_read_input_tokens // 0) | add // 0),
        cache_write_tokens: (map(.usage.cache_creation_input_tokens // 0) | add // 0),
        finished_at: (now | todate)
      }' > "$traces/$id.$run.summary.json"
  exit 0
fi

shopt -s nullglob
files=("$traces"/*.summary.json)
[ ${#files[@]} -gt 0 ] || { echo "no task runs recorded yet in $traces"; exit 0; }
if [ "${1:-}" = --json ]; then jq -c . "${files[@]}"; exit 0; fi
jq -rs '
  (["task","run","design","outcome","rounds","min","sessions","cost $","input","output","cache read","cache write"] | @tsv),
  (.[] | [.task, .run, .design, .outcome, .rounds, .minutes, .sessions, .cost_usd, .input_tokens, .output_tokens, .cache_read_tokens, .cache_write_tokens] | @tsv),
  (["TOTAL","-","-","-",(map(.rounds)|add),(map(.minutes)|add),(map(.sessions)|add),((map(.cost_usd)|add)*1000|round/1000),
    (map(.input_tokens)|add),(map(.output_tokens)|add),(map(.cache_read_tokens)|add),(map(.cache_write_tokens)|add)] | @tsv)
' "${files[@]}" | column -t -s $'\t'
