# Project: <name>

<!--
This file is owned by humans. Task agents can read it but can never edit it:
the guard hook blocks writes to project/ inside task worktrees.
Write the goal, the reasons behind it, and how you will know it is done.
Avoid prescribing steps unless their order really matters, and avoid
emphasis words (MUST, CRITICAL): give the reason instead.
-->

## 1. Goal
<!-- One or two sentences: what will exist when this project is finished. -->

## 2. Why
<!-- The problem, who has it, and what it costs today. The agent uses this
     to make judgment calls the spec does not cover. -->

## 3. Users and use cases
<!-- Who uses it and the 3 to 5 things they need to do. -->
- As a <user>, I want to <action> so that <outcome>.

## 4. Scope
### In scope
-
### Non-goals (do not build, do not touch)
-

## 5. Constraints
<!-- Each constraint with its reason, so the agent knows when it applies. -->
- Stack: <language / framework / runtime>, because <reason>.
- Dependencies: <allowed / forbidden>, because <reason>.
- Interfaces that must not change: <public API, DB schema, file formats>, because <reason>.
- Performance, security, compliance: <limits>, because <reason>.

## 6. Definition of done (whole project)
<!-- Observable conditions only, checkable from command output.
     "the suite shows 0 failures", not "it works well". -->
- [ ] `harness/gate.sh` exits 0 on `main`
- [ ] every entry in `project/features.json` has `"passes": true`
- [ ]

## 7. Features
The checklist lives in `project/features.json`. Each feature starts with
`"passes": false` and is flipped only by `harness/close-task.sh` after its PR is merged.

## 8. Context and pointers
<!-- Where to look: docs, designs, example data, related repos, people to ask. -->
-

## 9. Decisions already made
<!-- Dated, with the reason. Longer history goes in state/decisions.md. -->
- YYYY-MM-DD: <decision>, because <reason>.

## 10. Open questions
<!-- Answer these before planning tasks; /plan-tasks will ask about them. -->
-
