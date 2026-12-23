#!/usr/bin/env bash
# agentskel stop-verify hook (Gemini CLI variant).
# Wired via .gemini/settings.json AfterAgent hook. Surfaces uncommitted
# project / .memory/ changes so the agent runs task-completion before stopping.
#
# Gemini I/O contract: stdout MUST be JSON only. We emit a systemMessage so the
# warning is visible to the user; if there are issues we also set
# decision:"deny" so the model is forced to address them rather than silently
# stop.
set -euo pipefail

# Discard stdin (AfterAgent input — not used)
cat >/dev/null 2>&1 || true

WARNINGS=""

PROJECT_DIRTY=$(git status --porcelain 2>/dev/null | grep -v "^.. \.memory" | grep -v "^$" || true)
if [ -n "$PROJECT_DIRTY" ]; then
    WARNINGS="${WARNINGS}Uncommitted project file changes — run task-completion before finishing:
${PROJECT_DIRTY}
"
fi

if [ -d ".memory" ]; then
    MEMORY_DIRTY=$(git -C .memory status --porcelain 2>/dev/null | grep -v "RESUME.md" | grep -v "^$" || true)
    if [ -n "$MEMORY_DIRTY" ]; then
        WARNINGS="${WARNINGS}Uncommitted .memory/ changes — commit to ai-memory before finishing:
${MEMORY_DIRTY}
"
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
    # Emit a JSON object with the warning, blocking the loop so the agent
    # addresses it. systemMessage shows the warning to the user.
    # The message goes through the ENVIRONMENT, never into python source. A
    # filename containing """ or a backslash used to break the generated
    # program, and a stop hook that emits no JSON fails open -- no stop check
    # at all, silently (BL-005).
    STOP_MSG="agentskel stop check:
$WARNINGS" python3 -I -c '
import json, os
msg = os.environ["STOP_MSG"]
print(json.dumps({
    "decision": "deny",
    "reason": msg,
    "systemMessage": msg,
}))
' || printf '{"decision":"deny","reason":"agentskel stop check: see the terminal","systemMessage":"agentskel stop check: see the terminal"}\n'
    exit 0
fi

if [ -n "$CHANGELOG_NOTICE" ]; then
    NOTICE_MSG="$CHANGELOG_NOTICE" python3 -I -c '
import json, os
print(json.dumps({"decision": "allow", "systemMessage": os.environ["NOTICE_MSG"]}))
' || printf '{"decision":"allow"}\n'
    exit 0
fi
printf '{"decision":"allow"}\n'
exit 0
