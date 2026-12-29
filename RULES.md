# Rules (re-injected at every session start and after compaction)

Every rule is "dual-encoded": the text explains the intent, and the [gate]
blocks the action mechanically if the rule is broken anyway.

- Never push, and never commit on `main`: humans review every merge. [gate: deny/ask rules + branch protection]
- Modify only the files the task contract lists in `files_to_change`, plus new test files and your progress file. [gate: guard hook + harness/gate.sh]
- Never edit `project/`, `tasks/`, `harness/`, `.claude/`, `CLAUDE.md`, `RULES.md` or `harness.config.sh` in a task worktree: they define the goal and the checks. [gate: guard hook + harness/gate.sh]
- Never modify or delete existing tests; add new ones. [gate: guard hook + harness/gate.sh]
- Never read or write `.env*` or `secrets/`. [gate: deny rules + guard hook]
- Never add a dependency the contract does not allow.
- If a test fails twice on the same error, stop editing: print the exact error, state the fix you propose, write `.harness/BLOCKED.md` and stop. A human decides.
- If something outside your control blocks the task (missing file, failing credential, contradictory requirements), write `.harness/BLOCKED.md` with what you saw and what you need, then stop.
