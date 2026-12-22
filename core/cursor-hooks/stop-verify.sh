#!/usr/bin/env bash
# agentskel stop-verify hook (Cursor variant)
# Wired via .cursor/hooks.json stop event. Surfaces uncommitted project /
# .memory/ changes so the agent runs task-completion before stopping.
#
# Cursor I/O contract: JSON on stdout, exit 0.
set -euo pipefail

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

if [ -n "$WARNINGS" ]; then
    # The message goes through the ENVIRONMENT, never into python source. A
    # filename containing """ or a backslash used to break the generated
    # program, and a stop hook that emits no JSON fails open -- no stop check
    # at all, silently (BL-005). Same fix as v1.68.0's cursor deny().
    STOP_MSG="agentskel stop check:
$WARNINGS" python3 -I -c '
import json, os
msg = os.environ["STOP_MSG"]
print(json.dumps({
    "permission": "deny",
    "user_message": msg,
    "agent_message": msg,
}))
' || printf '{"permission":"deny","user_message":"agentskel stop check: see the terminal","agent_message":"agentskel stop check: see the terminal"}\n'
    exit 0
fi

printf '{"permission":"allow"}\n'
exit 0
