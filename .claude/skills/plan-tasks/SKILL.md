---
name: plan-tasks
description: Turn project/PROJECT.md into a feature checklist and task contracts in tasks/backlog/. Use when the user says "plan tasks", "break the project down", or "what are the next tasks".
argument-hint: "[optional focus, e.g. 'auth only']"
disable-model-invocation: true
---
Plan work for this project from `project/PROJECT.md`. Focus: $ARGUMENTS

1. Read `project/PROJECT.md`, `project/features.json`, `state/decisions.md` and the contracts already in `tasks/`.
2. Ask me up to five questions about anything unclear or listed under "Open questions", then wait.
3. Propose features (id, description, the steps that prove it) and, for the next features to build, one task contract each, following `tasks/TEMPLATE.json`:
   - one task = one reviewable PR;
   - `context` lists the files to read first; `files_to_change` lists every file the implementer may edit (new tests are always allowed);
   - `test_first: true` unless the task has no testable behaviour;
   - every `done_when` item is observable from command output, and the first is `harness/gate.sh exits 0`;
   - tasks that touch the same files run in sequence; say which can run in parallel.
4. Show me the list and wait for approval. Then write the approved contracts to `tasks/backlog/<id>.json` and append the new features to `project/features.json` with `"passes": false`.
