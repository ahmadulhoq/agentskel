# Agent Changelog: agentskel

<!-- Log every change with description and reasoning.
     Format: ## [DATE] — [Short Description]
     Include: what changed, why, files affected, any risks. -->

## 2026-12-23 — v1.72.1: cut-release prescribes an annotated tag + 95 tags backfilled

The owner asked for the backfill and the one-line fix after the v1.72.0 tagging
turned up the inconsistency.

Backfill: 99 annotated tags, dated to their own release commit and marked
"Backfilled" in the tag message. 95 came from walking `main`'s first-parent line
and recording where `VERSION` changed — v1.72.0 landed on 5263a9d by that
method, matching the tag already pushed by hand, which is what made the method
trustworthy.

That method alone would have missed four. v1.48.0, v1.49.0, v1.55.1 and v1.65.1
shipped bundled inside a merge that also carried a later bump, so they were
never `main`'s first-parent state, yet each has its own CHANGELOG entry as a
release. They are tagged on the merged-branch commit where `VERSION` held that
value, and their tag messages say so. v1.65.1 needed a judgement call: five
commits carry that `VERSION`, but four are labelled v1.66.0 in their subjects —
the bump to 1.66.0 came late — so the tag sits on the first, 82af723.

Verification: every tag's commit was read back and its `VERSION` file compared
to the tag name, 99/99; and the set of values `VERSION` ever held anywhere in
history now equals the set of tags, so nothing is left untagged.

Fix: `cut-release` Step 6 now says `git tag -a`. Source + `.agents/` mirror, so
validator check 14 stays green.

Not done: nothing. BL-016 remains the only open backlog item, still deferred.

affected: cut-release

## 2026-12-23 — Release tags: v1.72.0 tagged, the first tag this repo has had

agentskel ships a `cut-release` workflow telling downstream projects to tag the
merge commit (`.agents/workflows/cut-release.md`, step 202), but the repo had
never tagged itself: `git ls-remote --tags origin` was empty for every release
through v1.72.0. Nothing was broken by it — version tracking runs off VERSION +
CHANGELOG, which is what `check-skeleton` and `sync-skeleton` read — but
`git describe --tags` failed here, that same workflow's "changes since the last
release tag" step could not run in this repo, and downstream projects had no tag
to pin to.

