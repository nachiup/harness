# simple_harness

> This harness runs entirely on **local Claude Code** (`claude` CLI). Its sibling `../claude_harness`
> implements a leaner design, and the two can be compared on the same project.

A reusable, stack-agnostic **multi-role agent harness**. You describe a project once in
`project/PROJECT.md`, cut it into small, prescriptive task contracts, and the harness takes each
task through a fixed graph of four Claude roles, each in its own fresh session:

**planner → implementer ⟲ gate → verifier → reviewer → pull request → human**

This repo implements the *classic* harness design that comes out of five articles: Harness
Engineering (@mirku21), Google Cloud Tech's production agent loops, the 7-layer guide
(@Mr_Buzzoni), Greg Isenberg's agent guide, and Harness, Loop and Graph (@0xwhrrari).
Its sibling `claude_harness` implements the leaner design from *Unhobbling agent harnesses*.
Both share the project format, gate, worktree scripts, token report and evals, so their results
compare directly. See [Comparing the two harnesses](#13-comparing-the-two-harnesses).

---

## Contents

**New here? Start with the [Quick start](#quick-start-from-idea-to-merged-code).**

1. [How it works](#1-how-it-works)
2. [Design principles and where they come from](#2-design-principles-and-where-they-come-from)
3. [Repository layout](#3-repository-layout)
4. [Prerequisites](#4-prerequisites)
5. [Set up the harness for a project](#5-set-up-the-harness-for-a-project)
6. [Define the project](#6-define-the-project-project)
7. [Define tasks (contracts)](#7-define-tasks-contracts)
8. [Run a task, from contract to merged code](#8-run-a-task-from-contract-to-merged-code)
9. [Validation and review](#9-validation-and-review)
10. [The fence: permissions, sandbox, hooks](#10-the-fence-permissions-sandbox-hooks)
11. [Running tasks in parallel](#11-running-tasks-in-parallel)
12. [Measuring: traces, token report, evals](#12-measuring-traces-token-report-evals)
13. [Comparing the two harnesses](#13-comparing-the-two-harnesses)
14. [Customising and maintaining the harness](#14-customising-and-maintaining-the-harness)
15. [Troubleshooting](#15-troubleshooting)
16. [Known limits](#16-known-limits)

---

## Quick start: from idea to merged code

Follow these steps in order the first time. You need `claude`, `git` and `jq`; see
[Prerequisites](#4-prerequisites).

**You approve three things:** the task list (step 3), the plan for each task (step 5) and the final
code (step 7).

### Step 1. Create your project and connect its commands

```bash
git clone https://github.com/nachiup/harness.git my-project && cd my-project
rm -rf .git && git init -b main
```

Add your code, or a minimal scaffold with a working test command if you are starting from nothing.
Then open `harness.config.sh` and set the commands that apply to your stack, for example:

```bash
INSTALL_CMD="npm ci"
TEST_CMD="npm test --silent"
LINT_CMD="npm run lint"
```

Run `harness/gate.sh`. It must exit 0 before you go on. It fails on purpose while no command is set.
To add the harness to an existing repo instead, see [section 5](#5-set-up-the-harness-for-a-project).

### Step 2. Describe your project

Fill in `project/PROJECT.md`. The agents rely on it for every decision, so spend your time here.
Start with these sections:

| Section | Question to answer |
|---|---|
| Goal | What will exist when this is finished? |
| Why | Who has the problem, and what does it cost them today? |
| Scope and non-goals | What should be built, and what must be left alone? |
| Constraints | Which stack, dependencies and limits apply, and why? |
| Definition of done | What command output proves it works? |
| Open questions | What is still undecided? `/plan-tasks` will ask you about it. |

Fill in the `<...>` placeholders in `CLAUDE.md` too, then commit. Tasks branch from `main`, so
agents only see what is committed:

```bash
git add -A && git commit -m "chore: describe the project"
```

### Step 3. Create the tasks

Start `claude` in the project folder, accept the trust prompt, and type:

```
/plan-tasks
```

Claude asks up to five questions, then proposes features and tasks. Nothing is written until you
approve. Before you do, check that each task:

- is small enough to review as one pull request;
- lists every file it needs in `files_to_change`, because the implementer cannot touch anything else except new test files;
- has `done_when` items you could check yourself from command output.

Ask for changes in the same chat until the list is right. Approved tasks are saved as
`tasks/backlog/<id>.json`. Exit Claude and commit them:

```bash
git add -A && git commit -m "chore: plan tasks"
ls tasks/backlog
```

### Step 4. Open a task and write its plan

Pick a task that does not depend on unfinished ones. Replace `<id>` with its file name without `.json`:

```bash
harness/new-task.sh <id>       # creates ../my-project-<id> on branch task/<id>
cd ../my-project-<id>
source ./harness.config.sh
echo planner > .harness/role
claude -p "Task <id>. Write the blueprint for the contract in .harness/task.json." \
  --agent planner --model "$PLANNER_MODEL" --effort "$EFFORT" --permission-mode dontAsk \
  --disallowedTools "Edit,Write,NotebookEdit" > .harness/plan.md
echo none > .harness/role
```

> `harness/run-task.sh` writes the plan itself when there is none, and then **starts coding without
> waiting for you**. Run the planner first, as above, whenever you want to approve the plan. For
> small tasks you can skip steps 4 and 5: run `new-task.sh`, then go to step 6.

### Step 5. Read and approve the plan

Open `.harness/plan.md` in the task folder and check:

- **Assumptions:** are they all true? Answer any marked as needing a human.
- **Tests:** would they fail if the feature were broken?
- **Changes:** do they stay within the task and its `files_to_change`?
- **Risks:** is anything in there a reason to stop?

| Your decision | What to do |
|---|---|
| Approve | Leave the file as it is and go to step 6. Running the task is your approval. |
| Small correction | Edit `.harness/plan.md` directly. The implementer follows your version. |
| Wrong task definition | Edit `.harness/task.json` in the task folder, then run the planner command again. |
| Plan starts with `BLOCKED` | Do not continue. Fix the cause it describes, then run the planner command again. |

### Step 6. Start the development

Go back to the main folder and run the task:

```bash
cd ../my-project
harness/run-task.sh <id>
```

It uses your approved plan, writes the code, runs the gate, then has a verifier and a reviewer check
the result. Failures go back to the implementer for another round, 4 at most by default. The last
lines tell you how it ended:

| Result | What to do |
|---|---|
| `APPROVED` | Go to step 7. |
| `BLOCKED` | Read the reason and fix it (edit the contract in the task folder's `.harness/task.json`). If the planner was the one blocked, also delete `.harness/plan.md`. Then run the same command again. |
| `STALL` | The same check failed twice. Read `traces/<id>/`, fix the cause, and run it again. |
| `BUDGET` | Time or rounds ran out. Run it again to continue, or split the task. |

### Step 7. Review, merge and close

With a GitHub remote and `gh` signed in, the harness opens a pull request. Review it, merge it, then
run `git pull` on `main`. Without a remote, review and merge locally:

```bash
git diff main...task/<id>
git merge task/<id>
```

Then close the task, which marks its feature as done and removes the task folder:

```bash
harness/close-task.sh <id>
git add -A && git commit -m "chore: close task <id>"
```

Repeat from step 4 for the next task. Run `/plan-tasks` again when the backlog is empty.

---

## 1. How it works

```
 project/PROJECT.md ──/plan-tasks──► tasks/backlog/<id>.json        (you approve every contract)
                                            │
                                  harness/new-task.sh <id>
                                            ▼
                     ../<repo>-<id>/  (git worktree, branch task/<id>)
                                            │
                                  harness/run-task.sh <id>
                                            ▼
   PLANNER (once, read-only, PLANNER_MODEL) ──► .harness/plan.md   (BLOCKED? → stop, exit 3)
                                            │
   ┌──────────────────────── round 1..budget.rounds (default 4) ─────────────────────────┐
   │  IMPLEMENTER (IMPLEMENTER_MODEL): contract + plan, edits only files_to_change + tests │
   │     Stop hook runs harness/gate.sh ──red──► exact output back, ≤3 retries            │
   │                         │                                                            │
   │  GATE (main checkout's copy) ──red──► feedback → next round                          │
   │                         │ green           (same failure twice → STALL, exit 4)       │
   │  commit                 ▼                                                            │
   │  VERIFIER (fresh, read-only, VERIFIER_MODEL): runs it, edge cases ── FAIL ──► next   │
   │                         │ PASS                                                       │
   │  REVIEWER (fresh, read-only, REVIEWER_MODEL ≠ implementer) ── CHANGES ──► next round │
   └───────────────────────── APPROVE ────────────────────────────────────────────────────┘
                                            ▼
                     git push + gh pr create   (or "ready for review" locally)
                                            ▼
                     a human reviews and merges; CI re-runs harness/gate.sh
                                            ▼
                     harness/close-task.sh <id>  → feature passes:true, worktree removed
```

Each role is a separate headless `claude -p --agent <role>` call: a new context window, the role's
system prompt and tools from `.claude/agents/<role>.md`, and the role's model from
`harness.config.sh`. Planner, verifier and reviewer get no Edit/Write tools, so the checkers can
never change what they check.

---

## 2. Design principles and where they come from

Article key: **A1** @mirku21, *Harness Engineering*. **A2** Google Cloud Tech, *Production agent loops*.
**A3** @Mr_Buzzoni, *7 Layers*. **A4** @gregisenberg, *Dangerously good with agents*.
**A5** @0xwhrrari, *Harness, Loop and Graph*.

| Principle | How this repo implements it | Source |
|---|---|---|
| Bounded contract before generation: deliverable, constraints, non-goals, acceptance criteria. | `tasks/<id>.json` with `goal`, `context`, `files_to_change`, `non_goals`, `test_first`, `done_when`, `budget` | A1, A5 |
| "Modify only files explicitly assigned." | `guard-files.sh` blocks Edit/Write outside `files_to_change` (new tests, the progress file and `.harness/` are always allowed) | A1 (HARNESS.md) |
| Test first, and tests are read-only for the actor. | `test_first`; existing tests are blocked by the guard and by `gate.sh` | A3, A5 |
| Graph: separate contexts for analysis, implementation and adversarial review. | Planner → implementer → verifier → reviewer, each a fresh `claude -p --agent` session | A1 (graph layer), A5 (graphs) |
| Independent reviewer in a fresh context, ideally a different model. | Reviewer uses `REVIEWER_MODEL` (default `opus`), different from `IMPLEMENTER_MODEL` (`sonnet`) | A2 layer 3, A4 |
| Verifier that did not write the code, runs it, tries edge cases, and never fixes. | `.claude/agents/verifier.md`: PASS/FAIL, what was run, first failure | A3 layer 6 |
| One narrow question for the LLM reviewer; never the only gate. | Reviewer answers "does the diff meet every done_when item without touching non_goals?". The deterministic gate comes first. | A5 |
| Finish line: a Stop hook that keeps the agent working until tests pass, with a cap. | `stop-gate.sh`, ≤ `GATE_MAX_RETRIES` (3) | A3 layer 1 |
| Execution budget and stop rules: success, budget, stall. | `budget.rounds` (default 4, A1's "maximum four attempts"), `budget.minutes`, stall on the same failure twice | A1, A5 |
| Failure escalation: same error twice → stop, print it, propose a fix, wait. | RULES.md + `.harness/BLOCKED.md` → exit 3 | A1 |
| Map, not encyclopedia. Durable memory on disk. | Short `CLAUDE.md`. Contract, plan, per-task progress (with "dead ends"), decisions log; re-injected after compaction. | A1, A2, A3, A5 |
| Dual encoding: a text rule plus a mechanical gate. | `RULES.md` items marked `[gate]`, backed by permissions, the sandbox, hooks and `gate.sh` | A1, A5 |
| The actor cannot write the evaluator's inputs. | The main checkout's `gate.sh` and config judge the worktree, and protected paths are blocked | A5 |
| Isolation: one task, one worktree, one branch. | `new-task.sh` → `../<repo>-<id>` on `task/<id>` | A3, A4, A5 |
| Score the harness itself. | `harness/evals/run.sh` (N repeats; pass only if all pass) and `report.sh` | A2 layer 4, A3 layer 7, A4 |

---

## 3. Repository layout

```
simple_harness/
├── README.md                     this file
├── CLAUDE.md                     map: "done means", before you start, after each change, where things are, never
├── RULES.md                      dual-encoded rules, re-injected at every session start and after compaction
├── harness.config.sh             THE ONLY STACK-SPECIFIC FILE: commands, test globs, protected paths,
│                                 budgets, one model per role, effort
├── project/                      WHAT to build (human-owned; agents can read but never edit)
│   ├── PROJECT.md                goal, why, users, scope, constraints, definition of done, open questions
│   └── features.json             feature checklist, each "passes": false until its PR is merged
├── tasks/
│   ├── TEMPLATE.json             the contract format (prescriptive: files_to_change, test_first, context)
│   ├── backlog/  active/  done/  contract lifecycle
├── state/
│   ├── decisions.md              dated architecture decisions with reasons
│   └── progress/<task-id>.md     per task: done / in progress / dead ends (committed on the task branch)
├── .claude/
│   ├── settings.json             permissions (deny > ask > allow), sandbox, hook wiring
│   ├── agents/                   the four fixed roles (system prompt + tools)
│   │   ├── planner.md            read-only; writes the blueprint (assumptions, tests first, file-by-file, edge cases, risks)
│   │   ├── implementer.md        edits files_to_change and new tests; commits; updates progress
│   │   ├── verifier.md           read-only; runs the gate and the real behaviour; 3-line PASS/FAIL; never fixes
│   │   └── reviewer.md           read-only; skeptical senior reviewer; APPROVE/CHANGES with file:line findings
│   ├── hooks/
│   │   ├── session-start.sh      injects RULES.md + role + contract + plan + progress
│   │   ├── guard-files.sh        PreToolUse Edit|Write: files_to_change whitelist, protected files, existing tests, .env
│   │   └── stop-gate.sh          Stop (implementer only): gate.sh; exit 2 = keep working, ≤ GATE_MAX_RETRIES
│   └── skills/plan-tasks/SKILL.md  /plan-tasks: PROJECT.md → features + prescriptive contracts (waits for approval)
├── harness/
│   ├── gate.sh                   deterministic gate: test/lint/typecheck/boot + protected-file and existing-test checks
│   ├── new-task.sh               contract → sibling worktree on branch task/<id>
│   ├── run-task.sh               the graph: planner → implementer → gate → verifier → reviewer → PR
│   ├── close-task.sh             after merge: remove worktree and branch, flip feature, archive contract
│   ├── report.sh                 per-run token/cost summaries and a comparison table (same as claude_harness)
│   └── evals/
│       ├── run.sh                scores the harness: N runs per eval task through the real pipeline (same as claude_harness)
│       ├── tasks.json            your eval tasks (empty to start)
│       └── tasks.example.json    the eval task format
└── .gitignore                    ignores .harness/, traces/, eval results, secrets
```

Created at runtime (not in git):

| Path | What it is |
|---|---|
| `../<repo>-<id>/` | the task's git worktree (a sibling of this repo) |
| `<worktree>/.harness/task.json` | a copy of the contract. Its presence turns on the fence. |
| `<worktree>/.harness/base` | the commit the branch started from (the review diff base) |
| `<worktree>/.harness/plan.md` | the planner's blueprint. Delete it to re-plan. |
| `<worktree>/.harness/role` | `planner`, `implementer`, `verifier`, `reviewer` or `none`. Tells the hooks who is running. |
| `<worktree>/.harness/BLOCKED.md` | written by any role to stop and ask for help |
| `traces/<id>/<run>-{plan,implement-N,verify-N,review-N}.json` | raw `claude -p` JSON results per role session |
| `traces/<id>/<run>-gate-N.log` | gate output per round |
| `traces/<id>.<run>.summary.json` | per-run outcome, rounds, minutes, sessions, cost, tokens |

---

## 4. Prerequisites

| Tool | Why | Check |
|---|---|---|
| Claude Code CLI | runs every role (`claude -p --agent`) | `claude --version` (built against 2.1.339) |
| git ≥ 2.20 | worktrees | `git --version` |
| jq | contracts, hooks, reports | `jq --version` (macOS ships `/usr/bin/jq`) |
| bc | eval averages | `bc --version` |
| bash | all scripts (bash 3.2 on macOS is fine) | |
| gh (optional) | push and open PRs automatically | `gh auth status` |
| OS sandbox | Claude Code's Bash sandbox: Seatbelt on macOS, bubblewrap on Linux. Use WSL2 on Windows. | the run fails fast if it is unavailable |

Your Claude plan must have access to the models in `harness.config.sh` (default `opus` for the planner and reviewer, `sonnet` for the implementer and verifier).

---

## 5. Set up the harness for a project

### Option A: start a new project from this template

```bash
cp -R simple_harness my-project && cd my-project
rm -rf .git && git init -b main
```

### Option B: add the harness to an existing repo

Copy `CLAUDE.md`, `RULES.md`, `harness.config.sh`, `project/`, `tasks/`, `state/`, `.claude/` and
`harness/` into the repo root, and merge `.gitignore`. Merge any existing `CLAUDE.md` into the map.

### Then, in both cases

1. **Configure the stack and the roles** in `harness.config.sh`:
   ```bash
   INSTALL_CMD="npm ci"
   TEST_CMD="npm test --silent"
   LINT_CMD="npm run lint"
   TYPECHECK_CMD="npx tsc --noEmit"
   BOOT_CMD="timeout 30 npm run build"
   TEST_GLOBS="tests/* *.test.ts"

   PLANNER_MODEL="opus"        # strong model to plan
   IMPLEMENTER_MODEL="sonnet"  # cheaper model for bulk implementation
   VERIFIER_MODEL="sonnet"
   REVIEWER_MODEL="opus"       # differs from the implementer
   EFFORT="high"
   DEFAULT_ROUNDS=4
   ```
   The gate **refuses to pass when no command is configured**.

2. **Check the gate** on a clean `main`: `harness/gate.sh` must exit 0.

3. **Fill in the map** in `CLAUDE.md` (source, test and docs paths, non-obvious conventions).

4. **Network allowlist**: edit `sandbox.network.allowedDomains` in `.claude/settings.json`.

5. **Define the project** (section 6), then **commit**. Worktrees branch from `main`:
   ```bash
   git add -A && git commit -m "chore: add agent harness"
   ```

6. **Optional, recommended**: add a remote, protect `main`, and add the CI gate (section 9.4).

7. **Trust the folder** once: run `claude` in the repo and accept the trust prompt.

---

## 6. Define the project (`project/`)

`project/` is the single source of truth for **what** to build. Humans own it. In task worktrees,
the guard blocks edits to it and `gate.sh` fails any branch that changes it.

### 6.1 `project/PROJECT.md`

| Section | What to write | Example |
|---|---|---|
| 1. Goal | One or two sentences describing what will exist. | "A REST API that lets print shops upload artwork and get a preflight report." |
| 2. Why | The problem, who has it, the cost today. | "Operators check files by hand; 12% of jobs are reprinted." |
| 3. Users and use cases | 3 to 5 user stories. | "As an operator, I upload a PDF and see bleed errors within 10 s." |
| 4. Scope / Non-goals | What is in, and what never to touch. | Non-goal: "no user accounts in v1". |
| 5. Constraints | Stack, allowed and forbidden dependencies, frozen interfaces, performance, security, each with its reason. | "Public API frozen, because three clients integrate with it." |
| 6. Definition of done | Observable conditions only. | "`harness/gate.sh` exits 0 on main; all features pass." |
| 7. Features | Pointer to `features.json`. | |
| 8. Context and pointers | Docs, designs, sample data, related repos. | |
| 9. Decisions already made | Dated, with reasons. | |
| 10. Open questions | Things to settle before planning. `/plan-tasks` asks about them. | |

Writing tips:
- **Acceptance criteria must be checkable from command output.** Without an explicit contract, the model decides when it is finished (A1).
- **List non-goals explicitly.** The reviewer checks the diff against them.
- **Brief it like a new hire** (A4): say what done looks like, what to avoid (past mistakes), and how to check the work.

### 6.2 `project/features.json`

```json
[
  {
    "id": "upload-01",
    "category": "upload",
    "description": "Operator uploads a PDF and receives a job id",
    "steps": ["POST /jobs with a PDF returns 201 and a job id", "GET /jobs/<id> returns status 'queued'"],
    "passes": false
  }
]
```

Every feature starts with `"passes": false`. Only `harness/close-task.sh` flips it, after the PR is merged (A3, A5: only a passing check may flip it).

### 6.3 `state/decisions.md`

A dated decision log with reasons. Agents append to it on their branch, so changes go through review.

---

## 7. Define tasks (contracts)

### 7.1 Generate them with `/plan-tasks` (recommended)

In the **main checkout**, run `claude` and type `/plan-tasks` (optionally with a focus such as
`/plan-tasks upload only`). The skill reads `project/`, asks you up to five questions, proposes
features and prescriptive contracts, and **waits for your approval** before writing them.

### 7.2 Or write them by hand

Copy `tasks/TEMPLATE.json` to `tasks/backlog/<id>.json`:

```json
{
  "id": "412-login-uppercase",
  "goal": "Fix login failing when the email has uppercase letters",
  "why": "Support tickets show users typing Name@Company.com get 'invalid credentials'",
  "context": ["src/auth/service.ts", "docs/auth.md"],
  "files_to_change": ["src/auth/service.ts", "tests/auth/login-uppercase.test.ts"],
  "non_goals": ["Do not touch the SSO path", "No new dependencies"],
  "test_first": true,
  "done_when": [
    "harness/gate.sh exits 0",
    "new test tests/auth/login-uppercase.test.ts exists and passes",
    "existing login tests pass unchanged"
  ],
  "budget": { "minutes": 45, "rounds": 4 },
  "feature_id": "auth-03"
}
```

| Field | Required | Meaning |
|---|---|---|
| `id` | yes | Used in the branch `task/<id>`, the worktree `../<repo>-<id>`, and the traces. |
| `goal` | yes | The deliverable, in one sentence. |
| `why` | yes | The reason (checked by `new-task.sh`). |
| `context` | no | Files the planner and implementer read first. |
| `files_to_change` | recommended | **Enforced whitelist**: the implementer can edit only these files, plus new test files, its progress file and `.harness/`. Leave it empty `[]` to allow any non-protected file. |
| `non_goals` | no | What must not be touched; checked by the reviewer. |
| `test_first` | no | If `true`, the implementer writes the failing test first. |
| `done_when` | yes | Observable acceptance criteria; checked by the verifier and the reviewer. Make the first item `harness/gate.sh exits 0`. |
| `budget.minutes` | no | Wall-clock budget, enforced between rounds (not shown to the agents). Default 60. |
| `budget.rounds` | no | Maximum implement → verify → review cycles. Default 4. |
| `feature_id` | no | The feature to flip when the PR merges. |

If the implementer needs a file that isn't in `files_to_change`, the guard blocks the write and
tells it to explain in `.harness/BLOCKED.md`. You then widen the contract and rerun.

---

## 8. Run a task, from contract to merged code

All commands run from the **main checkout**.

```bash
harness/new-task.sh 412-login-uppercase      # 1. worktree ../<repo>-412-login-uppercase on task/412-login-uppercase
harness/run-task.sh 412-login-uppercase      # 2. planner → implementer → gate → verifier → reviewer → PR
#                                              3. review and merge the PR
harness/close-task.sh 412-login-uppercase    # 4. flip the feature, archive the contract, remove worktree and branch
git add -A && git commit -m "chore: close task 412-login-uppercase"
```

### 8.1 What `run-task.sh` does

1. **Planner** (once per task, skipped if `.harness/plan.md` exists): `claude -p --agent planner --model $PLANNER_MODEL --permission-mode dontAsk`, with no Edit/Write. Its answer is saved to `.harness/plan.md`. If it starts with `BLOCKED`, the run stops with exit 3.
2. **Implementer** (each round): `claude -p --agent implementer --model $IMPLEMENTER_MODEL --permission-mode acceptEdits`. It gets the contract, the plan and the previous round's feedback. The guard enforces `files_to_change`; the Stop hook runs the gate and makes it keep working on red, up to 3 times.
3. **Blocker check**: if `.harness/BLOCKED.md` exists, the script prints it and exits 3.
4. **Gate**: the **main checkout's** `gate.sh` judges the worktree. On red, its output becomes the feedback for the next round. The same failure twice means **stall** (exit 4).
5. **Commit** any leftover changes as `task(<id>): round N`.
6. **Verifier**: a fresh, read-only session that runs the gate and the behaviour and tries edge cases. On `FAIL`, its three lines become the feedback for the next round.
7. **Reviewer**: a fresh, read-only session on a different model, checking the diff against `done_when`, `non_goals`, `RULES.md` and `PROJECT.md`. On `CHANGES`, its `file:line` findings become the feedback for the next round.
8. **On `APPROVE`**: push and open a PR whose body includes the verifier's and reviewer's output (when `gh` and `origin` exist and `NO_PR` is not set). Otherwise it prints "ready for review".

### 8.2 Exit codes

| Code | Outcome | What to do |
|---|---|---|
| 0 | ready for review | Review the PR. |
| 1 | usage error | Run `new-task.sh` first. |
| 3 | blocked | Read `BLOCKED.md` (or the plan). Fix the contract (often `files_to_change`) or the environment, then rerun. |
| 4 | stalled | Read `traces/<id>/<run>-gate-*.log`, fix the root cause, then rerun. |
| 5 | budget | Rerun to continue (the plan, commits and progress carry over), or split the task. |

To approve the plan before any code is written, see [Quick start, step 4](#step-4-open-a-task-and-write-its-plan).

Reruns are safe: the plan is reused (delete `.harness/plan.md` to re-plan), work continues on the
same branch, and a PR is opened only if none exists.

### 8.3 Running one role by hand

```bash
cd ../<repo>-<id>
echo reviewer > .harness/role
claude --agent reviewer "Task <id>. Base commit: $(cat .harness/base). Review the diff."
echo none > .harness/role
```

---

## 9. Validation and review

Five layers, cheapest first. **An LLM role is never the only gate.**

### 9.1 Guard (before each write)
`guard-files.sh` blocks Edit/Write outside `files_to_change`, to protected paths, to existing
tests, to `.env`/`secrets/`, and outside the worktree. Claude sees the reason and can adapt or
report a blocker.

### 9.2 Deterministic gate: `harness/gate.sh`
- `TEST_CMD`, `LINT_CMD`, `TYPECHECK_CMD`, `BOOT_CMD`. Any failure means red; no configured command also means red.
- On task branches, it also fails if the branch changed any protected path (`PROTECTED_PATHS`) or modified, deleted or renamed an existing test. This also catches shell edits.
- Human overrides: `ALLOW_HARNESS_EDITS=1`, `ALLOW_TEST_EDITS=1`.

### 9.3 Verifier and reviewer
The verifier checks behaviour: it runs things and tries edge cases. The reviewer checks
conformance: the diff against `done_when`, `non_goals`, the rules and the project constraints,
including edge cases like empty arrays. Both are read-only, run in fresh contexts, and never see
the implementer's conversation.

### 9.4 CI: the same gate on every PR

`.github/workflows/gate.yml`:

```yaml
name: gate
on: pull_request
jobs:
  gate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with: { fetch-depth: 0 }
      - run: git fetch origin main:main
      - run: bash -c "source harness.config.sh && eval \"$INSTALL_CMD\""
      - run: harness/gate.sh
```

Protect `main`: require a PR and the `gate` check, and block force pushes.

### 9.5 Human review
You read one PR containing the goal, criteria, verifier evidence and reviewer findings. Then you
approve, request changes (update the contract or progress note and rerun), or close it.

---

## 10. The fence: permissions, sandbox, hooks

| Rule (RULES.md) | Mechanism |
|---|---|
| Never push or commit on main | `ask` on `git push *` (denied headless), deny `git push --force *`, branch protection |
| Only `files_to_change` + new tests | `guard-files.sh`, then the reviewer |
| Never edit project/tasks/harness/.claude/CLAUDE.md/RULES.md/config | `guard-files.sh` + `gate.sh` protected-path check + the main checkout's gate judges |
| Never weaken existing tests | `guard-files.sh` + `gate.sh` |
| No credentials | deny `Read(./.env)`, `Read(./.env.*)`, `Read(./secrets/**)` + guard |
| No destructive commands | deny `rm -rf *`, `git reset --hard *`, `git worktree remove *` |
| Checkers never fix | planner, verifier and reviewer run with `--disallowedTools Edit,Write,NotebookEdit` and `dontAsk` |
| Limited network | `sandbox.network.allowedDomains` |

`.claude/settings.json` notes:
- `permissions` are evaluated deny, then ask, then allow; the first match wins.
- `sandbox`: Bash runs inside the OS sandbox without prompts (`autoAllowBashIfSandboxed`). There is no unsandboxed escape (`allowUnsandboxedCommands: false`), and it refuses to run without a sandbox (`failIfUnavailable: true`).
- `excludedCommands: ["git *"]` is needed because a worktree's git metadata lives in the main repo's `.git/worktrees/`, outside the sandbox's writable directory. Git still goes through the permission rules.

| Hook | Event | Behaviour |
|---|---|---|
| `session-start.sh` | SessionStart `startup\|resume\|clear\|compact` | adds rules, role, contract, plan and progress to the context |
| `guard-files.sh` | PreToolUse `Edit\|Write\|NotebookEdit` | exit 2 blocks the write and sends the reason to Claude |
| `stop-gate.sh` | Stop | implementer only: runs the gate, exit 2 makes Claude continue; capped per session |

---

## 11. Running tasks in parallel

```bash
harness/new-task.sh pricing-page && harness/new-task.sh bug-412
harness/run-task.sh pricing-page &   harness/run-task.sh bug-412 &   wait
harness/report.sh
```

- Run in parallel only tasks whose `files_to_change` don't overlap.
- Start with 2 or 3 tasks (A4). Each task already runs at least 3 sessions per round, so token use grows quickly.
- Each task has its own progress file, so parallel branches don't conflict on notes.

---

## 12. Measuring: traces, token report, evals

### 12.1 Traces
`traces/<id>/<run>-plan.json`, `-implement-N.json`, `-verify-N.json`, `-review-N.json` hold the raw
`claude -p` JSON results (`result`, `total_cost_usd`, `usage`, `num_turns`). `-gate-N.log` holds
the gate output, and `.err` files hold stderr.

### 12.2 Token and cost report
When `run-task.sh` exits, for any reason, it writes `traces/<id>.<run>.summary.json`:

```json
{ "task": "412-login-uppercase", "run": "20261209-101500", "design": "multi-role",
  "outcome": "ready-for-review", "rounds": 2, "minutes": 19, "sessions": 7, "turns": 88,
  "cost_usd": 1.942, "input_tokens": 9120, "output_tokens": 31034,
  "cache_read_tokens": 1712345, "cache_write_tokens": 120321, "finished_at": "..." }
```

```bash
harness/report.sh          # table of every run, with totals
harness/report.sh --json   # one JSON object per run
```

### 12.3 Evals: score the harness itself
1. Add 10 to 20 real tasks to `harness/evals/tasks.json`, in the format of `tasks.example.json`: a full `contract` plus a `check` command.
2. Commit, then run `harness/evals/run.sh 3`.
3. Read `harness/evals/results/<timestamp>.md`: pass rate (a task passes only if every run passes), minutes, cost, output tokens, exit codes.

Change one thing at a time (a prompt, a role's model, the round budget, a rule) and rerun. Keep the
change only if the score holds at an acceptable cost. To test whether a role still earns its
place, remove it on a branch, for example skip the reviewer. Compare: if the score holds, the role
is overhead.

---

## 13. Comparing the two harnesses

`simple_harness` (this repo) and `claude_harness` share the same `project/` format, `gate.sh`,
`new-task.sh` and `close-task.sh`, plus a byte-identical `report.sh` and `evals/run.sh`.
Only the design differs:

| | simple_harness (this repo) | claude_harness |
|---|---|---|
| Agents per task | 4 fixed roles in a graph | 1 agent (delegates only if it chooses) |
| Contract | prescriptive: `context`, `files_to_change` (enforced), `test_first` | goal, why, done_when, non_goals, optional hints |
| Time | enforced by the script, not shown to agents | shown to the agent as a clock |
| Checks per round | gate + verifier + reviewer | gate + 1 completion check |
| Models | one per role | one (`MODEL`) |
| Default rounds | 4 | 2 |
| `design` in report | `multi-role` | `single-agent` |

A fair comparison protocol:
1. Use the **same** `project/PROJECT.md`, `features.json` and stack commands in `harness.config.sh` in both repos.
2. Give each task the **same** `goal`, `why`, `done_when`, `non_goals` and `budget.minutes` in both. Add `context`, `files_to_change` and `test_first` here; `hints` there. A file with all the fields works in both.
3. Use the same `EFFORT`. Decide on models: either all roles here equal to `MODEL` there (for example all `sonnet`), or each design's recommended mix. Record which.
4. Run identical eval sets in both: `harness/evals/run.sh 3`.
5. Compare `harness/report.sh` from both repos on pass rate, outcomes (ready / blocked / stalled / budget), rounds, minutes, sessions, cost, output tokens and cache reads. Then judge the merged PRs' quality by hand.

Worktrees are created next to each repo (`../simple_harness-<id>`, `../claude_harness-<id>`), so they never collide.

---

## 14. Customising and maintaining the harness

| You want to... | Change |
|---|---|
| switch stack | `harness.config.sh` only |
| change a role's behaviour | its system prompt in `.claude/agents/<role>.md` |
| change a role's model | `*_MODEL` in `harness.config.sh` |
| protect more paths | `PROTECTED_PATHS` |
| allow a registry | `sandbox.network.allowedDomains` |
| more or fewer attempts | `budget.rounds` per task, or `DEFAULT_ROUNDS` |
| teach a repeated lesson | turn it into a lint rule, structural test or hook, then remove the sentence from CLAUDE.md (A3, A5). Add an eval task for it. |
| add a reusable workflow | a skill in `.claude/skills/<name>/SKILL.md` |

Maintenance rules:
- Keep `CLAUDE.md` under about 100 lines, as a map (A3).
- When an agent makes a mistake, fix the harness so it can't repeat: a rule line or a blocking program (A3, citing Mitchell Hashimoto).
- Every harness change goes through evals, before and after (A2 layer 4).
- Change the harness on a branch with `ALLOW_HARNESS_EDITS=1` set for the gate, and review it like code.

---

## 15. Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| `GATE NOT CONFIGURED` | Set at least `TEST_CMD` in `harness.config.sh`. |
| `commit the harness first` | Commit on `main` before `new-task.sh`. |
| The implementer keeps getting "not in files_to_change" | The contract is too narrow. Read `BLOCKED.md`, widen `files_to_change` in **both** `tasks/active/<id>.json` and `<worktree>/.harness/task.json`, then rerun. |
| The planner output is empty | Read `traces/<id>/<run>-plan.err` (model access, login, trust). |
| Hooks don't fire | Run `claude` once in the repo and accept the trust prompt; check `/hooks`. |
| Sandbox errors in tests | Add registries to `allowedDomains`, or the tool to `sandbox.excludedCommands`. |
| The reviewer always says CHANGES | `done_when` is vague, or the reviewer flags style. Make the criteria observable, and tune `.claude/agents/reviewer.md`. |
| Every round ends `STALL` | It's usually the environment (services, credentials). Read the gate log. |
| `PROTECTED FILE CHANGED` on your own branch | Use `ALLOW_HARNESS_EDITS=1 harness/gate.sh`. |
| `close-task.sh` says not merged | Merge first. Squash merges need `gh` to be logged in. |

---

## 16. Known limits

- `guard-files.sh` sees Edit/Write/NotebookEdit only. Shell writes outside `files_to_change` aren't blocked up front. `gate.sh` catches protected paths and existing tests, and the reviewer catches the rest.
- `--agent <role>` sets each session's system prompt and tools. As a second safeguard, the script also passes `--disallowedTools Edit,Write,NotebookEdit` to the read-only roles.
- `budget.minutes` is checked between steps, not mid-session.
- The stall check compares the last 40 lines of gate output, so noisy output (timestamps, ports) defeats it; the round budget still applies.
- Cost and tokens are taken from `claude -p --output-format json`. On a subscription plan, cost is an API-price estimate.
- This design deliberately keeps patterns that *Unhobbling agent harnesses* calls anti-patterns for current models: fixed roles, mandatory delegation, review on every round, prescriptive steps and a hidden clock. That difference is the point of comparing it with `claude_harness`.
