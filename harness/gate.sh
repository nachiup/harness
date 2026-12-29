#!/usr/bin/env bash
# The deterministic gate: the one definition of "the checks pass".
# Used by the Stop hook, run-task.sh, evals and CI. Exit 0 = all green.
#
# It checks the git checkout you run it FROM (cwd), but reads its config from
# the harness it LIVES in. run-task.sh calls the main checkout's copy from
# inside a task worktree, so an agent that edits the worktree's gate or config
# cannot change what it is graded against.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../harness.config.sh
source "$here/../harness.config.sh"
root="$(git rev-parse --show-toplevel)" || exit 1
cd "$root" || exit 1

ran=0 fail=0
for name in TEST LINT TYPECHECK BOOT; do
  var="${name}_CMD"; cmd="${!var}"
  [ -z "$cmd" ] && continue
  ran=1
  echo "== $name: $cmd"
  if ! bash -c "$cmd"; then echo "== $name FAILED"; fail=1; fi
done

# An empty gate passing would be a false green, so refuse to pass.
if [ "$ran" = 0 ]; then
  echo "== GATE NOT CONFIGURED: set TEST_CMD (and friends) in harness.config.sh"
  exit 1
fi

# Compare against where the branch left main. Catches shell edits the Edit/Write hook cannot see.
# Only on branches: on main itself, humans own everything.
if [ "$(git rev-parse --abbrev-ref HEAD)" != "$MAIN_BRANCH" ] && base="$(git merge-base HEAD "$MAIN_BRANCH" 2>/dev/null)"; then
  # --no-renames: a renamed test shows up as a deletion of the old path, which is caught below.
  while IFS= read -r f; do
    [ -z "$f" ] && continue
    if [ "${ALLOW_HARNESS_EDITS:-0}" != 1 ]; then
      for p in $PROTECTED_PATHS; do
        if [[ "$f" == "$p" || "$f" == "$p"* ]]; then echo "== PROTECTED FILE CHANGED: $f (the goal and the checks are human-owned)"; fail=1; continue 2; fi
      done
    fi
    if [ "${ALLOW_TEST_EDITS:-0}" != 1 ]; then
      for g in $TEST_GLOBS; do
        # shellcheck disable=SC2053
        if [[ "$f" == $g ]] && git cat-file -e "$base:$f" 2>/dev/null; then echo "== EXISTING TEST CHANGED: $f (add a new test instead)"; fail=1; break; fi
      done
    fi
  done < <(git diff --name-only --no-renames "$base"; git ls-files --others --exclude-standard)
fi

exit $fail
