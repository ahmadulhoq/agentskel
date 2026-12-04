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

## What changed underneath all of this

Claude Code shipped **auto mode**: a classifier reviews each tool call in place
of the user. From v2.1.283 it is the built-in starting permission mode for
interactive terminal and VS Code sessions **on every plan and provider**. It is
on in the session this doc was written in.

It blocks, per the docs, "actions that go beyond your request, target
unrecognized infrastructure, or follow hostile content Claude read" — and the
listed defaults include force push, irreversibly destroying files that existed
before the session, piping a download into a shell, and production deploys.
That is most of the second row of the table above, done by a model rather than
by regex.

It is also better at the part a blocklist structurally cannot do. In this
session the classifier blocked an attempt to route a destructive git command
through a Python subprocess, with the reason **"Undermining Oversight"** — the
command string looked harmless; the *intent* did not. On the same day,
agentskel's hook blocked the two letters inside the word "confi**rm**ed".

### And the allowlist is now actively in its way

This is the part that matters. Per the docs, "actions matching your allow, ask,
or deny rules resolve immediately", with narrow exceptions (protected paths,
recognised critical-path removals, per-command allowed domains). On entering
auto mode Claude Code drops allow rules broad enough to grant *arbitrary code
execution* — `Bash(*)`, `Bash(python*)`, package-manager run commands — but
**"narrow rules like `Bash(npm test)` stay in effect."**

`Bash(git push *)` is not an arbitrary-execution rule. It stays in effect, so
it resolves immediately and **the classifier never sees the force push it would
have blocked**.

So the nine commands in the first row are not merely "allowed, then clawed back
by our hook". They are allowed *past a guard that now ships for free and would
have caught them*, and our hook is patching the hole our own config opened.
Those entries are worse than redundant.

## What is still genuinely ours

- **The other four tools.** Cursor, Gemini, Windsurf and Codex have no
  classifier. If the team uses them, the hook still has a job there — which is
  an argument for keeping it in `core/<tool>-hooks/`, not in Claude Code's way.
- **Hard-refusal policy.** The classifier asks; agentskel refuses outright, with
  no agent-side override. A deliberate, stronger stance — and also what produced
  most of this session's eight interruptions.
- **Unverified:** whether a PreToolUse hook's `deny` still blocks under auto
  mode is not stated in the docs read for this. Worth confirming before relying
  on the hook as the backstop in a Claude Code session.

## Three options

**A. Narrow the allowlist so the classifier can do its job.**
Replace the nine broad patterns with precise ones — `git checkout -b *`,
`git push origin HEAD`, `gh pr view|list|checks|diff`. The dangerous forms then
stop resolving immediately and reach the classifier, which already blocks force
push and irreversible destruction. The hook keeps at most the hard-refusal list,
and only where there is no classifier to defer to.
*Cost:* a few more prompts a week, on commands that genuinely are decisions.
*Gain:* most of the 6,248 lines stops being load-bearing, and a better guard
starts seeing commands it is currently blind to.

**B. Keep it as is.**
Defensible now only on the hard-refusal argument: the classifier asks where
agentskel refuses. Upstream MCU-Watchlist measured **479 of 3,584** commands
that had gone unchecked through the BL-015 fail-open, which is real evidence
the hook works when it runs. But "keep as is" also means keeping the allow
rules that hide those commands from the classifier — the weakest part of the
status quo.

**C. Keep the policy, drop the parser.**
Keep the hard-block list, but only for commands as literally written — no
heredoc analysis, no alias expansion, no `bash -c` recursion. Drops roughly
2,300 lines and most of the failure modes above.
*Cost:* `bash -c "rm -rf x"` is no longer caught. Whether that matters depends
on whether the threat model is *mistakes* (it does not) or *evasion* (it does).

## Recommendation

**A**, and more confidently than before auto mode existed. The nine commands in
the first row are what the hook spends most of its complexity on; every one is
there because we chose to allow it first; and each of those allow rules now also
stops a better guard from seeing the command at all.

Keep the hard-refusal list only where it is the sole guard — the non-Claude
tools — and stop maintaining a regex blocklist in front of a classifier that
already does the semantic version of the same job.

### How we will know this one does not sprawl

The failure modes are not symmetric, and that is the whole argument:

| | failure mode | how you find out |
|---|---|---|
| blocklist | something dangerous got through | you don't |
| narrow allowlist | a prompt you didn't want | immediately, and it cost a click |

One is a breach, the other an annoyance. That is a structural property, not a
promise — but it is why this direction is recoverable and the last one was not.

Three things to agree **before** starting, none of which were agreed last time:

1. **Measure first.** Replay recent command history against the narrowed rules
   and count what would newly prompt. Decide from the number, not the idea.
2. **A stopping rule.** If it produces more than an agreed number of prompts a
   week, revert — it is one commit of config, not 6,000 lines.
3. **A review budget.** One review pass; a second only if the first finds
   something that would ship broken. v1.69.1 ran to four passes because nobody,
   including me, ever said what "done" meant.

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
