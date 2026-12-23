#!/usr/bin/env bash
# agentskel pre-commit enforcement hook (Cursor variant)
# Wired via .cursor/hooks.json beforeShellExecution event.
#
# Cursor I/O contract:
#   - stdin: JSON with `command`, `cwd`, `sandbox` + common base fields
#   - stdout: JSON {"permission": "allow"|"deny", "user_message", "agent_message"}
#   - exit 0 + JSON = use decision; exit 2 = block; other = fail open
#
# Checks, in order:
#   1. Skill/workflow descriptions <= 1024 chars, in what the commit records
#      (check-skill-descriptions.py, installed next to this script). Runs in
#      every checkout.
#   2. Skeleton repo only: VERSION matches README and MASTER_PLAN.
# python missing or the checker crashing lets the commit through (fail-open).
#
# v1.68.0: CHANGELOG/TIME_LOG gate removed (never ran in a main checkout;
# switching it on would refuse the first commit of every task). See the
# claude-hooks variant for the full notes.
set -euo pipefail

INPUT=$(cat)

# Cursor sends `command` at top level (not nested under tool_input like Claude)
COMMAND=$(echo "$INPUT" | python3 -c "
import sys,json
try:
    d = json.load(sys.stdin)
    print(d.get('command', ''))
except Exception:
    print('')
" 2>/dev/null || echo "")

allow() {
    printf '{"permission":"allow"}\n'
    exit 0
}

# The message goes through the environment, not into python source, so quotes
# in a path or reason cannot break (or inject into) the generated JSON.
deny() {
    DENY_MSG="$1" python3 -c '
import json, os
m = os.environ["DENY_MSG"]
print(json.dumps({"permission": "deny", "user_message": m, "agent_message": m}))
'
    exit 0
}

# 1. Description length. Runs before every early exit below: the checker parses
# the command itself (`cd X && git commit`, `git -C X commit`, `-a`,
# `-- <paths>`), reads what the commit will record, and skips commits whose
# target checkout is on ai-memory. Keep `||` outside the $(...): a pipeline +
# heredoc + redirect + `||` inside command substitution is a runtime syntax
# error in bash 5.2 that `bash -n` does not catch (pre-v1.68.0 bug).
case "$COMMAND" in
    *git*commit*)
        # Block only on the checker's own verdict: python3 also exits 2 when it
        # can't open the script, which must fail open, not block every commit.
        rc=0
        MSG=$(HOOK_INPUT="$INPUT" python3 "$(dirname "$0")/check-skill-descriptions.py" 2>&1 >/dev/null) || rc=$?
        if [ "$rc" -eq 2 ] && [ "${MSG#Description exceeds}" != "$MSG" ]; then
            deny "$MSG"
        fi
        ;;
esac

# EXIT EARLY if this is NOT a git commit command.
# Match: `git commit`, `git commit -m ...`, `cd X && git commit ...`
# Don't match: `git log`, `git status`, `git commit-tree`, etc.
# The same `git` prefix pre-bash-safety uses (its GIT_CMD), so a global
# option or a path-qualified git cannot slip past this gate: `git -C <dir>
# commit`, `git -c user.name=x commit`, `/usr/bin/git commit`. Before
# v1.72.0 this matched only a bare `git commit`, so every one of those
# skipped the structural checks below while the description check -- which
# runs earlier and parses the command itself -- still saw them (BL-021).
# `commit` must end the word: `git commit-tree` is a different command.
GIT_COMMIT_RE='(^|[^A-Za-z0-9_.-])([^[:space:];&|]*/)?[Gg][Ii][Tt]([[:space:]]+((-[Cc]|--(git[-_]dir|work[-_]tree|namespace|exec[-_]path|config[-_]env|super[-_]prefix|attr[-_]source|list[-_]cmds|shallow[-_]file))[[:space:]]+[^[:space:]]+|-[^[:space:]]+))*[[:space:]]+commit([[:space:]]|$)'
if ! echo "$COMMAND" | grep -qE "$GIT_COMMIT_RE"; then
    allow
fi

