#!/usr/bin/env bash
# Plan-gate reminder (advisory) + the enforcement-file guard, which DENIES an
# edit aimed at a hook script or a tool's hook config (Gemini CLI variant).
# Wired via .gemini/settings.json BeforeTool hook on `replace` and `write_file`.
#
# Gemini contract: stdout MUST be JSON only. Normally we allow and inject a systemMessage
# so the reminder is visible in the terminal. stderr could carry logs but the
# user-visible reminder lives in systemMessage.
set -euo pipefail


# --- BL-011: the enforcement files are not editable through Edit/Write -------
# An agent that can rewrite pre-bash-safety.sh, or chmod it away, can then run
# anything. Bash hooks never see the Edit/Write tools, so this is where that
# has to be caught. setup-skeleton and sync-skeleton install these files with
# `cp` through Bash and are unaffected.
INPUT=$(cat 2>/dev/null || true)
TARGET=$(printf '%s' "$INPUT" | python3 -I -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    print(""); raise SystemExit
ti = d.get("tool_input") or {}
tf = d.get("tool_info") or {}
print(ti.get("file_path") or ti.get("path") or ti.get("absolute_path")
      or tf.get("file_path") or tf.get("path") or d.get("file_path") or "")
' 2>/dev/null) || TARGET="__READER_FAILED__"

# If python3 is missing or raises we cannot tell which file this edit targets,
# so the guard did not run. Say so and refuse, rather than waving it through
# silently -- the same rule BL-012 applies on the Bash side.
if [ "$TARGET" = "__READER_FAILED__" ]; then
    DENY_MSG="agentskel: could not read which file this edit targets (python3 missing or failing), so the enforcement-file guard could not run. Refusing rather than allowing an unchecked edit."
    DENY_MSG="$DENY_MSG" python3 -I -c '
import json, os
m = os.environ["DENY_MSG"]
print(json.dumps({"decision": "deny", "reason": m, "systemMessage": m}))
' 2>/dev/null || printf '{"decision":"deny","reason":"agentskel: guard could not run"}\n'
    exit 0
fi

case "$TARGET" in
    */.claude/hooks/*|.claude/hooks/*|\
    */.gemini/hooks/*|.gemini/hooks/*|\
    */.cursor/hooks/*|.cursor/hooks/*|\
    */.windsurf/hooks/*|.windsurf/hooks/*|\
    */.codex/hooks/*|.codex/hooks/*|\
    */.claude/settings*.json|.claude/settings*.json|\
    */.gemini/settings.json|.gemini/settings.json|\
    */.cursor/hooks.json|.cursor/hooks.json|\
    */.windsurf/hooks.json|.windsurf/hooks.json|\
    */.codex/hooks.json|.codex/hooks.json)
        DENY_MSG="agentskel: '$TARGET' is one of this project's enforcement files (a hook script or a tool's hook config). Editing it from inside a session can switch the guard off, so it is not allowed here. Install or update it by COPYING it into place (cp is allowed, and is how setup-skeleton and sync-skeleton do it; in the skeleton repo itself, cp from core/<tool>-hooks/), or ask the user to make the change."
        DENY_MSG="$DENY_MSG" python3 -I -c '
import json, os
m = os.environ["DENY_MSG"]
print(json.dumps({"decision": "deny", "reason": m, "systemMessage": m}))
' || printf '{"decision":"deny","reason":"agentskel: enforcement file"}\n'
        exit 0
        ;;
esac
# --- end BL-011 --------------------------------------------------------------


printf '{"decision":"allow","systemMessage":"PLAN CHECK (agentskel): Before editing — have you presented a plan and received explicit approval (\\"go ahead\\" / \\"do it\\" / \\"proceed\\") in the current exchange? If not, stop and present a plan first."}\n'
exit 0
