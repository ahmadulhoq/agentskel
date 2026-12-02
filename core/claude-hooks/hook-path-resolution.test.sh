#!/usr/bin/env bash
# Tests that each tool's configured hook command finds the hook AND runs it at
# the project root, from any folder a session may sit in (BL-015, v1.69.1).
#
# The other suites test the rules (pre-bash-safety.test.sh) and the per-tool
# wrappers (pre-bash-safety-tools.test.sh). Both invoke the hook by a path they
# build themselves, so neither can see a fault in what the CONFIGS carry. That
# blind spot is why BL-015 survived every green run.
#
# Two things are asserted, because fixing only the first is a trap:
#   1. the hook is FOUND            (exit 2 from a stub, never 127)
#   2. it runs with cwd = PROJECT ROOT
# Resolving only the script path leaves the hook reading the wrong repository:
# stop-verify calls a dirty .memory/ worktree "uncommitted project files" and
# blocks every stop, and `[ -d .memory ]` is false from any subfolder, so the
# memory check silently passes. A stub that reports its own $PWD catches that.
#
# Usage: bash hook-path-resolution.test.sh      (exit 0 = all pass)
set -uo pipefail

CORE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"   # core/claude-hooks
REPO="$(cd "$CORE/../.." && pwd)"                       # repo root
TMP=$(mktemp -d)
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); }
bad() { fail=$((fail+1)); printf '  FAIL  %s\n' "$1"; }

# Derived, not hand-listed, so a tool config that exists but was forgotten
# here cannot be silently untested.
# (a read loop, not mapfile -- this repo still supports macOS bash 3.2)
CFGS=()
while IFS= read -r c; do
    [ -n "$c" ] && CFGS+=("$c")
done < <(cd "$REPO" && ls core/*-hooks/settings.json core/*-hooks/hooks.json 2>/dev/null)
CFGS+=(".claude/settings.json")
[ ${#CFGS[@]} -ge 6 ] || { echo "expected >=6 configs, found ${#CFGS[@]}"; exit 1; }

dotdir() { # core/<tool>-hooks/... -> .<tool>   | .claude/settings.json -> .claude
    case $1 in
        .claude/*) echo ".claude" ;;
        *) t=${1#core/}; echo ".${t%%-hooks/*}" ;;
    esac
}

# Every hook command in a config. A command contains quotes of its own, so
# this must be a JSON parse, not a grep.
commands() {
    python3 - "$1" <<'PY'
import json, sys
out, seen = [], set()
def walk(n):
    if isinstance(n, dict):
        c = n.get("command")
        if isinstance(c, str) and c not in seen:
            seen.add(c); out.append(c)
        for v in n.values(): walk(v)
    elif isinstance(n, list):
        for v in n: walk(v)
walk(json.load(open(sys.argv[1])))
print("\n".join(out))
PY
}

# The hook name is the dispatcher's argument -- the last word of the command.
hookname() { echo "${1##* }"; }

PROJ="$TMP/proj"
mkdir -p "$PROJ/scripts/deeper"
git -C "$PROJ" init -q
git -C "$PROJ" config user.email t@t.t; git -C "$PROJ" config user.name t
: > "$PROJ/seed"; git -C "$PROJ" add seed; git -C "$PROJ" commit -qm seed
git -C "$PROJ" branch -q ai-memory
git -C "$PROJ" worktree add -q "$PROJ/.memory" ai-memory
# A nested repository: `git rev-parse` resolves to THIS, not to the project,
# which is why resolution must not depend on git.
mkdir -p "$PROJ/vendor/dep" && git -C "$PROJ/vendor/dep" init -q

for cfg in "${CFGS[@]}"; do
    dot=$(dotdir "$cfg")
    [ -f "$REPO/$cfg" ] || { bad "$cfg: missing"; continue; }
    mkdir -p "$PROJ/$dot/hooks"
    # Real dispatcher, stub hooks: a failure is resolution, never rule logic.
    cp "$REPO/core/claude-hooks/run" "$PROJ/$dot/hooks/run"
    chmod +x "$PROJ/$dot/hooks/run"

    while IFS= read -r cmd; do
        [ -n "$cmd" ] || continue
        h=$(hookname "$cmd")
        printf '#!/bin/sh\nprintf "%%s" "$PWD"\nexit 2\n' > "$PROJ/$dot/hooks/$h"
        chmod +x "$PROJ/$dot/hooks/$h"

        for cwd in "." "scripts" "scripts/deeper" ".memory" "vendor/dep" "$dot/hooks"; do
            [ -d "$PROJ/$cwd" ] || continue
            out=$( cd "$PROJ/$cwd" && sh -c "$cmd" </dev/null 2>/dev/null )
            rc=$?
            if [ "$rc" = 127 ]; then
                bad "$cfg from $cwd/: hook not found (127, fails open) -- $h"
            elif [ "$rc" != 2 ]; then
                bad "$cfg from $cwd/: exit $rc (expected 2) -- $h"
            elif [ "$out" != "$PROJ" ]; then
                bad "$cfg from $cwd/: ran at '$out', expected project root -- $h"
            else
                ok
            fi
        done

        # An inherited CLAUDE_PROJECT_DIR naming a DIFFERENT project must not
        # win over the real root. (The v1.69.1 first pass consulted it first,
        # so a stale value silently redirected the lookup.)
        out=$( cd "$PROJ/scripts" && CLAUDE_PROJECT_DIR="$TMP/elsewhere" sh -c "$cmd" </dev/null 2>/dev/null )
        rc=$?
        if [ "$rc" = 2 ] && [ "$out" = "$PROJ" ]; then ok
        else bad "$cfg: a stale CLAUDE_PROJECT_DIR changed the result (exit $rc, cwd '$out') -- $h"; fi
    done < <(commands "$REPO/$cfg")
done

# Outside any project: a guard that cannot be found must block, not allow --
# except the Stop hook, which must not strand the session.
mkdir -p "$TMP/outside"
while IFS= read -r cmd; do
    [ -n "$cmd" ] || continue
    h=$(hookname "$cmd")
    ( cd "$TMP/outside" && sh -c "$cmd" </dev/null >/dev/null 2>&1 ); rc=$?
    want=2; [ "$h" = "stop-verify.sh" ] && want=0
    if [ "$rc" = "$want" ]; then ok
    else bad "outside a project: $h exited $rc, expected $want (fail-closed)"; fi
done < <(commands "$REPO/core/claude-hooks/settings.json")

# A suite that runs zero cases must not report success. If python3 is missing
# or a config stops parsing, commands() yields nothing, no case runs, and
# "0 passed, 0 failed" would otherwise exit 0 -- green having tested nothing.
# 29 unique commands x (6 folders + 1 stale-CLAUDE_PROJECT_DIR) + 5 outside.
EXPECTED=208
echo
echo "$pass passed, $fail failed"
if [ "$((pass+fail))" -ne "$EXPECTED" ]; then
    echo "ERROR: ran $((pass+fail)) cases, expected $EXPECTED -- cases were skipped"
    exit 1
fi
[ "$fail" -eq 0 ]
