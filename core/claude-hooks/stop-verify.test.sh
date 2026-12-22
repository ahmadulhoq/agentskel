#!/usr/bin/env bash
# Tests stop-verify across the four tool variants (v1.72.0).
#
# Two things are checked, because both failed open before:
#
#   BL-005  The deny message used to be interpolated into python source. A
#           filename holding a triple quote or a backslash broke the generated
#           program, python printed nothing, and a stop hook that emits no
#           JSON is a stop check that did not happen -- silently.
#   BL-004  Nothing noticed when a task's own CHANGELOG entry was never
#           written. The notice rides along and must NEVER block on its own:
#           a stop hook that refuses a stop the agent cannot satisfy loops.
#
# Usage: bash stop-verify.test.sh      (exit 0 = all pass)
set -uo pipefail
CDPATH=

CORE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VARIANTS=(claude cursor gemini windsurf)
TMP=$(mktemp -d)
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); }
bad() { fail=$((fail+1)); printf '  FAIL  %s\n' "$1"; }

# Three contracts, not two. cursor and gemini answer with JSON; claude with an
# exit code; windsurf's post_cascade_response is a POST event, which Windsurf
# documents as unable to block -- it exits 0 and warns on stderr, so expecting
# a 2 there would be testing a promise the tool never made.
json_tool()  { case $1 in cursor|gemini) return 0 ;; *) return 1 ;; esac; }
can_block()  { case $1 in windsurf) return 1 ;; *) return 0 ;; esac; }

g() { git -C "$1" "${@:2}" >/dev/null 2>&1; }

make_project() { # dir
    local p=$1
    mkdir -p "$p"
    git init -q "$p"
    g "$p" config user.email t@t.t; g "$p" config user.name t
    printf 'a\n' > "$p/a.txt"; g "$p" add a.txt
    GIT_AUTHOR_DATE="2026-01-01T10:00:00" GIT_COMMITTER_DATE="2026-01-01T10:00:00" \
        g "$p" commit -m code
    g "$p" branch ai-memory
    g "$p" worktree add "$p/.memory" ai-memory
}

log_at() { # dir iso
    printf '# log\n%s\n' "$2" > "$1/.memory/CHANGELOG.md"
    g "$1/.memory" add CHANGELOG.md
    GIT_AUTHOR_DATE="$2" GIT_COMMITTER_DATE="$2" g "$1/.memory" commit -m "log"
}

echo "== BL-005: the deny message survives a hostile filename, in every contract"
P="$TMP/hostile"
make_project "$P"
log_at "$P" "2026-01-01T11:00:00"
# a staged file whose NAME breaks naive string building
printf 'x\n' > "$P/we\"\"\"ird\\back.txt"
g "$P" add -A
for v in "${VARIANTS[@]}"; do
    out=$(cd "$P" && printf '{}' | bash "$CORE/$v-hooks/stop-verify.sh" 2>/dev/null)
    rc=$?
    if json_tool "$v"; then
        verdict=$(python3 -I -c '
import json, sys
try:
    d = json.loads(sys.argv[1])
except Exception:
    print("BAD"); raise SystemExit
print(d.get("permission") or d.get("decision") or "BAD")' "$out")
        [ "$verdict" = deny ] && ok || bad "$v: dirty tree gave '$verdict' (stdout: ${out:0:60})"
    elif can_block "$v"; then
        [ "$rc" = 2 ] && ok || bad "$v: dirty tree exited $rc, expected 2"
    else
        err=$(cd "$P" && printf '{}' | bash "$CORE/$v-hooks/stop-verify.sh" 2>&1 >/dev/null)
        [ -n "$err" ] && ok || bad "$v: dirty tree said nothing (post-event: stderr is all it has)"
    fi
done

echo "== BL-004: a stale CHANGELOG is noticed, and never blocks on its own"
C="$TMP/clean"
make_project "$C"
log_at "$C" "2026-01-01T11:00:00"
# Sets NOTICE and RC. Not called in $( ) -- a subshell would swallow RC, which
# is the half of this that matters.
NOTICE=""; RC=0
notice_seen() { # dir variant
    local out
    out=$(cd "$1" && printf '{}' | bash "$CORE/$2-hooks/stop-verify.sh" 2>&1); RC=$?
    case "$out" in *"newer than the newest"*) NOTICE=yes ;; *) NOTICE=no ;; esac
}
for v in "${VARIANTS[@]}"; do
    notice_seen "$C" "$v"
    [ "$NOTICE" = no ] && ok || bad "$v: notice fired while the log was current"
    [ "$RC" = 0 ] && ok || bad "$v: clean tree + current log exited $RC, expected 0"
done
# code lands, the log does not follow
printf 'b\n' > "$C/b.txt"; g "$C" add b.txt
GIT_AUTHOR_DATE="2026-01-01T12:00:00" GIT_COMMITTER_DATE="2026-01-01T12:00:00" \
    g "$C" commit -m "more code"
for v in "${VARIANTS[@]}"; do
    notice_seen "$C" "$v"
    [ "$NOTICE" = yes ] && ok || bad "$v: stale log went unnoticed"
    # the whole point: it informs, it does not refuse the stop
    [ "$RC" = 0 ] && ok || bad "$v: the notice BLOCKED (exit $RC) — it must never block alone, or stops loop"
done
# task-completion catches up
log_at "$C" "2026-01-01T13:00:00"
for v in "${VARIANTS[@]}"; do
    notice_seen "$C" "$v"
    [ "$NOTICE" = no ] && ok || bad "$v: notice still firing after the log caught up"
done

echo "== a project with no .memory/ worktree is not nagged"
N="$TMP/nomem"
mkdir -p "$N"; git init -q "$N"
g "$N" config user.email t@t.t; g "$N" config user.name t
printf 'a\n' > "$N/a.txt"; g "$N" add a.txt; g "$N" commit -m only
for v in "${VARIANTS[@]}"; do
    notice_seen "$N" "$v"
    [ "$NOTICE" = no ] && ok || bad "$v: notice fired with no .memory/ at all"
done

# BL-005: 4 variants (windsurf contributes a stderr case instead of an exit)
# BL-004: 4 variants x (current: notice+rc, stale: notice+rc, caught-up: notice)
#         = 4 x 5 = 20, of which windsurf's rc cases still apply (it exits 0)
# no-memory: 4
# 4 + 20 + 4 = 28
EXPECTED=28
echo
echo "${VARIANTS[*]}: $pass passed, $fail failed"
ran=$((pass+fail))
if [ "$ran" -ne "$EXPECTED" ]; then
    echo "ERROR: ran $ran cases, expected $EXPECTED -- cases were skipped or added"
    exit 1
fi
[ "$fail" -eq 0 ]
