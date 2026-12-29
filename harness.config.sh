# harness.config.sh: the ONLY stack-specific file in this harness.
# Every script, hook and CI job reads its commands from here, so switching
# stack (Node, Python, Go, ...) means editing this file and nothing else.
# Each command must exit 0 on success. Leave a command empty to skip it.

INSTALL_CMD=""     # run once in each new worktree, e.g. "npm ci" | "uv sync" | "go mod download"
TEST_CMD=""        # e.g. "npm test --silent" | "pytest -q" | "go test ./..."
LINT_CMD=""        # e.g. "npm run lint" | "ruff check ." | "golangci-lint run"
TYPECHECK_CMD=""   # e.g. "npx tsc --noEmit" | "mypy ." | ""
BOOT_CMD=""        # optional smoke run that must exit 0, e.g. "timeout 20 npm run build"

# Existing files matching these globs are read-only for the implementer:
# it may ADD tests, never weaken the ones that already exist.
TEST_GLOBS="tests/* test/* *.test.* *.spec.* *_test.go test_*.py"

# Human-owned paths a task branch may not add, change or delete (prefix match).
# They hold the goal and the checks: an agent that edits its own grader can pass without doing the work.
PROTECTED_PATHS="project/ tasks/ harness/ .claude/ CLAUDE.md RULES.md harness.config.sh"

MAIN_BRANCH="main"
GATE_MAX_RETRIES=3      # Stop-hook retries inside one implementer session
DEFAULT_MINUTES=60      # task time budget when the contract has none (enforced by the script, not shown to agents)
DEFAULT_ROUNDS=4        # implement -> verify -> review cycles when the contract has none

# One Claude model per role (opus | sonnet | haiku | full model id; empty = your default).
# Strong model to plan and judge, cheaper model for bulk implementation, and a reviewer
# that differs from the implementer so they do not share the same blind spots.
PLANNER_MODEL="opus"
IMPLEMENTER_MODEL="sonnet"
VERIFIER_MODEL="sonnet"
REVIEWER_MODEL="opus"
EFFORT="high"           # passed to `claude --effort` for every role; keep it equal across harnesses when comparing
