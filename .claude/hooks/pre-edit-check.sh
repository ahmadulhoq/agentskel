#!/usr/bin/env bash
# Plan-gate reminder (advisory, exit 0) + the enforcement-file guard, which
# DENIES (exit 2) an Edit/Write aimed at a hook script or a tool's hook config.
# Reminds the agent to verify explicit approval before any file edit.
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
' 2>/dev/null || echo "")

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
        DENY_MSG="agentskel: '$TARGET' is one of this project's enforcement files (a hook script or a tool's hook config). Editing it from inside a session can switch the guard off, so it is not allowed here. Install or update it with setup-skeleton / sync-skeleton, which copy it from the skeleton, or ask the user to make the change."
        echo "$DENY_MSG" >&2
        exit 2
        ;;
esac
# --- end BL-011 --------------------------------------------------------------

printf "PLAN CHECK (agentskel): Before editing — have you presented a plan and received explicit approval (\"go ahead\" / \"do it\" / \"proceed\") in the current exchange? If not, stop and present a plan first.\n"
exit 0
