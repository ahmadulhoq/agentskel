#!/usr/bin/env bash
# Tests that each tool's configured hook command finds the hook AND runs it at
# the project root, from any folder a session may sit in (BL-015, v1.69.1).
#
# The other suites test the rules (pre-bash-safety.test.sh) and the per-tool
# wrappers (pre-bash-safety-tools.test.sh). Both invoke the hook by a path they
# build themselves, so neither can see a fault in what the CONFIGS carry. That
# blind spot is why BL-015 survived every green run.
#
# Three things are asserted, because fixing only the first is a trap:
#   1. the hook is FOUND            (exit 2 from a stub, never 127)
#   2. it runs with cwd = PROJECT ROOT
#   3. its stdin arrives intact
# Resolving only the script path leaves the hook reading the wrong repository:
# stop-verify calls a dirty .memory/ worktree "uncommitted project files" and
# blocks every stop, and `[ -d .memory ]` is false from any subfolder, so the
# memory check silently passes. A stub that reports its own $PWD catches that.
#
# What this suite does NOT cover: whether setup-skeleton actually installs the
# dispatcher it points at. It copies `run` in itself, so it cannot see that
# gap -- scripts/validate.py check 13 (hook install coverage) owns it.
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
# agentskel's own installed config, run against its own installed dispatcher.
CFGS+=(".claude/settings.json")
[ ${#CFGS[@]} -ge 6 ] || { echo "expected >=6 configs, found ${#CFGS[@]}"; exit 1; }

dotdir() { # core/<tool>-hooks/... -> .<tool>   | .claude/settings.json -> .claude
    case $1 in
        .claude/*) echo ".claude" ;;
        *) t=${1#core/}; echo ".${t%%-hooks/*}" ;;
    esac
}

# The dispatcher a config is tested against. For agentskel's own
# .claude/settings.json that is the dispatcher this repo actually runs, not the
# template -- otherwise a drifted or non-executable .claude/hooks/run would
# never be exercised here. (validate.py check 13 guards the drift itself.)
dispatcher_for() {
    case $1 in
        .claude/*) echo "$REPO/.claude/hooks/run" ;;
        *)         echo "$REPO/core/claude-hooks/run" ;;
    esac
}

# Hooks whose ABSENCE must not block, so their finder exits 0, not 2.
soft_hook() { case $1 in stop-verify.sh|pre-edit-check.sh) return 0 ;; *) return 1 ;; esac; }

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

echo "== every config, from every folder a session may sit in"
for cfg in "${CFGS[@]}"; do
    dot=$(dotdir "$cfg")
    [ -f "$REPO/$cfg" ] || { bad "$cfg: missing"; continue; }
    disp=$(dispatcher_for "$cfg")
    [ -x "$disp" ] || { bad "$cfg: dispatcher $disp is missing or not executable"; continue; }
    mkdir -p "$PROJ/$dot/hooks"
    # Real dispatcher, stub hooks: a failure is resolution, never rule logic.
    cp "$disp" "$PROJ/$dot/hooks/run"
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

echo "== stdin reaches the hook"
# Every real hook reads its command as JSON on stdin. `exec` passes it through,
# but a dispatcher that grew a read/cat, or swapped exec for a pipeline, would
# hand every hook an empty document -- and an empty command is allowed by every
# rule, silently. No other case in this suite feeds stdin.
#
# Both dispatcher copies are tested by name. The loop above writes them to the
# same $PROJ/.claude/hooks/run in turn, so whichever config ran last would
# otherwise be the only one left on disk here -- and a fault in the other would
# go unseen.
printf '#!/bin/sh\ncat\nexit 2\n' > "$PROJ/.claude/hooks/stdin-echo.sh"
chmod +x "$PROJ/.claude/hooks/stdin-echo.sh"
BASE=$(commands "$REPO/core/claude-hooks/settings.json" | head -1)
STDIN_CMD="${BASE% *} stdin-echo.sh"
PAYLOAD='{"tool_input":{"command":"git status"},"cwd":"/x"}'
for src in "$REPO/core/claude-hooks/run" "$REPO/.claude/hooks/run"; do
    [ -x "$src" ] || { bad "stdin: $src is missing or not executable"; continue; }
    cp "$src" "$PROJ/.claude/hooks/run"; chmod +x "$PROJ/.claude/hooks/run"
    for cwd in "." "scripts" ".memory"; do
        out=$( cd "$PROJ/$cwd" && printf '%s' "$PAYLOAD" | sh -c "$STDIN_CMD" 2>/dev/null )
        rc=$?
        if [ "$rc" != 2 ]; then bad "stdin via ${src#$REPO/} from $cwd/: exit $rc (expected 2)"
        elif [ "$out" != "$PAYLOAD" ]; then bad "stdin via ${src#$REPO/} from $cwd/: hook received '$out', expected the payload intact"
        else ok; fi
    done
done

echo "== the dispatcher's own missing-hook branch"
# The cases above always create the stub first, so they never reach this code.
# Flipping its two arms, or deleting the case block, must not stay green.
MT="$TMP/empty-hooks"
mkdir -p "$MT"
cp "$REPO/core/claude-hooks/run" "$MT/run"; chmod +x "$MT/run"
for h in pre-bash-safety.sh pre-commit-check.sh pre-memory-push.sh nope.sh; do
    "$MT/run" "$h" </dev/null >/dev/null 2>&1; rc=$?
    if [ "$rc" = 2 ]; then ok
    else bad "dispatcher: missing guard '$h' exited $rc, expected 2 (absent must mean block)"; fi
done
for h in stop-verify.sh pre-edit-check.sh; do
    "$MT/run" "$h" </dev/null >/dev/null 2>&1; rc=$?
    if [ "$rc" = 0 ]; then ok
    else bad "dispatcher: missing '$h' exited $rc, expected 0 (must not strand the session or block an edit)"; fi
done
# A hook name that is not a bare filename could reach outside the hooks folder.
for h in "" "../escape.sh" "sub/dir.sh" ".hidden"; do
    "$MT/run" "$h" </dev/null >/dev/null 2>&1; rc=$?
    if [ "$rc" = 2 ]; then ok
    else bad "dispatcher: invalid hook name '$h' exited $rc, expected 2"; fi
done

echo "== outside any project"
# A guard that cannot be found must block, not allow -- and must say why. A
# silent exit 2 reads as an unexplained failure and invites a retry loop.
mkdir -p "$TMP/outside"
while IFS= read -r cmd; do
    [ -n "$cmd" ] || continue
    h=$(hookname "$cmd")
    err=$( cd "$TMP/outside" && sh -c "$cmd" </dev/null 2>&1 >/dev/null ); rc=$?
    want=2; soft_hook "$h" && want=0
    if [ "$rc" != "$want" ]; then
        bad "outside a project: $h exited $rc, expected $want"
    elif [ -z "$err" ]; then
        bad "outside a project: $h exited $rc with nothing on stderr (a silent block has no cause)"
    else
        ok
    fi
done < <(commands "$REPO/core/claude-hooks/settings.json")

# A suite that runs zero cases must not report success. If python3 is missing
# or a config stops parsing, commands() yields nothing, no case runs, and
# "0 passed, 0 failed" would otherwise exit 0 -- green having tested nothing.
#   29 unique commands x (6 folders + 1 stale-CLAUDE_PROJECT_DIR) = 203
#   + 2 dispatchers x 3 stdin + 10 dispatcher branch + 5 outside  = 224
EXPECTED=224
echo
echo "$pass passed, $fail failed"
ran=$((pass+fail))
if [ "$ran" -lt "$EXPECTED" ]; then
    echo "ERROR: ran $ran cases, expected $EXPECTED -- $((EXPECTED-ran)) were SKIPPED (a config that stopped parsing, or a missing python3)"
    exit 1
elif [ "$ran" -gt "$EXPECTED" ]; then
    echo "ERROR: ran $ran cases, expected $EXPECTED -- $((ran-EXPECTED)) MORE than expected."
    echo "       A hook entry was probably added. Confirm the new cases are intended, then update EXPECTED."
    exit 1
fi
[ "$fail" -eq 0 ]
