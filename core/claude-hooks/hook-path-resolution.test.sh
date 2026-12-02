#!/usr/bin/env bash
# Tests that each tool's configured hook command RESOLVES from any folder
# the session may be in (BL-015, v1.69.1).
#
# The other suites test the rules (pre-bash-safety.test.sh) and the per-tool
# wrappers (pre-bash-safety-tools.test.sh). Both invoke the hook by a path
# they build themselves, so neither can see the fault this suite covers:
# the hook commands in the tool CONFIGS were written as bare relative paths
# (".claude/hooks/pre-bash-safety.sh"). A tool runs a hook command from the
# session's current folder, so from a subfolder — or from the .memory/
# worktree — the shell cannot find the hook. It exits 127, which is not a
# blocking status, and the command runs unchecked. Upstream MCU-Watchlist
# measured 479 of 3,584 replayed commands skipped this way.
#
# A stub hook stands in for the real one, so this suite isolates path
# resolution from rule logic: the stub exits 2 for every input. Any exit
# other than 2 means the configured command did not reach the hook.
#
# Usage: bash hook-path-resolution.test.sh      (exit 0 = all pass)
set -uo pipefail

CORE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="$(cd "$CORE/.." && pwd)"
TMP=$(mktemp -d)
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT
pass=0; fail=0

# config file -> the dot-folder its hooks are installed under
CONFIGS="
core/claude-hooks/settings.json|.claude
core/gemini-hooks/settings.json|.gemini
core/cursor-hooks/hooks.json|.cursor
core/windsurf-hooks/hooks.json|.windsurf
core/codex-hooks/hooks.json|.codex
"

ok()   { pass=$((pass+1)); }
bad()  { fail=$((fail+1)); printf '  FAIL  %s\n' "$1"; }

# Walk a config for every hook "command". A command value contains quotes of
# its own once it is prefixed, so this must be a JSON parse, not a grep.
# mode=cmd  -> the full command string, one per line
# mode=name -> just the script basename, for installing stubs
commands() { # config mode
    python3 - "$1" "$2" <<'PY'
import json, sys
cfg, mode = sys.argv[1], sys.argv[2]
out = []
def walk(node):
    if isinstance(node, dict):
        c = node.get("command")
        if isinstance(c, str):
            out.append(c)
        for v in node.values():
            walk(v)
    elif isinstance(node, list):
        for v in node:
            walk(v)
walk(json.load(open(cfg)))
seen = set()
for c in out:
    v = c.rsplit("/", 1)[-1] if mode == "name" else c
    if v not in seen:
        seen.add(v)
        print(v)
PY
}

# Build a throwaway project with a .memory worktree, so the worktree case
# is exercised the way agentskel actually lays it out.
PROJ="$TMP/proj"
mkdir -p "$PROJ/scripts"
git -C "$PROJ" init -q 2>/dev/null || { echo "git init failed"; exit 1; }
git -C "$PROJ" config user.email t@t.t
git -C "$PROJ" config user.name t
: > "$PROJ/seed"
git -C "$PROJ" add seed
git -C "$PROJ" commit -qm seed
git -C "$PROJ" branch -q ai-memory
git -C "$PROJ" worktree add -q "$PROJ/.memory" ai-memory 2>/dev/null

for entry in $CONFIGS; do
    cfg="${entry%%|*}"; dot="${entry##*|}"
    [ -f "$REPO/$cfg" ] || { bad "$cfg: missing"; continue; }

    # Install a stub for every hook the config names.
    mkdir -p "$PROJ/$dot/hooks"
    while IFS= read -r script; do
        [ -n "$script" ] || continue
        printf '#!/bin/sh\nexit 2\n' > "$PROJ/$dot/hooks/$script"
        chmod +x "$PROJ/$dot/hooks/$script"
    done <<EOF
$(commands "$REPO/$cfg" name)
EOF

    # Every distinct command string in this config, run from every folder a
    # session can sit in. 127 = the fault this suite exists to catch.
    while IFS= read -r cmd; do
        [ -n "$cmd" ] || continue
        for cwd in "." "scripts" ".memory" "$dot/hooks"; do
            [ -d "$PROJ/$cwd" ] || continue
            rc=$( cd "$PROJ/$cwd" && sh -c "$cmd" </dev/null >/dev/null 2>&1; echo $? )
            if [ "$rc" = 2 ]; then
                ok
            elif [ "$rc" = 127 ]; then
                bad "$cfg from $cwd/: hook not found (127, fails open) -- $cmd"
            else
                bad "$cfg from $cwd/: exit $rc (expected 2) -- $cmd"
            fi
        done
    done <<EOF
$(commands "$REPO/$cfg" cmd)
EOF
done

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
