#!/usr/bin/env bash
# Tests that each tool's configured hook command finds the hook AND runs it at
# the project root, from any folder a session may sit in (BL-015, v1.69.1).
#
# The other suites test the rules (pre-bash-safety.test.sh) and the per-tool
# wrappers (pre-bash-safety-tools.test.sh). Both invoke the hook by a path they
# build themselves, so neither can see a fault in what the CONFIGS carry. That
# blind spot is why BL-015 survived every green run.
#
# A hook command has three possible outcomes, and each is asserted here in the
# tool's OWN contract -- exit codes for Claude/Codex/Windsurf, JSON on stdout
# for Cursor, JSON plus exit code for Gemini:
#
#   1. dispatcher found     -> runs, with cwd = PROJECT ROOT, stdin intact
#   2. dispatcher not found -> says so on stderr, and ALLOWS
#
# Case 2 covers both a broken install and a session outside any project, and it
# allows on purpose: a guard that cannot run must not brick the session, since
# denying there also denies the `cd` that would get back to the project. That a
# broken install cannot ship is enforced instead by validate.py check 13.
#
# Resolving only the script path leaves the hook reading the wrong repository:
# stop-verify calls a dirty .memory/ worktree "uncommitted project files" and
# blocks every stop, and `[ -d .memory ]` is false from any subfolder, so the
# memory check silently passes. A stub that reports its own $PWD catches that.
#
# What this suite does NOT cover: whether setup-skeleton actually installs the
# dispatcher it points at, and whether the three paths inside one command agree.
# It copies the dispatcher in itself, so it cannot see either -- those are
# scripts/validate.py check 13 (hook install coverage).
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

# Read one answer in that tool's own contract. Anything outside the contract is
# BAD, never ALLOW -- for Cursor a bare non-zero exit is a hook ERROR, not a
# deny, so counting it as a block would hide a fail-open.
classify() { # dot rc stdout
    case $1 in
        .cursor)
            python3 -I -c '
import json, sys
try:
    d = json.loads(sys.argv[1])
except Exception:
    print("BAD"); raise SystemExit
print({"deny": "DENY", "allow": "ALLOW"}.get(d.get("permission"), "BAD"))' "$3" ;;
        .gemini)
            if [ "$2" = 2 ] && [ -z "$3" ]; then echo DENY
            elif [ "$2" = 0 ] && [ "$3" = '{"decision":"allow"}' ]; then echo ALLOW
            else echo BAD; fi ;;
        *)
            if [ "$2" = 2 ] && [ -z "$3" ]; then echo DENY
            elif [ "$2" = 0 ] && [ -z "$3" ]; then echo ALLOW
            else echo BAD; fi ;;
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

# The hook name is the dispatcher's argument in the `exec` clause. It is NOT
# the last word of the command -- the command continues past it into the
# not-found branches.
hookname() { echo "$1" | sed -n 's/.*exec \.[a-z]*\/hooks\/run \([A-Za-z0-9._-]*\).*/\1/p'; }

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

# Case 2 fixture: an agentskel project (it has .agents/) whose dispatcher was
# never installed. Case 3 fixture: no project marker anywhere above.
mkdir -p "$TMP/broken/.agents" "$TMP/broken/sub" "$TMP/outside"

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
        [ -n "$h" ] || { bad "$cfg: no exec clause in a command -- cannot tell which hook it runs"; continue; }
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

echo "== the dispatcher cannot be found: warn and allow, in each contract"
# A guard that cannot run must not brick the session. Denying here sounds safer
# and is not: every command from that cwd is denied, including the `cd` that
# would get back to the project -- reproduced in this session by accident, from
# nothing more than a scratch directory. So: say so on stderr, and allow.
#
# Two shapes must behave identically -- an agentskel project whose dispatcher
# was never installed (BL-015's own failure mode, which the v1.69.1 first pass
# shipped for Cursor, Windsurf and Codex), and a folder that is not a project
# at all. That the first no longer denies is covered instead by validate.py
# check 13, which refuses to let such an install ship.
for fixture in "$TMP/broken/sub" "$TMP/outside"; do
    for cfg in "${CFGS[@]}"; do
        dot=$(dotdir "$cfg")
        [ -f "$REPO/$cfg" ] || continue
        while IFS= read -r cmd; do
            [ -n "$cmd" ] || continue
            h=$(hookname "$cmd"); [ -n "$h" ] || continue
            out=$( cd "$fixture" && sh -c "$cmd" </dev/null 2>/dev/null ); rc=$?
            err=$( cd "$fixture" && sh -c "$cmd" </dev/null 2>&1 >/dev/null )
            got=$(classify "$dot" "$rc" "$out")
            if [ "$got" != ALLOW ]; then
                bad "$cfg in ${fixture##*/}: $h gave $got, want ALLOW (rc=$rc, out='${out:0:40}')"
            elif [ -z "$err" ]; then
                bad "$cfg in ${fixture##*/}: $h allowed SILENTLY -- a hook that did not run must say so"
            else
                ok
            fi
        done < <(commands "$REPO/$cfg")
    done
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
STDIN_CMD=${BASE//pre-bash-safety.sh/stdin-echo.sh}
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

# A suite that runs zero cases must not report success. If python3 is missing
# or a config stops parsing, commands() yields nothing, no case runs, and
# "0 passed, 0 failed" would otherwise exit 0 -- green having tested nothing.
#   29 unique commands x (6 folders + 1 stale-CLAUDE_PROJECT_DIR) = 203
#   + 29 broken-install + 29 outside                             =  58
#   + 2 dispatchers x 3 stdin + 10 dispatcher branch              =  16
EXPECTED=277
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
