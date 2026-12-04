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
#      (settings.headless.json is the one exception: it DENIES, because it
#       stands in for a classifier that is not there -- see below)
#
# Case 2 covers both a broken install and a session outside any project, and it
# allows on purpose: a guard that cannot run must not brick the session, since
# denying there also denies the `cd` that would get back to the project. That a
# broken install cannot ship is enforced instead by validate.py check 13.
#
# settings.headless.json inverts that, deliberately. It is loaded by sessions
# with no classifier behind them (`claude -p`, the Agent SDK), where there is
# no session to rescue and nobody reading stderr -- so every not-found path
# there denies, including the dispatcher's own missing-hook branch, which it
# reaches through AGENTSKEL_FAIL_CLOSED=1.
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

# A `cd` to a path that starts with neither / nor ./ consults CDPATH, and when
# CDPATH is set `cd` ECHOES the directory it picked -- which lands inside every
# $(cd ... && pwd) in this file and silently derails the run. Neutralise it.
CDPATH=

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
done < <(cd "$REPO" && ls core/*-hooks/settings*.json core/*-hooks/hooks.json 2>/dev/null)
# agentskel's own installed configs, run against its own installed dispatcher.
# settings.headless.json is included on purpose: it is the one config a session
# WITHOUT a classifier loads, so a finder fault there is the most consequential
# of the lot -- there is nothing behind it.
CFGS+=(".claude/settings.json" ".claude/settings.headless.json")
# Floor, not a count: it must track the list below or it stops catching the
# thing it exists for. 6 core templates + 2 installed Claude configs.
[ ${#CFGS[@]} -ge 8 ] || { echo "expected >=8 configs, found ${#CFGS[@]}"; exit 1; }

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
            # Gemini's PRE-tool contract. Its post-tool (AfterAgent) hooks deny
            # with {"decision":"deny"} instead; only ALLOW is asserted here, so
            # that difference does not arise -- do not reuse this arm for one.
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
# The canonical definition of a hook command's shape is scripts/validate.py
# check 13, which asserts the walk-up test, the message and the exec all name
# the same folder and hook. Parsers here must stay consistent with it: the
# weakest copy decides whether a check runs at all, which is how this suite
# once reported a full pass with a whole section doing nothing.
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

echo "== the dispatcher cannot be found: warn and allow (deny for headless)"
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
            # The headless config is the exception, deliberately. Warn-and-allow
            # exists so a guard that cannot run cannot brick an INTERACTIVE
            # session -- denying there also denies the `cd` that would get back
            # to the project. A `claude -p` run has no session to rescue, nobody
            # reading stderr, and no classifier behind it, so this one denies.
            case $cfg in
                *settings.headless.json) want=DENY ;;
                *)                       want=ALLOW ;;
            esac
            if [ "$got" != "$want" ]; then
                bad "$cfg in ${fixture##*/}: $h gave $got, want $want (rc=$rc, out='${out:0:40}')"
            elif [ -z "$err" ]; then
                bad "$cfg in ${fixture##*/}: $h was silent -- a hook that did not run must say so"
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
# Derive the hook name rather than naming one: which entry comes first is a
# property of the config, not something this suite gets to assume. (It assumed
# pre-bash-safety.sh, and silently tested the wrong thing the moment Claude
# Code's config stopped wiring that hook.)
BASE=$(commands "$REPO/core/claude-hooks/settings.json" | head -1)
BASE_HOOK=$(hookname "$BASE")
PAYLOAD='{"tool_input":{"command":"git status"},"cwd":"/x"}'
STDIN_SRCS=("$REPO/core/claude-hooks/run" "$REPO/.claude/hooks/run")
STDIN_CWDS=("." "scripts" ".memory")
# An empty pattern makes ${BASE//.../...} a no-op, so without this guard the
# cases below would run the REAL first hook and fail with "hook received
# <pwd>" -- blaming stdin for what is actually an unparseable command. Fail the
# same cases, with the real reason. The count is DERIVED from the same lists
# the loops iterate, so adding a folder here cannot leave the two out of step
# and report "cases were skipped" instead.
if [ -z "$BASE_HOOK" ]; then
    for _src in "${STDIN_SRCS[@]}"; do
        for _cwd in "${STDIN_CWDS[@]}"; do
            bad "stdin: cannot tell which hook the first Claude entry runs (no exec clause?)"
        done
    done
    STDIN_SRCS=()
