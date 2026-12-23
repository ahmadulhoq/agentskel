#!/usr/bin/env bash
# Advisory plan-gate check (Windsurf variant).
# Wired via .windsurf/hooks.json `pre_write_code` event.
# Plan reminder is informational (stderr, visible if show_output: true); the
# enforcement-file guard below DENIES (exit 2) an edit aimed at a hook script
# or a tool's hook config.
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
    echo "$DENY_MSG" >&2
    exit 2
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
        echo "$DENY_MSG" >&2
        exit 2
        ;;
esac
# --- end BL-011 --------------------------------------------------------------


echo "PLAN CHECK (agentskel): Before continuing edits — have you presented a plan and received explicit approval (\"go ahead\" / \"do it\" / \"proceed\") in the current exchange? If not, stop and present a plan first." >&2
exit 0
