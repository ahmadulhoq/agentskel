#!/usr/bin/env bash
# agentskel stop hook — verify no uncommitted changes remain before finishing.
# Exits 0 (allow stop) or 2 (block with message).
# Installed to .claude/hooks/ by setup-skeleton / sync-skeleton.
set -euo pipefail

WARNINGS=""

# Check for uncommitted project file changes (excluding .memory/ worktree)
PROJECT_DIRTY=$(git status --porcelain 2>/dev/null | grep -v "^.. \.memory" | grep -v "^$" || true)
if [ -n "$PROJECT_DIRTY" ]; then
    WARNINGS="${WARNINGS}Uncommitted project file changes — run task-completion before finishing:\n${PROJECT_DIRTY}\n"
fi

# Check for uncommitted .memory/ changes
if [ -d ".memory" ]; then
    MEMORY_DIRTY=$(git -C .memory status --porcelain 2>/dev/null | grep -v "RESUME.md" | grep -v "^$" || true)
    if [ -n "$MEMORY_DIRTY" ]; then
        WARNINGS="${WARNINGS}Uncommitted .memory/ changes — commit to ai-memory before finishing:\n${MEMORY_DIRTY}\n"
    fi
fi


# --- BL-004: did this task log itself? -------------------------------------
# Compares the newest commit on the project branch with the newest commit that
# touched .memory/CHANGELOG.md. Project newer => the work landed and the log
# did not. A NOTICE only: it is added to the output but never to WARNINGS, so
# it cannot block a stop on its own and cannot loop.
CHANGELOG_NOTICE=""
if [ -d ".memory" ]; then
    # Only unpushed work counts. Comparing HEAD's timestamp alone made a `git
    # pull`, a merge commit, a rebase or an --amend look like new work, and the
    # notice then fired on every stop of every later session -- including
    # read-only ones, where task-completion must NOT be run.
    UPSTREAM=$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true)
    AHEAD=yes
    if [ -n "$UPSTREAM" ]; then
        COUNT=$(git rev-list --count "$UPSTREAM"..HEAD 2>/dev/null || echo 0)
        [ "${COUNT:-0}" -gt 0 ] 2>/dev/null || AHEAD=no
    fi
    if [ "$AHEAD" = yes ]; then
        LAST_CODE=$(git log -1 --format=%ct 2>/dev/null || true)
        LAST_LOG=$(git -C .memory log -1 --format=%ct -- CHANGELOG.md 2>/dev/null || true)
        if [ -n "$LAST_CODE" ] && [ -n "$LAST_LOG" ] && [ "$LAST_CODE" -gt "$LAST_LOG" ] 2>/dev/null; then
            CHANGELOG_NOTICE="Note: the newest unpushed project commit is newer than the newest .memory/CHANGELOG.md commit — if this task changed files outside .memory/, run task-completion so it is logged. (Not blocking.)"
        fi
    fi
fi
# --- end BL-004 -------------------------------------------------------------

if [ -n "$WARNINGS" ]; then
    printf "agentskel stop check:\n%b" "$WARNINGS" >&2
    [ -n "$CHANGELOG_NOTICE" ] && printf "%s\n" "$CHANGELOG_NOTICE" >&2
    exit 2
fi

if [ -n "$CHANGELOG_NOTICE" ]; then
    printf "agentskel stop check: %s\n" "$CHANGELOG_NOTICE" >&2
fi

exit 0