Done: annotated tag `v1.72.0` on 5263a9d (the PR #66 merge commit), pushed to
origin. Annotated rather than the lightweight tag the workflow's example shows,
so `git describe` finds it with or without `--tags`.

Not done: v1.0 through v1.71.0 remain untagged. Backfill is possible — each
release's merge commit is identifiable from this CHANGELOG — but it was not
asked for, and backdated tags on old commits buy little.

Files changed: none. External side effect only (one tag ref on origin).

## 2026-12-22 — v1.72.0: backlog sweep, seven guard defects + three accepted limits

The owner asked for the whole backlog. Triaged first: five of eleven items
existed only to make the blocklist exhaustive, which matters far less now that
Claude Code does not wire it; BL-016 is a release of its own. Agreed scope was
seven fixes + three closes, BL-016 deferred.

Fixed:
- BL-005 cursor/gemini stop-verify built deny JSON by interpolating $WARNINGS
  into python source; a filename with a triple quote or backslash produced NO
  json, i.e. no stop check, silently. Now passed via the environment.
- BL-012 the four wrappers treated every engine exit but 2 as allow, so a
  killed engine or missing python3 let commands through. Now anything but 0/2
  blocks and names the status.
- BL-011 the guard's own files were editable. pre-edit-check denies Edit/Write
  to hook scripts and hook configs (not cursor — afterFileEdit is too late);
  the engine blocks truncate/chmod-off/mv/rm. `chmod +x` and `cp` stay allowed
  because that is how installs work, so `cp /dev/null <hook>` still gets
  through — documented as a speed bump, not a wall.
- BL-021 `git -C <dir> commit` and friends skipped every structural check. The
  gate now uses pre-bash-safety's own GIT_CMD prefix.
- BL-019 the strict fallback matched `rm` anywhere, blocking `echo clean
  restore confirmed`. All five fallback patterns are word-bounded now.
- BL-004 stop-verify notices when the newest project commit is newer than the
  newest CHANGELOG commit. A notice, never a block — a blocking stop the agent
  cannot satisfy loops.
- BL-018 the Cursor PLUGIN's hook ran ./hooks/session-start. Now accepts
  ${CURSOR_PLUGIN_ROOT} or ${CLAUDE_PLUGIN_ROOT}, falls back rather than
  failing. Not verified against a live Cursor — variable names from the plugin
  reference and forum reports.

Closed as decisions: BL-013 (run-time values stay a documented limit),
BL-022 (nested repo judged by the outer project — strictly more checking than
the pre-v1.69.1 127), BL-024 (ASK path kept; v1.71.0 pinned its reachability).

Two new suites wired into CI: pre-edit-check.test.sh (54) and
stop-verify.test.sh (28). The latter immediately caught the BL-004 patch
landing below `exit 0` in the windsurf variant.

affected: setup-skeleton, sync-skeleton

## 2026-12-05 — v1.71.0: headless re-wire + the ASK path gets a caller (PR #65)

Closes BL-023 and BL-024, both opened by v1.70.0's own review.

BL-023: v1.70.0's deferral was unconditional, but auto mode is the starting
mode for INTERACTIVE sessions only -- off by default for `claude -p` and the
Agent SDK, where hooks still run. A headless run had neither guard. New
core/claude-hooks/settings.headless.json wires pre-bash-safety and nothing
else; its finder command is generated from an existing entry so it cannot
drift. Verified functionally (blocks a force push from a subfolder).

BL-024: the merged-branch ASK path became unreachable when the Claude hook was
unwired -- live code with no caller, documented as a feature. Reachable again
through this file and any deliberate re-wire; but NOT headless, where there is
nobody to answer a prompt, so the file sets AGENTSKEL_NO_ASK=1. AUTONOMY-MODES
now says exactly where it is and is not reachable.

Check 13 requires the headless template to exist, wire the hook, and match its
installed copy (mutation-tested). settings*.json joined the config glob, so its
finder gets the same path-agreement checks; suite 261 -> 279.

setup-skeleton installs it; sync-skeleton Step 5q carries it downstream.

affected: setup-skeleton, sync-skeleton

## 2026-12-04 — v1.70.0: Claude Code defers to auto mode (PR #64)

The owner's answer to the design review: if Claude Code's auto mode stops the
prompts, the extra measures are not needed. It does, and they are not -- for
Claude Code.

Decisive fact: allow rules resolve BEFORE the classifier. Auto mode sets aside
only rules broad enough to grant arbitrary code execution; narrow ones stay in
effect. So the broad `Bash(git push *)`-style entries were not redundant, they
were hiding those commands from a guard that would have blocked them, and the
hook was patching a hole the config opened.

Changed, Claude Code only: pre-bash-safety.sh unwired from
core/claude-hooks/settings.json and .claude/settings.json (files stay on disk);
9 broad allow patterns replaced with narrow ones. Everyday commands still
resolve immediately and never prompt.

Unchanged: Gemini, Cursor, Windsurf, Codex keep the blocklist -- no classifier
there. The engine, helpers and both suites are byte-identical; no rule changed.
The other 4 Claude hooks stay (narrow, rare, not the friction).

Trade-off accepted knowingly: under Claude Code the hard refusals are gone --
the classifier asks where agentskel refused, and the user can approve.

sync-skeleton Step 5p carries it downstream, warning that narrowing the allow
rules is the half that is easy to skip. Downstream reality: HelpDesk-Web and
Bitsmedia-Blueprint are Claude-only; Muslim-Pro-Android also has .gemini/ and
keeps the blocklist there.

261/261, 169/169, 81/81, 13/13, 659 ok across 14 checks.

affected: setup-skeleton, sync-skeleton

## 2026-12-04 — PR #62 merged; design review of Autopilot Mode opened (PR #63)

v1.69.1 merged: BL-015 closed, main green (662 ok / 14 checks, 279/279,
1413/1413, 169/169, 81/81, 13/13). Local branch deleted; the remote one
survives because auto-delete-on-merge is off in repo settings (BL-003).

The owner then asked why a request for "fewer permission prompts on trivial
commands" turned into six months of hook work. Written up in
docs/AUTOPILOT-DESIGN-REVIEW.md (PR #63), with numbers rather than an opinion:

- the prompts are stopped by 39 lines of permissions.allow, not by the hook
- the hook is 6,248 lines, and exists because those allow patterns were written
  BROAD, so a blocklist had to subtract the dangerous subset back out
- of 14 destructive commands probed against the live config, 9 are
  auto-approved by a broad pattern and then blocked by the hook, 4 would have
  prompted anyway, and 1 (amending the last commit) is auto-approved and not
  blocked at all
- recommendation A: narrow the allowlist so those 9 are never admitted, leaving
  a short hard-block list that needs no shell parser

No decision recorded -- the doc is for the owner. Doc-only, outside
core/roles/scripts/.agents, so no VERSION bump (precedent: PR #58).

## 2026-12-04 — v1.69.1 fourth review pass: CDPATH, a check matching nothing, six inverted doc lines

Third `/code-review` on PR #62: 11 findings, all verified.

**CDPATH corrupted the dispatcher.** `$(cd "$(dirname ...)" && pwd)` breaks
whenever CDPATH is set: the finder invokes `run` by a relative path, `cd`
consults CDPATH for it, and a CDPATH `cd` ECHOES its chosen directory — so
DIR became two lines and every hook looked missing. Now
`${BASH_SOURCE[0]%/*}`. The same hazard was in all five suites: `CDPATH=.`
made the path-resolution suite skip 258 of 279 cases, caught only by its own
case count. All now neutralise CDPATH. No other shipped hook was affected.

**The dispatcher's deny was a fail-open for 2 of 5 tools.** The same `run` is
installed everywhere but spoke only Claude's exit-code contract; under Cursor
and Gemini a bare exit 2 is a hook ERROR, not a deny. It now warns and allows
in the contract of whichever tool it sits in, read off its own path — which
also closes BL-020 and removes the last brick risk.

**Check 13's third path was never checked.** HOOK_MSG_RE matched 0 of 29
shipped commands, so "the three paths agree" was a claim about two — in the
check written to stop exactly that drift. Fixed, mutation-tested three ways.

**A skip became a bypass:** the CWD_BRANCH arm added yesterday let
`cd <project> && git commit` from inside .memory/ skip every skeleton check.
Now consulted only when the command names no other directory.

**Six doc lines said the opposite of shipped behaviour** — setup-skeleton and
sync-skeleton still described the fail-closed shape, the dangerous way round:
an operator who skips the dispatcher sees commands working and concludes the
install is fine. And sync-skeleton's generic refresh table never listed `run`,
so no routine sync would ever update or repair the dispatcher.

Two pre-existing gaps logged rather than fixed: BL-021 (`git -C <dir> commit`
never reaches the structural checks) and BL-022 (hooks bind to the outer
project from inside a nested repo).

279/279, 169/169, 81/81, 13/13, 662 ok across 14 checks, every suite also run
under CDPATH and a stale CLAUDE_PROJECT_DIR. 24 mutation tests.

affected: setup-skeleton, sync-skeleton

## 2026-12-04 — v1.69.1 third review pass: the guard did not guard, and failing closed bricked a session

A second `/code-review` on PR #62 returned 13 findings. All were verified
before acting; two were mutation-proven by the reviewer and reproduced
here exactly.

**The guard added yesterday had two holes.** validate.py check 13 read
only `roles/dev/workflows/setup-skeleton.md` — but `.agents/workflows/`
is the copy agents execute, and nothing in the validator compared the
two at all; the self-sync rule lived only in a checklist. Deleting the
Codex dispatcher copy from `.agents/` alone left everything green. And
check 13 matched only the FIRST `.<tool>/hooks/run` in a command, so a
config whose `exec` named another tool's dispatcher passed all three
suites. Both fixed; new **check 14** holds all 61 `.agents/` files
byte-identical to their sources.

**Failing closed bricked this session.** The not-found branch denied —
which also denies the `cd` that would leave the folder, with no way out
from inside the session. Hit by accident: a scratch directory with an
`.agents/` subfolder looked like a project with a missing dispatcher,
and every command from it was refused. User decision: warn and allow.
Applied to the finder only; the dispatcher's own missing-hook branch
still denies for guards (BL-020), flagged rather than silently extended.

**Two suites were passing vacuously.** pre-commit-check.test.sh matched
hooks by `endswith`, which stopped matching when the command grew a
tail: the trigger section crashed, empty output read as "no problems",
and the suite reported 145/145 with that section doing nothing. Its
memory-skip cases asserted nothing either — the ai-memory skip guards
the skeleton-only checks, which need a .memory/CONFIG.md fixture none of
them set up. Both now fail when the behaviour is removed.

**pre-commit-check lost track of memory commits** (all 4 variants):
because the hook now runs at the project root, a bare `git commit` from
inside .memory/ was judged against the project repo. Fixed by reading
the session's own folder from stdin, plus accepting an absolute
`cd /path/.memory`.

18 mutation tests across the new guards. 277/277, 165/165, 81/81,
13/13, 668 ok / 0 fail across 14 checks.

affected: setup-skeleton, sync-skeleton

## 2026-12-04 — v1.69.1 second review pass: the dispatcher was wired everywhere but installed in two places

Review of the v1.69.1 work (below) found a regression it had
introduced, plus a set of smaller defects. Scope approved by the
user before any edit.

**The blocker.** All five tool templates were rewritten to invoke
`.<tool>/hooks/run`, but `setup-skeleton` was taught to copy that
dispatcher only in its Claude and Gemini sections. A fresh install
with cursor, windsurf or codex in Supported Tools therefore had no
dispatcher at all: every hook entry walked to `/` and exited 2 —
every shell command and every edit blocked with an empty message —
while stop-verify exited 0 and was silently dead. Reproduced by
following the documented install verbatim, then re-proved fixed.

This is the pre-v1.68.0 bug ("the settings template wired a script
setup never copied") reintroduced in the same file that warns about
it. No test suite could have caught either occurrence, because each
suite copies the dispatcher in itself and so can never see what
setup-skeleton does or does not install. Hence the structural fix:

**validate.py check 13 — hook install coverage (new).** Every file a
shipped hook config references must be copied by the matching
setup-skeleton section, and the dispatcher must be chmod'd by name
(the `*.sh` globs never match `run`, and the finder's `-x` test
treats a non-executable dispatcher as a missing one). It also holds
agentskel's own `.claude/hooks/` and `.claude/settings.json` to the
templates. Mutation-tested four ways. The first draft keyed on the
substring "run" and passed while the bug was present — matching is
now on copy instructions and real paths.

**Two correctness fixes.** A finder that reached `/` exited 2 with
nothing on stderr, so Claude Code blocked the command and reported
no cause — an unexplained failure that invites a retry loop. Every
entry now says which dispatcher it looked for and from where. And
`pre-edit-check.sh` is advisory (it only ever exits 0 itself), so
wiring its absence to exit 2 made a missing advisory hook block
every Edit and Write; it now exits 0, the second exception beside
stop-verify.sh.

**Suite 208 -> 224.** Three gaps: every case ran with stdin from
/dev/null although every hook reads JSON on stdin; the dispatcher's
own missing-hook branch had no coverage, so flipping its exit arms
left the suite green; and both dispatcher copies write to the same
path in turn, so the new stdin cases silently tested whichever
config ran last — caught when the stdin mutation came back green and
fixed by testing both by name. Mutation-tested four ways.

**sync-skeleton.** 5k and 5n rewrite every hook command but the
dispatcher is installed in 5o, so an interrupted sync left a project
where nothing is allowed — both now say to do 5o item 1 first. 5m's
cross-reference contradicted the step it pointed at. 5o item 4
offered the suite as a project check; it exits 1 outside the
skeleton and tests templates, so it now says so and gives a
dispatcher-present check instead. Every finder snippet in both
workflows is generated from the shipped configs; all 12 verified
byte-identical.

Folded into the unreleased v1.69.1 — PR #62 has not merged, so no
new version. Six commits.

Verification: 224/224 (and 224/224 with CLAUDE_PROJECT_DIR set),
1,413/1,413, 81/81, 145/145, 13/13, validate.py 543 ok / 0 fail
across 13 checks, plus 8 mutation tests.

affected: setup-skeleton, sync-skeleton

## 2026-12-02 — v1.69.1: BL-015 hooks were skipped outside the repo root

A tool runs its hook command from the session's current folder, not
the project root. Every hook command the skeleton had ever shipped
was a bare relative path (`.claude/hooks/pre-bash-safety.sh`), so
from a subfolder — or from the `.memory/` worktree — the shell could
not find the hook. Exit 127 is not a blocking status, so the command
ran unchecked, silently. Reproduced before fixing: repo root answers
2, `.memory/` and `scripts/` answer 127. Upstream MCU-Watchlist
(PR #191, TD-024) measured 479 of 3,584 replayed commands skipped.

Independent of which hook version a project ran — including v1.69.0,
merged the same morning, whose stronger engine a session could walk
past simply by being one folder deep.

**Fix (reworked after code review).** The first attempt resolved
the script PATH only. Review caught that this made hooks RUN
against the wrong repository — a regression, since before they had
exited 127 and done nothing. Verified: with one uncommitted file in
`.memory/`, from the repo root stop-verify correctly says
"uncommitted .memory/ changes"; from `.memory/` it calls the same
file "uncommitted project file changes". Its RESUME.md filter
applies only to the other check, and RESUME.md changes in nearly
every task, so from `.memory/` it would have blocked every stop.
`[ -d .memory ]` is false from any subfolder, so the memory check
silently passed, and pre-commit-check saw the branch as ai-memory
and skipped its checks.

All 31 entries now walk up to the project root with shell builtins,
`cd` there, and hand the hook NAME to a dispatcher
(`core/claude-hooks/run`, installed into each tool's hook folder):

    d=$PWD; while [ ! -x "$d/.claude/hooks/run" ]; do
      [ "$d" = / ] && exit 2; d=${d%/*}; d=${d:-/}; done
    cd "$d" && exec .claude/hooks/run pre-bash-safety.sh

Not git rev-parse: inside a submodule or vendored clone it resolves
to THAT repo, so the hook is not found and the command runs
unchecked (reproduced), and it answers nothing under safe.directory
or on git older than --path-format. Not CLAUDE_PROJECT_DIR: only
Claude Code sets it, and a value inherited by another tool silently
redirects the lookup. No forks, where the earlier shape cost two
subprocesses per command. Not found now BLOCKS rather than failing
open — except the Stop hook (exit 0), since a guard that cannot be
found must not strand the session.

**New suite `hook-path-resolution.test.sh` (208 cases, in CI).**
Neither existing suite could see this: both invoke the hook by a
path they build themselves, so neither exercises the string the
config carries. It asserts BOTH halves — found (never 127) and run
at the project root — across every config from six folders incl.
the worktree and a nested repo, plus a stale CLAUDE_PROJECT_DIR and
an outside-any-project fail-closed case. It asserts its own case
count, so a missing python3 cannot yield a green run that tested
nothing, and derives the config list instead of hard-coding it.
Under CLAUDE_PROJECT_DIR the first version scored 3/93 — it only
ever exercised the fallback, never the production branch.

**sync-skeleton Step 5o.** Guard inverted: must NOT be skipped for
v1.69.0 projects, they are the affected population. Spells out the
JSON escaping, since a malformed config means no hooks at all —
failing open in the way the step exists to fix.

**Left out on purpose:** BL-012 (`onFailure: block`). This closes
one cause of "cannot start", not the class, and BL-012 carries its
own trade-off that deserves its own decision.

affected: sync-skeleton

## 2026-11-21 — v1.69.0 (same PR #61): BL-014; MCU TD-024 hooks looked at

User: "do 014 in this pr, then look at the 2 other hooks". BL-014: git branch -f,
checkout -B, switch -C/--force-create follow the -M/-C repo-state rule
(branch_reset_overwrites + option_value; CREATES became a count so checkout -B
doesn't flag itself). 27 cases, tests first (6c4331d, 3777efc); 2 older
`git branch -f main origin/main` cases moved into $R (cwd-dependent). First
version crashed the reader on every `switch -c` (names discarded by `_`) — the
hook's fallback turned that into blocks, caught by the BL-014 block run.
Suite 1,413/1,413 macOS; CI green on 3777efc.

MCU PR #191 (TD-024, merged 2026-11-16): hooks named by a relative path in
settings.json are not found from any folder but the repo root (exit 127), and
Claude Code then runs the command UNCHECKED. MCU: 479 of 3,584 commands. Verified
here: the same `echo` naming a hard reset is blocked from the repo root and
allowed from .memory/. agentskel's template (core/claude-hooks/settings.json)
and the gemini/cursor/windsurf/codex configs all use relative paths. Filed
BL-015 (P0) and BL-016 (port TD-024's stop-verify / pre-memory-push). Plan
presented; not implemented.

## 2026-11-20 — v1.69.0 (same PR #61): self-review of the MCU merge

User asked for a review before merge. The `code-review` skill (forked) died at
once with the same API safeguards error as the reviewer agents; not reworded.
Self-review (author, not independent) of the hook's new code and the reader's
ported parts found 3 gaps, fixed tests-first (commits 8d21aa1 tests, 728d401 fix):
(1) REGRESSION — stored repo-config aliases called bare (`git wipe` =
reset --hard / `!rm -rf` / stash drop) were allowed: MCU's no-option shortcut
in check_command skips the alias; PR #61 blocked them but had NO test, so the
merge lost it silently. Now a stored-alias fixture repo in the suite.
(2) `git checkout -p <path>` allowed although docs said blocked (only --patch
was). (3) floor-only: `git push origin -- +main` passed (the +refspec rule read
the push cut at `--`; refspecs follow `--`). Suite 1,386/1,386 macOS; CI on
728d401. Also noted: MCU main has 8 new TD-024 commits on pre-memory-push.sh /
stop-verify.sh (not the safety hook) — a separate upstream candidate.
affected: none (hook files only)

## 2026-11-18 — v1.69.0 (same PR #61): MCU-Watchlist #167 + #179 merged in

Brief: port MCU's per-command rewrite (#167; later #179) into core/claude-hooks
so MCU can drop its Intentional Deviation. Found that PR #61 (unmerged) was a
parallel rewrite from the same base: MCU's 1,038 cases failed 170 on PR #61's
hook, PR #61's 668 failed 112 on MCU's. User decisions (2026-11-17): land in
PR #61; principle "block destructive, allow others"; --ours/--theirs <path>
blocked; branch -M/-C only when the target exists/can't be checked; variable-
built push options overridable (as MCU); #179 variable fill-in adopted; floor
exception (unrelated -rf letters) accepted; nested/quoted delete after an
asked one blocked (stricter than MCU).

How: three-way merge of the suites from the common ancestor (MCU 32a8c635 =
77d074b), red 174/1,340 on the PR #61 hook. Reader = MCU #179's, with
agentskel's rules ported (gh, find/fd, names, {a..b}, zsh, \r, backticks,
re$()set/dr$()op, restore/reflog/submodule, aliases incl. repo config and !
args, top-level-only deletes). Hook: MCU protocol (ASK-DELETE exact count,
CRASH GIT/RM), #179's RM_SCOPE_AWK + RM_FLAGS_AWK with NEUTRAL_AWK replaced by
FLOOR_PY rmseg (linear), git floor cut at `--`, merged-delete parser strips
comments only at word start (shlex commenters would cut `a#b`).

Found: MCU main's NEUTRAL_AWK is quadratic — 691 s at 160k hyphens after a
hard reset = past the 600 s hook timeout = command runs. Not ported.

Differential: 11,599 cmds × (v1.68.1, PR #61 hook+floor, merged hook+floor).
Floor alone vs PR #61 floor: exactly #179's 12 intended fixes + `clean -n --
-f` + `push origin main -- -f` (the brief's prediction). It found 4 gaps,
fixed tests-first: floor let the override through `push -f --prune`; delete
in backticks + comment slipped the merged-delete parser; rm in ( )/$( )/``
($x-rf read as a name, floor only found rm after space/;&|); `$x--mirror`
must stay overridable. Found a pre-existing gap: `git branch -f <existing>`,
`checkout -B`, `switch -C` (BL-014, owner to decide).

Reviewers: both adversarial subagents died at once with an API safeguards
error; not reworded. Review open in the PR. Docker daemon stopped mid-session;
final bash 5.2 run left to CI. Orphaned test processes from killed background
tasks (MCU hook stuck in its quadratic awk for 26 h) had to be killed by pid:
TaskStop kills the parent shell, not the hook's children.

Files: core/claude-hooks/{pre-bash-safety.sh, pre-bash-commands.py,
pre-bash-safety.test.sh}, .claude/hooks copies, CHANGELOG.md,
docs/AUTONOMY-MODES.md, roles/dev/workflows/sync-skeleton.md (+.agents).
affected: sync-skeleton

## 2026-11-07 — v1.69.0 (same PR #61): every rule per command (BL-007..010), differential, adversarial review round

User: "fix the filed ones now" — same PR/version, add the obvious new forms
(push --mirror/--prune, switch -f/--discard-changes), GraphQL inline query
OK / mutation, file, --input blocked. Reader now decides every git / find /
gh rule; regexes stay as a floor bounded to one command (`[^;&|]*`) on a
python-built copy (quote separators neutralised, redirection `&`, intra-word
hyphens). Tests first throughout.

Differential (old cf5b1c9 vs new, suite + generated variants): first run
found one FP I introduced (GraphQL `$` check too broad: `-F o="$OWNER"`).
Self-review found a real bypass (`gh api -iX DELETE`: pflag bundles) and a
regression (`git push origin :` read as delete). Then two independent
reviewer subagents: 155 new cases; the committed hook allowed 123 destructive
commands, blocked 2 harmless, took 61 s on 80k hyphens (hook past timeout =
fail open). Fixed: reader fidelity (braces seq, backticks, heredocs, \r,
(( )), zsh), name matching (case — APFS — glob, =cmd, git-reset, empty
expansions), git aliases + dangerous config + plumbing, checkout one-path,
find/fd removers, gh delete subcommands + api bundles/method fail-closed,
override refuses code-running commands, delete verdict repo-changing words +
pushurl, linear floors (MCU's awk floor was quadratic too).

Re-probe of every reviewer script on the fixed hook: one more gap —
`gh label delete` I had classed as local-only (it strips the label from every
issue); now blocked. Rest = accepted run-time class + hook self-protection +
timeout fail-open → BL-011..013 (design decisions for the user).
Deliberate relaxation vs MCU: `git restore --staged` alone is allowed (index
only, same as `git reset <file>`); flagged in the PR for the user.

Final: rules 668/668, wrappers 81/81 on bash 5.2 + macOS 3.2; MCU's
unmodified suite 387/387 on both; differential 4,571 commands, 91
old-block→new-allow all FPs, no timeouts; validate.py 499/0.

affected: sync-skeleton

## 2026-11-05 — v1.69.0: pre-bash-safety upstreamed from MCU-Watchlist, every tool, gaps closed

Brief from a downstream session. Ported MCU-Watchlist's hook + two helpers
verbatim (PRs #164/#165; 387-case suite from five adversarial reviews), with
three maintainer decisions: port to ALL tools (one engine + thin wrappers;
merged-delete ask becomes block outside Claude via AGENTSKEL_NO_ASK), add an
override guard (core-behavior rule in 14 files + validator fingerprint +
block message), and fix the regex-level gaps now (path-qualified git, any
global git option, +refspec force push; 19 fail-open cases).

Found while porting: macOS awk crashes on a non-breaking space in a UTF-8
locale (MCU's own hook: 386/387 on macOS) — floor blocked by accident,
split-flag rule failed OPEN. Fixed with LC_ALL=C. Also: my first GIT_CMD
let any option swallow the subcommand as its value (`git --no-pager log
--grep restore` blocked) — restricted to git's value-taking globals before
commit. Test harness: relative hook path broke the cd-ing cases (31 false
failures) — resolved to absolute.

Install/sync: setup 5b3, sync table, new Step 5n (suites against INSTALLED
hooks), BL-006 fixed in 5k/5l. Rules 421/421, wrappers 81/81 on bash 5.2 +
macOS 3.2; MCU's unmodified suite 387/387 against the skeleton hook.

## 2026-11-02 — v1.68.1: validator check 12 red on main right after merging v1.68.0

My v1.68.0 check-12 change was tested on the open branch only. Post-merge,
`git log -1 -- VERSION` (full history) found the bump commit inside the
merged branch, so that PR's review commits looked unreleased and main's CI
failed. Fix: `git log --first-parent -m -- VERSION` (the merge commit), plus
an uncommitted VERSION bump counts as a pending release. Verified in five
states incl. a throwaway clone simulating the open branch. No downstream
migration (validate.py is skeleton-only).
PR review then found my first draft missed a branch that merged main after
an unbumped core edit (merge looked like a bump on first-parent). Fixed by
judging branches from their merge-base. New scripts/validate.test.sh (13
repo states; v1.68.0 fails 4, first draft fails 1). CI now runs all three
behavioural suites on bash 5.2, not only the static validator.

## 2026-11-01 — v1.68.0: Commit hook repairs + merged remote branch deletes ask instead of block

Two user requests in one release, 5 logical commits (test-first).

1. **Pre-commit 1024-char description check never worked** (brief from a
   downstream session; reference fix MCU-Watchlist PR #159 / TD-011). Seven
   faults: bash 5.2 runtime crash (pipeline + heredoc + redirect + `||`
   inside `$(...)`), blind stdin, folded `>` unmeasured, on-disk instead of
   staged content, wrong checkout, narrow `Bash(git commit*)` trigger, and a
   skip that fired in every main checkout. Shared
   `core/claude-hooks/check-skill-descriptions.py` now serves all four tool
   variants; triggers widened; new 4-variant suite (old hooks: 80/136 fail;
   new: 145/145 on bash 5.2 in docker and macOS bash 3.2; MCU-Watchlist's
   25-case suite unmodified: 25/25). **Maintainer decisions:** remove the
   CHANGELOG/TIME_LOG commit gate (never ran; enabled it would refuse the
   first commit of every task); add the check to Cursor + Windsurf too.
   Beyond #159: python3 exits 2 when it can't open the script, which the
   hook read as "block" — fail-open now requires the checker's own verdict.
   This fix affects MCU-Watchlist too (its hook has the same bug).

2. **pre-bash-safety: merged remote branch deletes → "ask"** (Claude Code's
   own approval prompt, which an agent cannot answer) when every tip, per
   `git ls-remote`, is in the remote default branch. Everything else stays
   blocked; verdict runs after all block rules. Found: `-d` short form was
   ALLOWED with no prompt; setup-skeleton never installed pre-bash-safety.sh
   (fresh installs since v1.66.1 had a dangling hook). 63/63.
   Self-review (commit 6) caught a regression in my own `-d` rule — plain
   pushes chained with `date -d` were blocked — plus quoted-flag bypass,
   pinned test counts in Step 5l, and an unanchored README version regex
   in the newly-live skeleton VERSION check.
   CI then failed check 12 on the review commit (any skeleton change after
   the bump commit counted as unreleased); check 12 now passes branches that
   carry their own bump and diffs the working tree (closes a local false pass).

sync-skeleton Step 5m delivers both downstream, including to projects that
carry the MCU-Watchlist local fix. 499 ok / 0 fail.

## 2026-09-22 — v1.67.1: Retroactive release for PR #56 + downstream delivery + validator gate

PR #56 closed real destructive-command gaps in pre-bash-safety.sh
and merged to main having run none of the release protocol: no
VERSION bump, no changelog entry, no version markers, no downstream
migration step. The skeleton checklist is explicit that every
skeleton file change requires a version bump, no exceptions.

**The hook fix, now versioned.** v1.67.0 paired a broad
permissions.allow with pre-bash-safety.sh. The hook blocked
everything it claimed to, but the allowlist granted commands the
hook never inspected — auto-approved, no prompt, no block:
`gh api -X DELETE /repos/:owner/:repo` (deletes the repository),
branch-protection removal, `git push origin :main` / `--delete`,
`git checkout -f`, `git stash drop`/`clear`, `find . -delete` /
`-exec rm`. Also fixed: `git -C <path> <cmd>` evaded every git rule,
and the rm rule matched only bundled flags so `rm -r -f` walked
through. 39-case test suite, all passing.

**sync-skeleton Step 5l (new).** PR #56 claimed repos would pick the
fix up on their next sync. They would not have. Step 5k, the only
step installing this hook, opens with "Skip if already on v1.66.1+"
— so every project at v1.66.1/v1.67.0 skipped it and kept the
wide-open allowlist. Those are precisely the affected projects,
since the vulnerable config shipped in v1.66.1. Step 5l inverts the
guard, and requires running the test suite rather than eyeballing a
diff.

**New validator check `no unreleased skeleton changes`.** Root cause.
The existing version checks are self-referential — `version
consistency` compares the five markers to each other, `changelog has
current version entry` asserts the CHANGELOG mentions whatever
VERSION says. Neither can express "files changed, version didn't":
498 ok / 0 fail on a repo carrying an unversioned hook fix. The new
check diffs core/, roles/, scripts/, .agents/ between HEAD and the
commit that last touched VERSION. Shallow clones FAIL rather than
pass on an empty diff; CI's actions/checkout was at default depth 1,
which would have made the check a silent no-op, so validate.yml now
sets fetch-depth: 0.

**Changelog hygiene (pre-existing).** v1.66.1 sat above v1.67.0 in
CHANGELOG.md; the entry headed v1.65.0 — 2026-06-10 was actually the
v1.65.1 rename of 2026-06-16, giving two v1.65.0 headings. Both
fixed, no content removed.

**Known gap, not fixed:** `Bash(echo *)` still permits
`echo "" > file` truncation via shell redirection.

Files: roles/dev/workflows/sync-skeleton.md + .agents/ copy,
scripts/validate.py, .github/workflows/validate.yml, CHANGELOG.md,
5 version markers, .memory/ (CONFIG, CHANGELOG, TIME_LOG, RESUME,
LESSONS).

affected: sync-skeleton

## 2026-08-05 — v1.67.0: Two new dev-role skills (database-migration + data-model-mapping)

Backfilled 2026-09-22 — this release shipped (PR #55) without a
memory-side CHANGELOG or TIME_LOG entry. External contribution by
Farooq Ahmad (farooqbitsmedia).

**database-migration (new).** Advisory dev-role skill for safe
schema migrations across any tool (Alembic, Rails, Prisma, Room,
Core Data, Flyway, Liquibase, raw SQL). Requires locating the
project's existing migration convention first, tested reversibility
(up/down), zero-downtime sequencing (additive first — never
rename/drop a column in the migration that introduces its
replacement), an explicit-confirmation gate on destructive
operations, backfill-before-NOT NULL ordering, and a hard rule
against editing an already-applied migration.

**data-model-mapping (new).** Targets a recurring silent-drop
failure: a field added to one side of a mapping (model, DTO,
DB/ORM entity, cross-platform counterpart) but never propagated to
the others. Requires locating every mapped side before editing a
model, propagating in the same edit, updating Blueprint
parity/domain specs for cross-platform models, tracing the field
end-to-end through serialization, and adding a round-trip test.

Review history: CHANGES_REQUESTED on missing Gemini/Cursor stubs +
plugin manifest bumps; author fixed in one iteration and renamed
v1.67.1 → v1.67.0. CI green: 497 ok, 0 fail.

affected: database-migration, data-model-mapping

## 2026-07-18 — v1.66.1: Wire Direct-Commit + Autopilot Mode enforcement (v1.66.0 shipped prose-only)

Bug fix. v1.66.0 introduced both autonomy modes as documented rules
with no procedural enforcement — flipping the flag did nothing.
Root cause: workflow procedures didn't check the flag; harness
allowlist only covered read-only Bash. User feedback surfaced
that the modes "don't work."

**Direct-Commit Mode wiring:** git-flow skill Branch Creation +
Opening a PR now check the flag up-front. If on + qualifying →
skip section, stay on default branch, surface banner. If
disqualified → refusal + continue. implement-task.md Phase 1b and
develop-feature.md Pre-Flight now route through the mode-aware
git-flow procedure.

**Autopilot Mode wiring — two layers:**
- Layer 1: expanded permissions.allow with safe write patterns
  (Edit(**), Write(**)) + safe git/gh ops (add, commit, push,
  pull, fetch, checkout, merge, stash, worktree, gh pr/issue/api).
- Layer 2: new pre-bash-safety.sh hook that blocks destructive
  patterns regardless of what allowlist accepts. Blocks --force,
  --hard, branch -D, checkout -- <file>, checkout ., clean -f,
  recursive force delete, worktree remove --force. 14 automated
  test cases verify block/allow accuracy.

**Rule scope narrowed** per user correction: Autopilot Mode is
about harness prompts for safe ops, NOT bypassing plan approval /
decisions / concerns. Wording updated in canonical + 10 inline
rule files.

**docs/AUTONOMY-MODES.md rewritten** with correct two-layer model,
what stays paused, false-positive recovery, cross-tool coverage,
session-restart requirement.

**sync-skeleton Step 5k (new):** merges expanded allowlist +
installs safety hook + wires into PreToolUse for downstream on
pre-v1.66.1. Cross-tool coverage instructions +
session-restart hint at the end.

5 logical commits dogfooding v1.65.0 commit granularity.
482 ok / 0 fail on validator.

## 2026-06-23 — v1.66.0: Autopilot Mode + Direct-Commit Mode rename (consolidated)

Originally scoped v1.65.1 PATCH (just the rename); expanded to v1.66.0
MINOR when Autopilot Mode joined the PR.

**Autopilot Mode (new).** When `Autopilot Mode | on` in CONFIG.md, after
plan approval the agent proceeds within plan scope without per-step
approval prompts. Always pauses for: significant changes (per v1.65.0
gate), destructive ops, out-of-project paths, dependency changes,
scope deviations. Persistent toggle only — no one-shot prefix.
Composable with Direct-Commit Mode (orthogonal friction axes:
mid-workflow vs end-of-workflow). `session-start` banner each session.

**Rename: Fast Execution Mode → Direct-Commit Mode.** Ambiguity fix —
"fast" could mean any speed; "direct-commit" names the actual
behavior. Renamed across CONFIG.md field, banner text, one-shot
prefix (`fast:` → `direct:`), refusal text, section headings.

**New canonical doc: docs/AUTONOMY-MODES.md.** Both modes documented
side-by-side. Boundary definitions, refusal cases, mode-combination
matrix. Linked from CONFIG.md + core-behavior. git-flow skill
condensed to summary + link.

**Default permissions.allow allowlist** ships in
core/claude-hooks/settings.json template — read-only Bash patterns
(ls, cat, grep, find, git log/status/diff/show/branch/remote)
pre-approved so harness stops prompting on near-zero-risk commands.

**session-start banner.** Step 3 reads both mode flags and surfaces
one-line banner per mode when on.

**sync-skeleton Step 5j** extended: handles rename (v1.64-65 → v1.65.1+)
+ Autopilot field add (pre-v1.66.0) + permissions.allow merge into
.claude/settings.json (preserves user-edited entries).

5 logical commits dogfooding v1.65.0 commit-granularity discipline.
482 ok / 0 fail on validator.

## 2026-06-16 — v1.65.1: Rename Fast Execution Mode → Direct-Commit Mode

"Fast" was ambiguous — could mean any kind of speed (fast model,
fast response, fast typing). The mode skips the **branch + PR
ceremony**; new name names exactly that. User feedback noted
the original name "can mean anything today."

Renamed across:
- CONFIG.md field name (`Fast Execution Mode` → `Direct-Commit Mode`)
- core-behavior.md rule bullet (both canonical sources + 10 inline
  rule files per v1.64.0 propagation discipline)
- git-flow skill: section heading `Fast Mode Bypass` → `Direct-Commit
  Mode` (dropped "Bypass" — direct-commit IS the bypass)
- Banner text: `FAST MODE ACTIVE` → `DIRECT-COMMIT MODE ACTIVE`
- One-shot prefix: `fast:` → `direct:`
- Refusal message updated

Downstream migration: sync-skeleton Step 5j renames the CONFIG
field for projects synced at v1.64.0/v1.65.0 (preserves existing
on/off value). Projects pre-v1.64.0 get the field added directly
from the template via the existing field-additions logic.

No behavior change — mode behavior identical to v1.64.0–v1.65.0,
only naming changed.

4 logical commits (one per area): rules+inline (14 files), git-flow
skill (2), CONFIG+sync-skeleton (3), validator+version+CHANGELOG (7).

482 ok / 0 fail on validator.

## 2026-06-10 — v1.65.0: Agent rigor improvements (architecture survey + commit granularity + ticket workflow rigor)

Three internal-team-feedback items bundled in one PR (4 logical
commits, dogfooding Fix 2's commit-granularity rule):

**Fix 1 — Architecture awareness.** New mandatory Architecture Survey
sub-step in develop-feature + implement-task Phase 1. Agent reads
2-3 nearest existing implementations, lists patterns to follow,
surfaces architectural concerns as `FLAG: architecture concern`
in the plan. Skip-if-trivial carve-out for typo / version / dep
pin / one-line edits. `developer` skill Design Philosophy gains
matching rule.

**Fix 2 — Commit granularity persistence.** New `## Commit
Granularity` section in git-flow skill. Default: one commit per
logical change. User instruction ("smaller commits" / "atomic" /
"per file") persists for the entire workflow, not just the next
commit. New `core-behavior.md` bullet propagated to all 10 inline
rule files (per v1.64.0 discipline). Validator REQUIRED_PHRASES
extended with `Honor user-specified commit granularity`.

**Fix 3 — JIRA ticket rigor (highest-impact).** implement-from-ticket
Phase 2 expanded from one 5-line step to 4 mandatory sub-steps:
existing-impl review (2.1), edge case enumeration (2.2),
significant-change gate (2.3 — separate confirmation required if
>30 lines of existing logic / public API / sacred touch), draft +
present (2.4 — includes 1+2 result). Tickets are not the whole
truth; the workflow now forces the agent to verify before
implementing.

482 ok / 0 fail on validator.

## 2026-06-07 — v1.64.0: Fast Execution Mode + PR-link presentation + mandatory post-merge cleanup

Three user-requested behavior rules:

1. **Fast Execution Mode** — new CONFIG.md field, off by default. When on
   (or `fast:` prefix on user request), skip branch + PR ceremony,
   commit/push directly to default branch. Plan-first + task-completion
   still apply. FAST MODE ACTIVE banner required before any commit.
   Refusal heuristics for changes to logic / .agents/ / sacred behaviors.

2. **PR-link presentation** — each PR URL on its own line in end-of-turn
   summary. No comma-separated inline lists.

3. **Mandatory post-merge cleanup** — when user confirms merge, run the
   cleanup procedure (checkout default, pull, branch -d, remote prune,
   RESUME update) BEFORE next task. Gate: don't begin next task until
   git branch -a shows only default + legit long-lived branches.

Encoded in core-behavior.md (source + claude-rules copy), git-flow skill
(Fast Mode Bypass + strengthened cleanup), CONFIG.md template +
agentskel's own .memory/CONFIG.md.

**Cross-tool propagation gap fix (folded into the same PR pre-merge).**
First pass landed the rules only in core-behavior.md (2 of 7 places).
Audit caught that the 5 other tool integrations carry inline rule files
that would have silently missed the new rules — same drift class as the
v1.61.0/v1.62.0 stub regeneration issue. Propagated the rules into all
5 inline-rule templates + their installed copies (10 files total):
core/AGENTS.md.template + AGENTS.md, core/GEMINI.md.template + GEMINI.md,
core/cursor-rule.mdc.template + .cursor/rules/agentskel.mdc,
core/windsurf-rule.md.template + .windsurf/rules/agentskel.md,
core/copilot-instructions.md.template + .github/copilot-instructions.md.
Condensed `## Git Discipline` section in the four condensed templates;
appended bullets in AGENTS.md.template's "Core Behavior" block.

**Validator hardening.** New `inline rules propagation` check in
scripts/validate.py (now 11 checks, 482 ok / 0 fail). Verifies the 3
v1.64.0 rule fingerprints (`Fast Execution Mode`, `PR URL on its own line`,
`Post-merge cleanup is mandatory`) appear in all 10 inline-rule files.
Append to REQUIRED_PHRASES when adding future rules under propagation guard.

Decision after the in-conversation audit: keep the validator as the
single protection mechanism. Considered options (skill, hook, manifest,
markers, code generation) but every alternative added maintenance cost
disproportionate to the ~3-6/year incident rate. Revisit if a second
drift occurrence shows up.

Also cleaned up 3 stale merged remote branches retroactively per the
new mandatory-cleanup rule.

## 2026-06-07 — v1.63.2: 3 silent bugs surfaced by code-review bot on downstream sync PR

Claude code-reviewer on Muslim-Pro-Android v1.63.1 sync PR
(bitsmedia/Muslim-Pro-Android#5296) found three latent bugs:

A. **Skeleton-only check regex misfires on every downstream.** Old regex
   `'Skeleton Path.*\.'` matched any dot in the value, so all downstream
   projects (`../agentskel`, `~/.agentskel/skeleton`, `./agentskel`)
   triggered the skeleton-only checks. Fixed with strict markdown table
   row match `'^\|[[:space:]]+Skeleton Path[[:space:]]+\|[[:space:]]+\.[[:space:]]+\|'`.

B. **Commit message text triggers structural skip-clauses.** Old code
   grep'd full command for `.memory`, `--amend`, `merge` — but matched
   commit message text. `git commit -m "fix .memory mount"` silently
   bypassed enforcement. Fixed: strip `-m "..."` / `-m '...'` / `--message`
   variants via sed before structural checks, then tighten patterns to
   require correct syntactic context (cd .memory, git -C .memory, --amend
   as flag, git merge as command). 10 test cases verified.

C. **create-blueprint Final Step contradicts the workflow's architecture.**
   Workflow Steps 5/6 + Notes establish "blueprint has no ai-memory branch.
   All persistent agent state lives in each project's own .memory/." But
   Final Step instructed updating RESUME/TIME_LOG/SYMBOLS/MAP — files that
   don't exist in a blueprint repo. Fixed by clarifying memory updates
   target the CALLING project's .memory/, not the blueprint's.

A+B fixed in all 4 hook scripts: claude/gemini/cursor/windsurf. C fixed
in create-blueprint workflow. Self-synced + validator 472 ok.

## 2026-06-07 — v1.63.1 self-sync follow-up: backfill missing CONFIG.md fields

After v1.63.1 shipped, ran the new Step 5 field-diff check against agentskel
itself. Found 9 missing fields in `.memory/CONFIG.md`:
- v1.49.0 additions (Atlassian section): Jira Site, Jira Project Key,
  Confluence Space Key, Confluence Specs/ADRs/Runbooks/Postmortems Parent
- v1.57.0 additions: External Platform Skills, Last External Skills Check

agentskel had skipped these field additions across two releases — exactly
the gap the new Step 5 enumeration was designed to catch. Dogfooded our
own fix, found the bug it predicted, backfilled. Fields filled with
template defaults / empty (not applicable to the skeleton itself).

## 2026-06-07 — v1.63.1: sync-skeleton doc gaps (CONFIG field enumeration + restart hint)

Two minor doc gaps from the downstream-migration audit:

1. Step 5 used to say "Apply any memory file template updates" — vague.
   Downstream agents on old skeleton versions had no way to know which
   CONFIG.md fields were added when. Now Step 5 explicitly tells the
   agent to diff the project's CONFIG.md against the template, with a
   hint list of historical field additions (Supported Tools v1.22,
   Last Skeleton Check v1.23, Atlassian section v1.49.0, External
   Platform Skills v1.57.0).

2. Step 8 (session reload) only told the agent to re-execute
   session-start. That's enough for skill/rule/workflow changes
   (most tools watch those dirs) but not for hook config changes —
   .cursor/hooks.json, .windsurf/hooks.json, .gemini/settings.json,
   .claude/settings.json, .codex/hooks.json are loaded once at
   startup and don't reload live. Step 8 now explicitly says: if
   sync touched any hook config, tell the user to restart their AI
   tool. Per-tool restart behavior documented inline.

No logic changes. Memory-only-impact PATCH.

## 2026-06-07 — v1.63.0: Cartography refresh (MAP + SYMBOLS + RESUME state)

Memory-only refresh. No workflow/code changes. v1.60-v1.62.x cross-tool work
compounded into cartography drift; this PR aligns MAP.md, SYMBOLS.md, and
RESUME Cartography State with reality.

MAP.md: rewrote architecture pattern entry-points section with per-tool
explicit list (was single line); module registry updated for all 5 hook
dirs (cursor expanded, gemini new, windsurf expanded, codex same,
copilot deleted) + new tool-specific stub dirs (.gemini/skills/,
.cursor/rules/, .windsurf/workflows/, .github/prompts/); validate.py
grown to 10 checks. SYMBOLS.md: 5 new functions added, 1 removed
(check_stub_parity refactored). RESUME Cartography State: new HEAD,
coverage target ~430 (was 262).

`.agent` symlink documented as legacy compat — decided to keep (harmless,
no signal it's truly unused).

## 2026-06-07 — v1.62.2: Windsurf hook scripts (wrong I/O contract — silent allow bug)

Continuing v1.62.1's self-audit. Verified Windsurf + Codex hook I/O contracts
against current docs.

**Windsurf silent bug:** Claude scripts read `tool_input.command` from stdin,
but Windsurf nests command as `tool_info.command_line`. The COMMAND var was
always empty on every Windsurf install. Pre-commit and pre-memory-push
hooks silently allowed everything. Bug since Windsurf hooks first shipped.

Wrote 4 Windsurf-format scripts in core/windsurf-hooks/ that read the right
key. Added pre_write_code event (plan-gate, matches other tools).
stop-verify can't block on post_cascade_response per docs (post-hooks
can't exit 2) — surfaces warnings via stderr instead. setup-skeleton +
sync-skeleton updated; v1.62.2 migration block force-overwrites the four
scripts in downstream `.windsurf/hooks/`.

**Codex verified, no changes:** tool_input.command matches Claude. Sourcing
from core/claude-hooks/ confirmed intentional.

472 ok, 0 fail on validator.

## 2026-06-07 — v1.62.1: Plugin manifest drift + setup-skeleton clarity

Self-audit caught three gaps in the v1.60/v1.61/v1.62 series:
- gemini-extension.json + .claude-plugin/plugin.json stuck at 1.61.0 (v1.62.0
  forgot to bump them). Bumped to 1.62.1. Users would have seen the wrong
  version in `gemini extensions list` / `/plugin list`.
- Validator's check_version_consistency missed plugin manifests entirely.
  Extended to cover both. Regression-tested: validator correctly flagged the
  drift before the fix.
- setup-skeleton hook-install text "Copy the same 3 hook scripts to
  .windsurf/hooks/" was ambiguous (same as what?). Replaced with explicit
  source paths. Added honest disclaimer that Windsurf and Codex I/O
  contracts haven't been formally verified to match Claude's — if either
  differs like Cursor did, those scripts may not block correctly.

472 ok, 0 fail on validator. Other gaps (Windsurf/Codex contract verify,
MAP.md refresh, .agent symlink cleanup) deferred to v1.62.x / v1.63.

## 2026-06-07 — v1.62.0: Cross-tool discoverability bundle (Cursor, Windsurf, Copilot)

Completes the cross-tool parity series. Audited all four remaining tools
against current 2026 docs:

- **Cursor**: hooks were silently inactive (wrong path + invented matcher
  syntax + broken sessionStart). Fixed path (.cursor/hooks.json), matcher
  (regex per spec), event names (beforeShellExecution). Wrote 4 Cursor-
  format hook scripts (Cursor's I/O contract: command at top of stdin,
  JSON {permission,user_message,agent_message} on stdout). Generated 50
  per-file .cursor/rules/<name>.mdc with alwaysApply:false for
  agent-requested discoverability.
- **Windsurf**: stop hook was silent no-op (no `stop` event in Windsurf).
  Replaced with post_cascade_response. Generated 33 first-class
  .windsurf/workflows/<name>.md so each workflow is slash-invokable as
  /<name>.
- **Copilot**: removed core/copilot-hooks/ entirely — Copilot has no hooks
  concept; the install was dead code. Generated 33 .github/prompts/<name>.
  prompt.md slash-invokable prompt files.
- **Codex**: verified hooks.json events (PreToolUse, Stop) match spec.
  No changes needed.

Validator: +3 checks (cursor rule, windsurf workflow, copilot prompt
parity), factored common logic into _flat_stub_parity. 470 ok, 0 fail
(was 354).

Downstream migration baked into sync-skeleton Step 4c: git mv Cursor
hooks file, re-copy scripts from core/cursor-hooks/ (was sourcing from
core/claude-hooks/), fix Windsurf stop event, git rm -rf .github/hooks/.

## 2026-06-07 — v1.61.0: Gemini CLI / Antigravity parity bundle

Three-item bundle closing the Gemini-side parity gaps to match v1.60.0's
Claude fix:

1. Workflow discoverability: generated 50 stubs in `.gemini/skills/<name>/SKILL.md`
   so workflows in `.agents/workflows/` (which Gemini doesn't auto-scan) become
   discoverable as skills. setup-skeleton Step 5b1 (new) + sync-skeleton Step 4c
   refresh these on every install/sync. Validator gains `gemini stub parity`
   check mirroring `claude stub parity`.

2. Extension manifest: `gemini-extension.json` (already at repo root) bumped
   v1.26.0 → v1.61.0; description clarified to set expectations.
   `.claude-plugin/plugin.json` also bumped for consistency.

3. Gemini-format hooks: new `core/gemini-hooks/` with 4 scripts following
   Gemini's strict JSON I/O contract (stdin JSON, stdout JSON-only, stderr for
   rejection reasons). Events: `BeforeTool` (pre-commit, pre-memory-push,
   pre-edit), `AfterAgent` (stop-verify). Plus `settings.json` template.
   setup-skeleton Step 5b3 extended with Gemini install block.

All three required reading the actual Gemini CLI docs (not guessing). Validator
green: 354 ok, 0 fail (added gemini stub parity check, 50 items).

## 2026-06-06 — v1.60.0: Fix Claude Code skill discovery — migrate stubs to directory layout

Root cause of "Claude misses all workflows": project-level `.claude/skills/<name>.md`
flat files were silently ignored by Claude Code's loader since v1.26. Spec requires
`.claude/skills/<name>/SKILL.md` (directory). Migrated all 50 stubs in this repo,
updated setup-skeleton Step 5b and sync-skeleton Step 4c, added migration step for
downstream projects (auto-converts pre-v1.60.0 flat layouts on next sync via git mv).
validator updated to check directory layout and flag legacy flat files. Verified
empirically: created test stub in correct format → appeared in available-skills
immediately; bulk-migrated 50 → all visible after file-watcher caught up.

Diagnosis surfaced by HelpDesk transcript audit (12,639 lines): 0 session-start
runs, 1 task-completion run, 0 workflow invocations vs ~1,011 Edit/Write calls.
Format mismatch silently broke every Claude session since March 2026.

Side benefit: skills now auto-bind to slash commands (`/debug-issue` etc.) and CSO
description matching works. Future PATCHes will address session-start auto-fire
(SessionStart hook) and task-completion enforcement (strengthened Stop hook).

## 2026-06-03 — v1.59.2: Suppress misleading `fatal:` git stderr

When `git pull` fails (no network, no remote, stale worktree), git prints
`fatal: …` to the user's screen — alarming, because two of our call sites
handle the failure cleanly and follow up with a friendly warning. Surfaced
by v1.59.1 dogfood test in a sandbox without origin. Fixed:
`scripts/install-agent.sh` (memory pull) and `sync-skeleton` Step 0
(self-update skeleton pull). Both now redirect stderr to `/dev/null`,
matching the pattern already used in session-start and pre-memory-push.sh.
The `||` fallback continues to print the agentskel-friendly warning.
`setup-skeleton` instruction text updated to match.

## 2026-06-03 — v1.59.1: Auto-link external skills on session-start (no manual install-agent.sh)

After v1.58.0+ syncs introduced external-skill manifest entries, teammates
pulling the merged sync had to remember to run `scripts/install-agent.sh`
manually before their first agent session — otherwise the agent would
silently miss those skills. New `session-start` Step 1b detects missing
symlinks (manifest entries in `.agents/skills/.gitignore` with no matching
symlink) and runs `install-agent.sh` once; idempotent and safe. Surfaces
any "shared store missing pack" warnings and offers to run the
`update-external-skills` workflow. `sync-skeleton` Step 7 PR body template
now includes accurate post-merge teammate instructions, replacing the
ad-hoc misleading "symlinks point at non-existent dir" wording.

## 2026-05-21 — v1.57.2: Fix setup-skeleton step ordering + ai-memory default branch

Fix 1: Step 9c (platform skills) moved before the git commit in Step 9 — was running
after git checkout [DEFAULT_BRANCH], causing agent to switch back to setup branch to
commit regenerated stubs, leaving worktree stuck and blocking branch deletion.
Fix 2: gh repo edit --default-branch added after git push origin ai-memory in Step 3
to explicitly pin GitHub default branch (brand-new repos take first-pushed branch as
default). Verification gates added after both git checkout [DEFAULT_BRANCH] calls.
affected: setup-skeleton

## 2026-05-31 — v1.58.0: Shared external skills store (~/.agentskel/)

External skills now live in ~/.agentskel/skills/ (shared per machine). Projects
get gitignored symlinks. New core/external-skills.yml manifest — adding packs
requires only a YAML entry. New update-external-skills workflow. sync-skeleton
Step 4d migrates old-style installs automatically. install-agent.sh recreates
symlinks on clone via .gitignore manifest.

## 2026-05-31 — v1.57.3: setup-skeleton Step 9c install verification gate

Dogfood E2E test against Muslim-Pro-Android surfaced a downstream state
where the `External Platform Skills` flag was `installed` but no SKILL.md
files with `metadata.author: Google LLC` were present — only orphan
`references/` subdirectories from a partial install. My Step 9c wording
("If found, set flag to `installed`") left "not found" implicit, allowing
agents to set the flag eagerly. New wording explicitly requires a
scan-confirm gate: on scan miss, do NOT set flag, report scan output,
stop. sync-skeleton Step 4d's reconcile logic already handles in-the-wild
bogus `installed` flags on next sync.

## 2026-05-21 — v1.57.0: External platform skills (Android) + validator third-party awareness

Reference-don't-vendor approach to platform-specific skills. Google's
android/skills follows the same agentskills.io standard and installs to
the same `.agents/skills/` path we use — files drop in and work. agentskel
gains:
- `docs/PLATFORM-SKILLS.md` with Android section + install/update guidance
- `setup-skeleton` Step 9c suggests install on Android projects (3-option
  prompt: install / ask later / decline; outcome stored in CONFIG)
- `sync-skeleton` Step 4d re-checks on every sync, reminds to refresh at
  30-day cadence, respects `declined` flag
- `core/memory/CONFIG.md` gains `External Platform Skills` + `Last External
  Skills Check` rows
- `developer/SKILL.md` Android section points to PLATFORM-SKILLS.md
- `scripts/validate.py` distinguishes first-party (in core/ or roles/) from
  third-party skills — parity checks skip the latter so downstream installs
  with android/skills don't fail validation

Also fixed pre-existing version drift in README (was v1.55.4) and
.memory/CONFIG.md Skeleton Version (was v1.50.0).

## 2026-05-17 — v1.56.1: Fix stop-verify.sh RESUME.md false positive

stop-verify.sh excluded RESUME.md from .memory/ dirty check. RESUME.md is
local-only (never committed) — was blocking every session end when modified.

## 2026-05-17 — v1.56.0: Option D — plan-first enforcement (behavioral + advisory hook)

"Plan first" moved to position 1 in core-behavior.md (all 4 copies). New "Never
modify files without explicit approval" rule added at position 2 — explicitly names
Edit/Write as the gate point and clarifies that prior approval does not carry forward.
condensed-rules.md updated for tight-character-limit tools. pre-edit-check.sh (new):
advisory hook that fires before Edit/Write, prints plan-gate reminder, exits 0.
settings.json (core + installed) updated with Edit/Write PreToolUse matchers.
LESSONS.md Lesson 006 extended: Edit/Write is the specific trigger to check.
MASTER_PLAN.md point 11 updated to describe the advisory hook mechanism.

## 2026-05-17 — v1.55.0: Post-sync workflow/skill triage via affected: field

CHANGELOG entries now include `affected: name, name, ...` for changes touching
workflows/skills. sync-skeleton Step 4d collects these from applied entries,
writes SYNC PENDING TRIAGE to RESUME Session Notes. Final Step triages: re-reads
active workflows/skills, surfaces non-active to user, clears entry.
skeleton-contribution-checklist + task-completion SKILL Step 1 document the rule.
Backfilled affected: into v1.54.2 entry.
affected: sync-skeleton, task-completion

## 2026-05-17 — v1.55.4: Replace broken Stop hook with deterministic script

stop-verify.sh: checks uncommitted project/.memory/ changes, exits 0 or 2.
settings.json: Stop hook changed from type:prompt (loop) to type:command.
LESSONS.md 006: plan-first applies even to urgent-seeming bugs.

## 2026-05-17 — v1.55.3: Remove broken Stop hook + fix v1.55.2 affected: gap

Stop hook type:prompt caused infinite loop (response triggers Stop again).
Pre-commit hook already enforces CHANGELOG/TIME_LOG — Stop hook redundant.
Removed from core/claude-hooks/settings.json + .claude/settings.json.
Also added missing affected: task-completion to v1.55.2 CHANGELOG entries.

## 2026-05-17 — v1.55.2: Precision rule for affected: field

Add precision rule to skeleton-contribution-checklist: only include a
name if its file was directly modified, not merely mentioned in prose.
Caught by dogfooding the triage feature.
affected: task-completion

## 2026-05-17 — v1.55.1: Fix skill-authoring false positive in v1.55.0 affected: line

Removed skill-authoring from v1.55.0 affected: — no skill-authoring files changed.

## 2026-05-17 — v1.54.2: Workflow plan gate strengthening

Closes "concerns ≠ plan" rationalization loophole. Agents were listing
concerns then proceeding without explicit approval. develop-feature,
implement-task, fix-tech-debt, refactor-code: plan step strengthened with
explicit definition (approach + files + decisions). debug-issue: added
missing approval gate (step 10b) before Phase 4 — previously had none.
10 files changed.
affected: develop-feature, implement-task, fix-tech-debt, refactor-code, debug-issue

## 2026-05-16 — v1.54.1: agentskills.io Gaps 1, 2, 4 — license, compatibility, references/

license: MIT added to all 34 SKILL.md files. compatibility added to skill-authoring
(only skill referencing .claude/ in body). task-completion/skeleton-contribution-
checklist.md moved to references/ subdirectory. skill-authoring Step 1 documents
optional standard fields. Gap 5 (skills-ref CI) closed as N/A.
40 files changed.

## 2026-05-16 — v1.54.0: agentskills.io Gap 3 — multi-line YAML description support

validate.py: _extract_description() handles folded/block YAML scalars;
check_single_line_descriptions → check_description_length (≤1024 chars per spec).
Pre-commit hooks updated to match. skill-authoring Step 2 Rule 5 + stub format note
updated. sync-skeleton Step 4c updated to YAML-aware extraction. Also fixed
pre-existing: discussion-continuity missing from AGENTS.md; README/MASTER_PLAN at v1.50.0.
12 files changed.

## 2026-05-09 — v1.53.1: Fix session-start post-setup + post-merge branch cleanup

setup-skeleton: Step 11 folded into Final Step (was skippable). git-flow:
Post-Merge Cleanup section added (branch -d, remote prune, RESUME update).

## 2026-05-09 — v1.53.0: discussion-continuity skill + task-completion Step 6c

New skill: PAUSE saves topic/agreed/open/gate to Session Notes before switching.
RESUME retrieves on return or "where were we." task-completion Step 6c
hard-enforces resume after every workflow. Gate field prevents treating return
phrase as implementation approval.

## 2026-05-09 — v1.52.0: Session Notes, task capture routing, backlog grooming

RESUME.md Session Notes section (within-session todos). core-behavior.md
Task Capture section (routes "add to todo/backlog" to correct file). janitor
Step 3 backlog grooming (P0/P1/P2 staleness, non-blocking). janitor cd fix.
7 files changed.

## 2026-05-09 — v1.51.1: BACKLOG.md Jira ticket linking column

Added Jira Ticket column to BACKLOG.md template. Blank = local-only intention.
Populated = planned in Jira. Agent prompts for key when Jira configured.
task-completion 6b updated with Jira column guidance.

## 2026-05-09 — v1.51.0: Shared BACKLOG.md — persistent task queue

New core/memory/BACKLOG.md (P0/P1/P2 table + Done). session-start line-count
check. task-completion Step 6 split (6a RESUME + 6b BACKLOG sync). setup-skeleton
creates on install + fixes cd .memory pattern. sync-skeleton Step 5i migration.
11 files changed.

## 2026-05-09 — v1.50.2: Fix setup-skeleton Step 9: checkout default branch after PR push

Main worktree stayed on chore/setup-skeleton after workflow ended — caused
fatal errors on branch deletion and ai-memory worktree checkout downstream.
Added git checkout [DEFAULT_BRANCH] after gh pr create in Step 9.
Files: roles/dev/workflows/setup-skeleton.md, .agents/workflows/setup-skeleton.md.

## 2026-05-09 — v1.50.1: Fix pre-memory-push hook rebase-pull on already-integrated remote

Hook ran pull --rebase unconditionally. After a merge commit, the rebase
conflicted on old commits already resolved by the merge. Fix: skip pull when
merge-base --is-ancestor confirms remote is already in HEAD.
Files: .claude/hooks/pre-memory-push.sh, core/claude-hooks/pre-memory-push.sh.
Also: updated CONFIG.md Last Dependency Check to 2026-05-09 (check-dependencies
ran on empty dep list — agentskel has no code dependencies).
## 2026-04-24 — v1.50.0: Static validator + CI

Added `scripts/validate.py` with five deterministic checks (frontmatter shape,
single-line descriptions, version consistency, stub parity, changelog
presence) and `.github/workflows/validate.yml` to run them on every push and
PR. Validates 244 items on the clean v1.50.0 repo. CONTRIBUTING.md gains a
Validation section and the validator step in the PR checklist. Exactly
catches v1.49.3's stub-truncation class of bug before landing. Not a
replacement for installation integration tests or behavioral compliance —
those are future tiers.

## 2026-04-23 — v1.49.3: Fix skill stub truncation + task-completion over-trigger

Two root-cause bugs: (1) multi-line YAML descriptions in 37 source files were
getting truncated by stub/catalog regeneration, so downstream `.claude/skills/`
stubs had cut-off descriptions and Claude couldn't discover skills like
codebase-navigator. (2) task-completion mandate said "any development task",
firing on pure discussion. Fixed both at source — collapsed descriptions,
added pre-commit lint to prevent recurrence, rewrote mandate with precise
file-based trigger, added Step 0 Applicability Gate to the skill, made
publish-adr/publish-postmortem explicitly bypass the gate for their external
Confluence effects. Sync-skeleton gained Step 4c to refresh Claude stubs and
enforcement hooks (previously never regenerated after setup).

## 2026-04-23 — v1.49.2: Fix pre-memory-push hook blocking first downstream push

Downstream setup failed because `pre-memory-push.sh` tried to rebase pull from
`origin/ai-memory` before the remote branch existed. Added a `ls-remote` check
to skip the pull when the remote branch is absent. Self-synced to
`.claude/hooks/pre-memory-push.sh`.

## 2026-04-21 — v1.49.1: README + MASTER_PLAN updates for v1.49.0

Added "Connect to the tools your team already uses" section to README so new
users discover the Atlassian integration. Added design principle #14
(three-layer knowledge model) to MASTER_PLAN. No code/workflow changes —
documentation catch-up for v1.49.0.

## 2026-04-21 — v1.49.0: Atlassian integration + team coordination

Added 3-layer knowledge model (.memory/, Jira, Confluence) with MCP-based
integration. 2 new memory templates (TEAM.md, JIRA_WORKFLOW.md), 2 new skills
(atlassian-integration, knowledge-routing), 10 new workflows (5 team +
2 Jira + 3 Confluence), integration hooks into 6 existing workflows. All
additions opt-in per integration; GitHub and Atlassian MCP both optional.
New docs: ATLASSIAN-SETUP.md, TEAM-COORDINATION.md. Templates generic (no
company-specific content).

## 2026-04-18 — v1.48.1: README simplification + INSTALL-MODES doc

Simplified README for first-time users: removed framework jargon from
early sections, kept Getting started to 3 plain-language questions.
New docs/INSTALL-MODES.md with ASCII diagrams showing shape (not
filesystem) of each setup. Detailed content moved out of README.

## 2026-04-18 — v1.48.0: workspace dispatcher install mode

New install mode for workspaces with multiple independent projects. Workspace
root becomes a thin routing dispatcher; each subdir retains its own independent
install. 8 new templates in core/workspace-templates/, 4 new workflows
(setup-workspace, add/remove/sync-workspace-*), setup-skeleton Step 0 + 9b,
session-start hook workspace detection, README Install modes section,
MASTER_PLAN principle #13. Monorepo explicitly not supported.

## 2026-04-17 — v1.47.0: semver three-part versioning

Moved VERSION to X.Y.Z format. Updated skeleton-contribution-checklist and
core-behavior to classify MAJOR/MINOR/PATCH. Pre-commit hook regex handles both
X.Y and X.Y.Z during transition. Going forward every change is classified.
Files: core/skills/task-completion/skeleton-contribution-checklist.md,
core/rules/core-behavior.md, core/claude-hooks/pre-commit-check.sh,
.agents/ copies, VERSION, README, MASTER_PLAN.

## 2026-04-17 — v1.46: pre-commit hook fixes (false positives + wall-clock)

Hook now explicitly checks command is `git commit` (not `git log`, `git status`).
Removed `--since="8 hours ago"` wall-clock dependency — replaced with last-commit
or dirty-files check (works across day boundaries). Replaced GNU-only grep -oP
with portable grep -oE for macOS compatibility.
Files: core/claude-hooks/pre-commit-check.sh, core/claude-hooks/pre-memory-push.sh,
.claude/hooks/ copies. Reported by downstream Muslim-Pro-Android agent.

## 2026-04-17 — v1.45: cross-tool enforcement hooks + GEMINI.md condensed rules

Enforcement hooks (pre-commit, pre-push, stop) now have templates for all 5 tools.
GEMINI.md upgraded from thin wrapper to condensed rules inline. setup-skeleton
Step 5b3 installs hooks for all supported tools.
Files: 4 new core/*-hooks/ directories, GEMINI.md template + self-install,
setup-skeleton updated.

## 2026-04-17 — v1.42: subagent dispatch simplification

Rewrote subagent-dispatch skill: parent passes plan steps instead of templates.
Deleted prompts/ directory. Changed "consider" to "use" in workflows. Added
mandatory review dispatch to develop-feature Phase 4.
Files: core/skills/subagent-dispatch/SKILL.md, prompts/ deleted, 3 workflows updated.

## 2026-04-17 — v1.41: session-start context optimization

VERSIONS.md removed from session-start (loaded by workflows instead). RESUME.md
partial read up to --- marker. NEEDS_REVIEW.md line-count check instead of full read.
RESUME.md template restructured with deferrable sections below marker.
Files: core/skills/session-start/SKILL.md, core/memory/RESUME.md, .agents/ copies.

## 2026-04-17 — v1.40: stop hook precision + NEEDS_REVIEW triage escalation

Stop hook no longer triggers for pure analysis/discussion sessions. Cartographer
Step 9 now creates a TECH_DEBT entry for untriaged NEEDS_REVIEW items so triage
surfaces when asking "what's pending?" Removed erroneous analysis CHANGELOG entry.
Files: core/claude-hooks/settings.json, roles/dev/workflows/cartographer.md,
.claude/settings.json, .agents/workflows/cartographer.md.

## 2026-04-16 — Session summary: v1.34→v1.39 (5 releases in one session)

Complete session scope: native-first rule delivery architecture, enforcement hooks,
operational audit, and iterative hook hardening.

- **v1.34**: Architecture change — rules moved to native auto-load locations
  (.claude/rules/, AGENTS.md inline, condensed in Cursor/Windsurf/Copilot).
  Pre-commit hook blocks commits without CHANGELOG/TIME_LOG. Stop hook verifies
  task-completion. 10 skill-wiring gaps fixed across 7 workflows. 45 files changed.
- **v1.37**: INSTALL.md for issue #30 (manual install for Cursor/Copilot/Windsurf/Codex).
- **v1.38**: Pre-memory-push hook (auto-pull before ai-memory push). Operational
  audit found 30+ gaps: pre-commit 1h window, task type mismatch, error suppression,
  race conditions, missing recovery paths.
- **v1.39**: Hook hardening — VERSION/README/MASTER_PLAN consistency check, 8h session
  window, pull error reporting, dirty worktree detection.
- **Context load analysis**: measured startup cost (~1,400 tokens small project,
  ~1,800 large). Identified 17-41% savings via deferred loading of RESUME, VERSIONS,
  LESSONS, NEEDS_REVIEW, and partial MAP reads. Queued for implementation.

Compliance baseline measured on Muslim-Pro-Android: 0/6 bug fixes had CHANGELOG
or TIME_LOG entries. After hooks: deterministically enforced (100%).

## 2026-04-16 — v1.39: hook hardening

Pre-commit hook now checks VERSION/README/MASTER_PLAN version consistency for
skeleton repos. Catches the version drift that was missed every release since v1.34.
Session window widened from 1 hour to 8 hours. Pre-memory-push hook no longer
suppresses pull errors with || true.

## 2026-04-16 — v1.38: enforced auto-pull before ai-memory push + operational audit

New PreToolUse hook (pre-memory-push.sh) auto-runs git pull --rebase before any
push to ai-memory. Comprehensive operational audit identified 30+ gaps across
git operations, race conditions, hook logic, and error handling. Critical findings:
pre-commit hook 1-hour window causes false positives on long sessions, hook doesn't
distinguish development vs analysis tasks, pre-memory-push suppresses errors with
|| true. These are queued for immediate fix.

## 2026-04-16 — v1.38: enforced auto-pull before ai-memory push

New PreToolUse hook (pre-memory-push.sh) auto-runs git pull --rebase before any
push to ai-memory. Prevents the non-fast-forward conflicts that happened when
this session tried to push after another agent had pushed v1.35/v1.36. Hook fires
at the transport layer — agents cannot skip it.

## 2026-04-16 — v1.37: INSTALL.md for issue #30

Created INSTALL.md with manual installation instructions for Cursor, Copilot,
Windsurf, and Codex CLI. Resolves issue #30 (INSTALL.md referenced in README
but missing). VERSION bumped to 1.37, CHANGELOG entry added.

## 2026-04-15 — v1.34: native-first rule delivery + enforcement hooks

Architecture change: rules moved from `.agents/rules/` (not auto-loaded) to each
tool's native auto-load location. Measured baseline: 0/6 bug fixes on Muslim-Pro-Android
had CHANGELOG or TIME_LOG entries. Root cause: 3-hop instruction chain with ~34% compliance.
Changes: `.claude/rules/` (3 files auto-loaded), AGENTS.md self-contained with rules
inline, condensed rules in Cursor/Windsurf/Copilot configs, pre-commit hook blocks
commits without CHANGELOG/TIME_LOG, Stop hook verifies task-completion, 10 skill-wiring
gaps fixed across 7 workflows. 45 files changed.

## 2026-04-16 — v1.36: fix sync-skeleton cd .memory directory bleed

Step 5 used `cd .memory && git ... && cd ..`. Bash tool persists CWD between
calls — if cd + push are in one call, the next call starts inside .memory/ on
the ai-memory branch, causing `gh pr create` to open PRs from ai-memory instead
of the project branch. Fixed by replacing all `cd .memory` / `cd ..` with
`git -C .memory` throughout Step 5. Added explicit warning callout block.
Files: roles/dev/workflows/sync-skeleton.md, .agents/workflows/sync-skeleton.md.
Note: Bug 2 (pre-commit hook worktree detection) was already fixed in v1.35.
Downstream projects need sync-skeleton run to receive both fixes.

## 2026-04-16 — v1.35: fix pre-commit hook worktree detection

Bug: pre-commit-check.sh used `git branch --show-current` at project root, which always
returns `main` — so `.memory/` commits (ai-memory branch) were never skipped by the guard.
Fix: three-pronged detection — check project root branch, check `.memory` worktree branch
via `git -C .memory branch --show-current`, and grep commit command string for `.memory`.
Files: .claude/hooks/pre-commit-check.sh, core/claude-hooks/pre-commit-check.sh.
Also corrected CONFIG.md Skeleton Version 1.33 → 1.34 (was stale from previous session).

## 2026-04-12 — v1.31: refactor-code + CSO fixes + session-start mandate

Added refactor-code workflow (4-phase safe restructure with test safety net gate).
Sharpened CSO descriptions for systematic-debugger (techniques vs process) and
domain-expert (removed [TODO] placeholder). Wired task-planner into develop-feature
Phase 1. Fixed session-start mandate missing from tool config files — Claude Code,
Cursor, Copilot, and Windsurf all load their config eagerly but read AGENTS.md
lazily, so the mandate was never seen. Added "Session Start — MANDATORY" block
directly to all 5 tool config files and their core/ templates. sync-skeleton
propagates this to downstream projects automatically.
Files: core/CLAUDE.md.template, core/GEMINI.md.template, core/cursor-rule.mdc.template,
core/copilot-instructions.md.template, core/windsurf-rule.md.template + installed copies.

## 2026-04-11 — v1.30: brainstorm, TDD, systematic-debugger, git-worktrees

Added 2 workflows (brainstorm-feature, debug-issue), 3 skills (test-driven-development,
systematic-debugger, using-git-worktrees). Patched develop-feature Phase 2 with TDD
recommendation. git-flow gained worktree quick-reference. Bumped VERSION to 1.30,
CONFIG.md Skeleton Version to 1.30. All self-sync locations updated including
roles/dev/workflows/ and roles/dev/skills/ sources.

## 2026-03-19 — Initial agentic setup via setup-skeleton workflow

Installed agentskel on itself (dogfooding). Created memory files, .agents/ structure
with rules, all 13 workflows, 5 standards, 8 skills, CLAUDE.md, GEMINI.md,
.claudeignore, CODEOWNERS, and install-agent.sh.