# Strip -m "..." / -m '...' / --message variants so structural checks below
# don't accidentally match text inside the commit message (e.g. a message like
# "fix .memory mount" must not skip the checks).
CMD_STRUCT=$(echo "$COMMAND" | sed -E 's/-m[[:space:]]+"[^"]*"//g; s/-m[[:space:]]+'\''[^'\'']*'\''//g; s/--message[[:space:]]+"[^"]*"//g; s/--message[[:space:]]+'\''[^'\'']*'\''//g')

# Skip commits into the ai-memory checkout itself. This is about the commit's
# target, not about `.memory/` existing: pre-v1.68.0 also skipped whenever
# `git -C .memory branch` said ai-memory, which is true in every main checkout.
BRANCH=$(git branch --show-current 2>/dev/null || echo "")

# From v1.69.1 every hook runs AT THE PROJECT ROOT, however deep the session
# sits -- so $BRANCH is the project's branch even when the agent is working
# inside the .memory/ worktree, and this skip stopped firing for it. (Before
# v1.69.1 the hook simply never ran from there: exit 127.) Ask the session's
# own folder what branch it is on as well; that is the checkout the commit
# actually lands in.
SESSION_CWD=$(printf '%s' "$INPUT" | python3 -I -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    print(""); raise SystemExit
print(d.get("cwd") or (d.get("tool_info") or {}).get("cwd") or "")
' 2>/dev/null || echo "")
# ...but ONLY when the command names no other directory. `cd <project> && git
# commit` issued from inside .memory/ targets the PROJECT, and reading the
# session's branch there would skip every check -- the mirror image of the
# fault this skip exists to avoid (verified: with this condition removed, that
# command exits 0 instead of being checked). When the command does name a
# directory, the patterns below decide, as they always did.
CWD_BRANCH=""
if [ -n "$SESSION_CWD" ] && [ -d "$SESSION_CWD" ] && \
   ! echo "$CMD_STRUCT" | grep -qE '(^|[[:space:];&|])(cd[[:space:]]|pushd[[:space:]]|git[[:space:]]+(-C|--git-dir|--work-tree)[[:space:]=])'; then
    CWD_BRANCH=$(git -C "$SESSION_CWD" branch --show-current 2>/dev/null || echo "")
fi

# The path patterns also accept a prefix, so an absolute `cd /abs/path/.memory`
# is recognised, not only the bare relative form.
if [ "$BRANCH" = "ai-memory" ] || [ "$CWD_BRANCH" = "ai-memory" ] || \
   echo "$CMD_STRUCT" | grep -qE '(^|[[:space:];&|])cd[[:space:]]+([^[:space:];&|]*/)?\.memory(/|[[:space:]]|$)|git[[:space:]]+-C[[:space:]]+([^[:space:];&|]*/)?\.memory(/|[[:space:]]|$)'; then
    allow
fi

ERRORS=""

# 2. Skeleton-only checks: VERSION must match README and MASTER_PLAN.
# Strict match for the markdown table row `| Skeleton Path | . |` — value
# column must be literally `.`. Pre-v1.63.2 used `'Skeleton Path.*\.'`
# which matched any dot anywhere on the line, so downstream projects with
# Skeleton Path values like `../agentskel`, `~/.agentskel/skeleton`, or
# `./agentskel` all triggered these checks incorrectly.
# A commit aimed at ANOTHER repository must not be judged by this project's
# markers. v1.72.0 widened the gate above to accept `git -C <dir> commit`,
# which made that reachable for the first time: from the skeleton root,
# `git -C ../other-project commit` was refused with "README.md version !=
# VERSION" about markers that have nothing to do with it.
TARGETS_ELSEWHERE=""
if echo "$CMD_STRUCT" | grep -qE "git[[:space:]]+(-C|--git-dir|--work-tree)[[:space:]]*=?[[:space:]]*[^[:space:];&|]+" ; then
    TARGET_DIR=$(echo "$CMD_STRUCT" | sed -nE 's/.*git[[:space:]]+(-C|--git-dir|--work-tree)[[:space:]]*=?[[:space:]]*([^[:space:];&|]+).*/\2/p' | head -1)
    case "$TARGET_DIR" in
        ""|"."|"./"|"$PWD"|"$PWD/") ;;
        *) TARGETS_ELSEWHERE=yes ;;
    esac
fi

if [ -z "$TARGETS_ELSEWHERE" ] && [ -f ".memory/CONFIG.md" ] && grep -qE '^\|[[:space:]]+Skeleton Path[[:space:]]+\|[[:space:]]+\.[[:space:]]+\|' .memory/CONFIG.md 2>/dev/null; then
    if [ -f "VERSION" ]; then
        SKEL_VERSION=$(tr -d '[:space:]' < VERSION)

        # Match X.Y.Z or X.Y format
        if [ -f "README.md" ]; then
            README_VERSION=$(grep -oE '\*\*v[0-9]+\.[0-9]+(\.[0-9]+)?\*\* — see' README.md | head -1 | sed -E 's/^\*\*v//; s/\*\* — see$//' || echo "")
            if [ -n "$README_VERSION" ] && [ "$README_VERSION" != "$SKEL_VERSION" ]; then
                ERRORS="${ERRORS}README.md version (v${README_VERSION}) != VERSION (${SKEL_VERSION}). "
            fi
        fi

        if [ -f "MASTER_PLAN.md" ]; then
            MP_VERSION=$(grep -oE 'Corresponds to: agentskel v[0-9]+\.[0-9]+(\.[0-9]+)?' MASTER_PLAN.md | sed 's/^Corresponds to: agentskel v//' || echo "")
            if [ -n "$MP_VERSION" ] && [ "$MP_VERSION" != "$SKEL_VERSION" ]; then
                ERRORS="${ERRORS}MASTER_PLAN.md version (v${MP_VERSION}) != VERSION (${SKEL_VERSION}). "
            fi
        fi
    fi
fi

if [ -n "$ERRORS" ]; then
    deny "${ERRORS}Fix before committing."
fi

allow