else
    # Assigned plainly, never as ${STDIN_CMD-default}: that form honours an
    # exported STDIN_CMD from the caller's environment, which would silently
    # replace the derived command and blame the dispatcher for the mismatch.
    STDIN_CMD=${BASE//$BASE_HOOK/stdin-echo.sh}
fi
for src in ${STDIN_SRCS[@]+"${STDIN_SRCS[@]}"}; do
    [ -x "$src" ] || { bad "stdin: $src is missing or not executable"; continue; }
    cp "$src" "$PROJ/.claude/hooks/run"; chmod +x "$PROJ/.claude/hooks/run"
    for cwd in "${STDIN_CWDS[@]}"; do
        out=$( cd "$PROJ/$cwd" && printf '%s' "$PAYLOAD" | sh -c "$STDIN_CMD" 2>/dev/null )
        rc=$?
        if [ "$rc" != 2 ]; then bad "stdin via ${src#$REPO/} from $cwd/: exit $rc (expected 2)"
        elif [ "$out" != "$PAYLOAD" ]; then bad "stdin via ${src#$REPO/} from $cwd/: hook received '$out', expected the payload intact"
        else ok; fi
    done
done

echo "== the dispatcher's own missing-hook branch"
# The cases above always create the stub first, so they never reach this code.
# Since the third review pass the dispatcher ALLOWS when a hook file is missing
# -- for the same reason the finder does, plus one the finder does not have:
# the same file is installed into every tool's folder, so a bare exit 2 there
# was a hook ERROR under Cursor and Gemini, i.e. a fail-open that reported
# itself as fail-closed.
MT="$TMP/empty-hooks"
mkdir -p "$MT"
cp "$REPO/core/claude-hooks/run" "$MT/run"; chmod +x "$MT/run"
for h in pre-bash-safety.sh pre-commit-check.sh pre-memory-push.sh stop-verify.sh \
         pre-edit-check.sh nope.sh "" "../escape.sh" "sub/dir.sh" ".hidden"; do
    out=$("$MT/run" "$h" </dev/null 2>/dev/null); rc=$?
    err=$("$MT/run" "$h" </dev/null 2>&1 >/dev/null)
    if [ "$rc" != 0 ]; then
        bad "dispatcher: missing '$h' exited $rc, expected 0 (it must not brick the session)"
    elif [ -n "$out" ]; then
        bad "dispatcher: missing '$h' wrote '$out' to stdout under .claude (expected nothing)"
    elif [ -z "$err" ]; then
        bad "dispatcher: missing '$h' said nothing on stderr"
    else
        ok
    fi
done
# AGENTSKEL_FAIL_CLOSED=1 turns every allow above into a deny. The headless
# config sets it in the command it execs, because the dispatcher is shared
# across five tools and otherwise allows a missing hook file -- which, with the
# dispatcher itself present, was a fail-open in the one config standing in for
# a classifier that is not there. `rm -rf /` was allowed by that path.
for h in pre-bash-safety.sh stop-verify.sh nope.sh; do
    AGENTSKEL_FAIL_CLOSED=1 "$MT/run" "$h" </dev/null >/dev/null 2>&1; rc=$?
    if [ "$rc" = 2 ]; then ok
    else bad "dispatcher: AGENTSKEL_FAIL_CLOSED=1 with missing '$h' exited $rc, expected 2"; fi
done
# ...and it says "allow" in the contract of whichever tool it was installed
# into, which it reads off its own path.
for t in cursor gemini; do
    mkdir -p "$TMP/t/.$t/hooks"
    cp "$REPO/core/claude-hooks/run" "$TMP/t/.$t/hooks/run"; chmod +x "$TMP/t/.$t/hooks/run"
    out=$("$TMP/t/.$t/hooks/run" nope.sh </dev/null 2>/dev/null); rc=$?
    case "$t:$out" in
        "cursor:{\"permission\":\"allow\"}"|"gemini:{\"decision\":\"allow\"}")
            [ "$rc" = 0 ] && ok || bad "dispatcher under .$t: exit $rc, expected 0" ;;
        *) bad "dispatcher under .$t: stdout '$out' is not that tool's allow" ;;
    esac
done

# A suite that runs zero cases must not report success. If python3 is missing
# or a config stops parsing, commands() yields nothing, no case runs, and
# "0 passed, 0 failed" would otherwise exit 0 -- green having tested nothing.
#   29 unique commands x (6 folders + 1 stale-CLAUDE_PROJECT_DIR) = 203
#   + 29 broken-install + 29 outside                             =  58
#   + 2 dispatchers x 3 stdin + 15 dispatcher branch              =  21
# (v1.70.0 took pre-bash-safety out of the two wired Claude configs, 29 -> 27.
# v1.71.0 adds settings.headless.json, in core/ and installed, which wires it
# again for sessions with no classifier: 27 -> 29.)
EXPECTED=282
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
