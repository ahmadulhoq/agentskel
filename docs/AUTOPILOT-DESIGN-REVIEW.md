# Autopilot Mode: is the blocklist earning its keep?

**Status:** open decision. Written 2026-12-04, after v1.69.1 (PR #62).
**Question:** Autopilot Mode was asked for to stop permission prompts on trivial
commands — `git merge`, `git checkout`, `gh pr view`. Does that goal require the
6,248-line safety hook it currently ships with?

---

## What actually stops the prompts

`permissions.allow` in `.claude/settings.json` — **39 entries of harness
config**. No hook involved. It has done that job since v1.66.1 and would keep
doing it if every file below were deleted.

## What the rest is for

| | lines |
|---|---|
| `pre-bash-safety.sh` (rule engine) | 1,108 |
| `pre-bash-commands.py` (shell-accurate command reader) | 2,184 |
| `pre-bash-heredocs.py` | 112 |
| `run` (dispatcher) | 93 |
| its four test suites | 2,751 |
| **total** | **6,248** |

It exists because the allowlist was written **broad**. `Bash(git checkout *)`
also matches `git checkout .`; `Bash(git push *)` also matches a force push.
So the hook was added to subtract the dangerous subset back out.

That subtraction is most of the work. Probing 14 destructive commands against
the live config:

| | count | |
|---|---|---|
| auto-approved by a broad `allow` pattern, then blocked by the hook | **9** | `git checkout .`, `checkout -- <file>`, `push --force`, `push +refspec`, `push --delete main`, `stash drop`, `stash clear`, `worktree remove --force`, `branch -D` |
| would have prompted anyway; the hook blocks on top | 4 | `rm -rf`, `reset --hard`, `clean -fd`, `gh api -X DELETE` |
| auto-approved and **not** blocked | 1 | `git commit --amend` — rewrites the last commit |

**The first row is self-inflicted.** Each of those nine is admitted by a
pattern we chose to write broadly, then clawed back by a rule we then had to
write, test and keep correct across five tools. A narrower allowlist removes
the need for the rule *and* the pattern that made it necessary.

The second row is a different thing: a deliberate policy that these are refused
**even when a human would approve them**, with no agent-side override. That is
not an allowlist concern, and it is the part that needs the 2,184-line reader —
to hard-block `rm -rf` you must find it inside every shell construct: quoting,
`$()`, brace expansion, heredocs, aliases, `xargs`.

The third row is a gap nobody noticed, which is its own evidence: a blocklist
is only as good as its enumeration, and nothing tells you what you forgot.

## What it has cost

Five of the last seven releases. v1.66.0 (2026-06-23) → v1.69.1 (2026-12-04),
roughly six months of maintenance on the guard rather than on the framework.

v1.69.1 alone took four review passes. Each found real defects in the one
before, **twice inside the validator guard written to prevent exactly that**.
The recurring shape: every broken check keyed on *position* (last word, first
match) or a *literal phrase*, and every one passed while broken. Mutation
testing caught them; more test cases would not have.

And the running cost is not only maintenance. In the session that produced
v1.69.1 the hook interrupted work five times:

1. blocked `rm -rf` of its own temp directory
2. blocked writing a test file because the *file being written* contained `rm -rf`
3. false-positived on the `rm` inside the word "confi**rm**ed", after its parser
   gave up on a complex command and fell back to a substring scan
4. locked the session out entirely — a scratch directory containing an
   `.agents/` folder looked like a broken install, so every command was denied
   including the `cd` that would have escaped (fixed in v1.69.1; it needed a
   human to run one command)
5. blocked an *analysis script* because a Python list contained the string
   `"git push --force origin main"` as data

Four of those five were the guard misfiring, not catching anything.

## Three options

**A. Narrow the allowlist, keep the hook as a thin floor.**
Replace the nine broad patterns with precise ones — `git checkout -b *`,
`git push origin HEAD`, `gh pr view|list|checks|diff` — so the dangerous forms
are never auto-approved in the first place and simply prompt. The hook keeps
only the second row (`rm -rf`, `reset --hard`, `clean -fd`, destructive `gh
api`), which is a short, closed list that does not need a shell parser to find
in a plain command.
*Cost:* a few more prompts a week, on commands that genuinely are decisions.
*Gain:* most of the 6,248 lines stops being load-bearing.

**B. Keep it as is.**
Defensible if agents here routinely run commands you would rather not be asked
about and you want the hard floor regardless. Upstream MCU-Watchlist measured
**479 of 3,584** commands that had gone unchecked through the BL-015 fail-open —
real evidence the hook does work when it runs. Accept the maintenance.

**C. Keep the policy, drop the parser.**
Keep the hard-block list, but only for commands as literally written — no
heredoc analysis, no alias expansion, no `bash -c` recursion. Drops roughly
2,300 lines and most of the failure modes above.
*Cost:* `bash -c "rm -rf x"` is no longer caught. Whether that matters depends
on whether the threat model is *mistakes* (it does not) or *evasion* (it does).

## Recommendation

**A.** The nine commands in the first row are the ones the hook spends most of
its complexity on, and every one of them is there because we chose to allow it
first. Fixing the allowlist is a smaller, more durable change than continuing
to perfect the subtraction — and it attacks the actual cause rather than its
symptom.

Keep the hard floor for the four genuinely destructive operations. Drop the
machinery that exists to police commands we never had to admit.

## If A is chosen

1. Rewrite the nine broad patterns; measure the extra prompts over a week of
   normal use before deciding whether they are tolerable.
2. Decide whether the hard floor still needs `pre-bash-commands.py`, or whether
   plain matching on the written command is enough (that is option C, reached
   deliberately rather than by default).
3. Close or re-scope BL-011, BL-012, BL-013, BL-016, BL-019, BL-021 — several
   exist only because the blocklist has to be exhaustive.

## If B is chosen

BL-012 (`"onFailure": "block"`) becomes the priority: a hook that times out or
crashes still fails open today, so the guarantee the hook is being kept for is
not yet complete.
