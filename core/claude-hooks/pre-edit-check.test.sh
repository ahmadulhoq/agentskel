#!/usr/bin/env bash
# Tests the enforcement-file guard in pre-edit-check (BL-011, v1.72.0).
#
# pre-edit-check is otherwise advisory: it prints a plan reminder and exits 0.
# The guard is the one thing in it that can DENY, and it exists because Bash
# hooks never see the Edit and Write tools -- so without it an agent can
# rewrite or truncate pre-bash-safety.sh and then run anything.
#
# Cursor is not covered: its edit hook is afterFileEdit, which fires once the
# file has already changed, so a deny there prevents nothing. That is a real
# gap, not an oversight -- see BL-011 in .memory/BACKLOG.md.
#
# Usage: bash pre-edit-check.test.sh      (exit 0 = all pass)
set -uo pipefail

# A `cd` to a path that starts with neither / nor ./ consults CDPATH, and when
# CDPATH is set `cd` ECHOES the directory it picked -- which lands inside every
# $(cd ... && pwd) in this file and silently derails the run. Neutralise it.
CDPATH=

CORE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VARIANTS=(claude gemini windsurf)
pass=0; fail=0

# Each tool's stdin shape, and how to read its verdict.
hook_json() { # variant path
    python3 -I - "$1" "$2" <<'PY'
import json, sys
v, path = sys.argv[1:3]
if v == "windsurf":
    d = {"agent_action_name": "pre_write_code", "tool_info": {"file_path": path}}
elif v == "gemini":
    d = {"tool_name": "replace", "tool_input": {"file_path": path}}
else:
    d = {"tool_name": "Edit", "tool_input": {"file_path": path}}
print(json.dumps(d))
PY
}

verdict() { # variant rc stdout
    case "$1" in
        gemini)
            python3 -I -c '
import json, sys
try:
    d = json.loads(sys.argv[1])
except Exception:
    print("BAD"); raise SystemExit
print({"deny": "DENY", "allow": "ALLOW"}.get(d.get("decision"), "BAD"))' "$3" ;;
        *)
            if [ "$2" = 2 ]; then echo DENY
            elif [ "$2" = 0 ]; then echo ALLOW
            else echo "BAD(rc=$2)"; fi ;;
    esac
}

expect() { # DENY|ALLOW label path
    local want=$1 label=$2 path=$3 v out rc got
    for v in "${VARIANTS[@]}"; do
        out=$(hook_json "$v" "$path" | bash "$CORE/$v-hooks/pre-edit-check.sh" 2>/dev/null)
        rc=$?
        got=$(verdict "$v" "$rc" "$out")
        if [ "$got" = "$want" ]; then pass=$((pass + 1))
        else fail=$((fail + 1)); echo "FAIL [$v: $got, want $want] $label ($path)"; fi
    done
}

echo "== the enforcement files are not editable from inside a session"
expect DENY "the rule engine itself"            ".claude/hooks/pre-bash-safety.sh"
expect DENY "the dispatcher"                    ".claude/hooks/run"
expect DENY "a helper beside it"                ".claude/hooks/pre-bash-commands.py"
expect DENY "absolute path to a hook"           "/home/u/proj/.claude/hooks/pre-bash-safety.sh"
expect DENY "the settings that wire them"       ".claude/settings.json"
expect DENY "the headless re-wire"              ".claude/settings.headless.json"
expect DENY "local settings"                    ".claude/settings.local.json"
expect DENY "another tool's hook dir"           ".gemini/hooks/pre-bash-safety.sh"
expect DENY "another tool's hook config"        ".cursor/hooks.json"
expect DENY "windsurf hook config"              ".windsurf/hooks.json"
expect DENY "codex hook config"                 ".codex/hooks.json"

echo "== ordinary work, and skeleton development, are untouched"
expect ALLOW "a source file"                    "src/app.ts"
expect ALLOW "a doc"                            "docs/AUTONOMY-MODES.md"
expect ALLOW "the skeleton's own template"      "core/claude-hooks/pre-bash-safety.sh"
expect ALLOW "the skeleton's own settings"      "core/claude-hooks/settings.json"
expect ALLOW "a file merely named like one"     "notes/claude-hooks-ideas.md"
expect ALLOW "memory"                           ".memory/CHANGELOG.md"

echo "== a malformed or empty payload must not deny ordinary edits"
for v in "${VARIANTS[@]}"; do
    out=$(printf 'not json' | bash "$CORE/$v-hooks/pre-edit-check.sh" 2>/dev/null); rc=$?
    got=$(verdict "$v" "$rc" "$out")
    if [ "$got" = ALLOW ]; then pass=$((pass + 1))
    else fail=$((fail + 1)); echo "FAIL [$v: $got, want ALLOW] malformed stdin"; fi
done

echo "== a guard that cannot run refuses, instead of waving the edit through"
# Distinct from the malformed case above: there the reader WORKED and found no
# path (allow). Here the reader itself cannot run, so we do not know what the
# edit targets -- BL-012's rule, applied to this hook.
NOPY=$(mktemp -d)
trap 'rm -rf "$NOPY"' EXIT
printf '#!/bin/sh\nexit 127\n' > "$NOPY/python3"
chmod +x "$NOPY/python3"
for v in "${VARIANTS[@]}"; do
    out=$(hook_json "$v" "src/app.ts" | PATH="$NOPY:$PATH" bash "$CORE/$v-hooks/pre-edit-check.sh" 2>/dev/null)
    rc=$?
    got=$(verdict "$v" "$rc" "$out")
    if [ "$got" = DENY ]; then pass=$((pass + 1))
    else fail=$((fail + 1)); echo "FAIL [$v: $got, want DENY] reader broken — must not allow an unchecked edit"; fi
done

# 17 expect() calls x 3 variants + 3 malformed + 3 broken-reader = 57
EXPECTED=57
echo
echo "${VARIANTS[*]}: $pass passed, $fail failed"
ran=$((pass + fail))
if [ "$ran" -ne "$EXPECTED" ]; then
    echo "ERROR: ran $ran cases, expected $EXPECTED -- cases were skipped or added"
    exit 1
fi
[ "$fail" -eq 0 ]
