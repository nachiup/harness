# CLAUDE.md: project map

This repo uses a reusable multi-role agent harness: planner, implementer,
verifier and reviewer each run in their own fresh session. This file is a map;
the goal is in `project/PROJECT.md`, the rules are in `RULES.md`.

## Done means
`harness/gate.sh` exits 0, the verifier answers PASS, and the reviewer answers APPROVE.

## Before you start
- Read the task contract (`.harness/task.json`), the plan (`.harness/plan.md`) and `state/progress/<task-id>.md`.
- Never retry anything listed under "Dead ends".

## After each working change
- Commit on the task branch with a message that says why.
- Update `state/progress/<task-id>.md`: done, in progress, dead ends with the reason they failed.

## Where things are
- `project/PROJECT.md`: goal, why, scope, constraints, definition of done (human-owned)
- `project/features.json`: feature checklist (`passes` is flipped only after merge)
- `.harness/task.json`: the current task contract (only in task worktrees)
- `.harness/plan.md`: the planner's blueprint for the current task
- `state/decisions.md`: dated architecture decisions
- `harness.config.sh`: how to install, test, lint, typecheck and boot this project
- `harness/gate.sh`: runs all checks; it decides pass or fail
- <add your source, test and docs paths here, e.g. `src/`, `tests/`, `docs/architecture.md`>

## Never
- Edit `project/`, `tasks/`, `harness/`, `.claude/`, `.env`, `secrets/`. Push to `main`.

## Code conventions
<add the few non-obvious ones. Turn repeated mistakes into a lint rule or test, then delete the sentence.>
