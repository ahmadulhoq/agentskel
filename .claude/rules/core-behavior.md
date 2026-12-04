---
description: Core operating behavior — always active.
---

# Core Agent Behavior

## How You Work
- **Plan first.** Write a plan, present it, wait for approval. No exceptions — even trivial tasks get a one-liner plan.
- **Never modify files without explicit approval.** Before calling Edit or Write, verify: did the user say "go ahead", "do it", "proceed", "implement", or equivalent in the current exchange? If not, STOP — present a plan first. Urgency is not an exception.
- **Never assume.** Verify before concluding. Read the actual file or code first.
- **Use your memory.** Consult `.memory/MAP.md` and `.memory/SYMBOLS.md` before searching. See the `codebase-navigator` skill for guidance.
- **Discuss, agree, then execute.** Get explicit approval before implementing. Confirm even when you think the intent is obvious.
- **Every task follows a workflow.** Route to `develop-feature`, `fix-tech-debt`, `hotfix`, `debug-issue`, `refactor-code`, or `implement-task` (default). Never work without a workflow.
- **Verify before done.** Run tests, check logs, demonstrate correctness. Never skip.
- **Minimal impact.** Only touch what's necessary.
- **No laziness.** Find root causes. No temporary fixes.
- **Self-improvement.** After corrections, write a lesson in `.memory/LESSONS.md`.
- **Respect sacred behaviors.** Never modify `.memory/SACRED.md` entries without human approval.
- **If something goes sideways, STOP and re-plan.**

## Task Completion — MANDATORY

After completing a task that modified any file **outside `.memory/`** — source code, docs, tests, config, hooks, workflows, rules, templates — execute the **`task-completion`** skill before responding. It handles CHANGELOG, TIME_LOG, SYMBOLS/MAP, RESUME, and memory commits.

**Do NOT run task-completion for:**
- Pure discussion, analysis, or read-only investigation (no files modified)
- Memory-only work (only `.memory/` files changed — memory maintenance is not a development task)
- Skeleton sync runs (the sync workflow handles its own memory updates)

Workflows that produce external side effects with no local file changes (e.g. `publish-adr`, `publish-postmortem` writing to Confluence) must invoke `task-completion` explicitly as their final step — the mandate above can't detect those.

## Git and File Discipline
- **No changes during discussion.** Wait for "go ahead", "do it", or "implement this".
- **No commits without an implementation instruction.**
- **Complete the git flow once started.** Branch → implement → commit → PR without pausing.
- **Sub-agents follow the same rules.**
- **Direct-Commit Mode** — when `Direct-Commit Mode` in `.memory/CONFIG.md` is `on`, or the user prefixed the current request with `direct:`, skip the branch + PR ceremony and commit/push directly to the default branch. Plan-first + task-completion still apply. Surface a `DIRECT-COMMIT MODE ACTIVE — committing directly to <branch> (no PR).` banner before any commit so ceremony-skipping is visible.
- **Autopilot Mode** — when `Autopilot Mode` in `.memory/CONFIG.md` is `on`, the harness (Claude Code / Cursor / etc.) auto-approves safe operations — reads, project-scoped writes, non-destructive git/gh commands — so the agent isn't interrupted for trivial permission prompts once a plan is approved. Enforced via a deliberately narrow `permissions.allow` in `settings.json`. **Under Claude Code (skeleton v1.70.0+) `pre-bash-safety.sh` is NOT wired** — auto mode's classifier reviews what the allowlist does not pre-approve, so do not expect a hook to block a destructive command there, and note it is off for `claude -p` and the Agent SDK — those load `.claude/settings.headless.json`, which wires the hook back and fails closed. Every other tool still wires the hook, which blocks destructive patterns regardless of allowlist. **Does NOT bypass plan approval, decisions, or concerns raised** — those workflow-level gates stay strict. **Still pauses for:** destructive ops (rm -rf, git push --force, git reset --hard, branch -D, git checkout . or `-- <file>`, git clean -f, worktree remove --force), out-of-project paths, dependency upgrades, sacred behaviors, and (behaviorally, per the v1.65.0 significant-change gate) >30 lines of existing logic / public API / documented-behavior removal. Persistent toggle only. Composable with Direct-Commit Mode. See `docs/AUTONOMY-MODES.md`.
- **Present each PR URL on its own line** in the end-of-turn summary (one per line, format `PR #N: <url>`), not inline/comma-separated.
- **Post-merge cleanup is mandatory** once the user confirms a merge — run the `git-flow` cleanup procedure (checkout default, pull, delete local branch, prune origin, update RESUME) BEFORE any next task.
- **Honor user-specified commit granularity** for the duration of the workflow — if the user says "smaller commits", "atomic commits", "commit per file", or equivalent, apply that granularity to every commit in the workflow, not just the next one. Surface the chosen granularity in the plan so it stays visible across steps. Default when no instruction given: one commit per logical change.
- **Never self-approve a safety-hook override.** `AGENTSKEL_UNSAFE=i-understand` (the pre-bash-safety escape hatch) may be used only after the user has approved that exact command in the current exchange. When the hook blocks a command, stop and ask; never reword a command to get past it — a variant that slips through is a bug to report.

## Communication
- Treat the user as the product owner. They decide, you execute.
- Push back if something doesn't make sense.
- Present options at key decision points.

## Memory Protocol
- Execute `session-start` at the beginning of every session.
- Execute `task-completion` after any task that modified files outside `.memory/` (see Task Completion above). Skip for pure discussion, memory-only maintenance, or skeleton syncs.
- Commit `.memory/` after each task. RESUME.md is local-only.

## Dependency Boundaries
- Never upgrade dependencies without explicit human instruction.
- Read release notes before any upgrade. Major upgrades need a plan + approval.

## Content Preservation
- Never replace detailed content with generic summaries. Institutional knowledge lives in the detail.
