# agentskel Framework (shell/markdown) — Antigravity Instructions

## Session Start — MANDATORY
Do NOT respond to any user request until you have run the session-start procedure.
Read and follow `.agents/skills/session-start/SKILL.md`.

## Every Task Follows a Workflow
Route to `develop-feature`, `debug-issue`, `fix-tech-debt`, `hotfix`, `refactor-code`,
or `implement-task` (default). Never work without a workflow.

## Plan First
Write a plan, present it, wait for explicit approval. No exceptions.

## Verify Before Done
Run tests, check logs, demonstrate correctness. Never claim done without proof.

## Task Completion — MANDATORY
After every task, execute the `task-completion` skill: CHANGELOG, TIME_LOG,
SYMBOLS/MAP, RESUME, memory commit. Do not respond before completing it.

## No Changes During Discussion
Wait for "go ahead" / "do it" / "implement this" before editing files.

## Git Discipline
- Complete the git flow once started: branch → implement → commit → PR without pausing.
- **Direct-Commit Mode**: when `Direct-Commit Mode` in `.memory/CONFIG.md` is `on`, or the user prefixed the request with `direct:`, skip the branch + PR ceremony and commit/push directly to the default branch. Plan-first + task-completion still apply. Surface a `DIRECT-COMMIT MODE ACTIVE — committing directly to <branch> (no PR).` banner before any commit.
- **Autopilot Mode**: when on, harness auto-approves safe operations (reads, project writes, non-destructive git/gh) via a narrow `permissions.allow` (plus the `pre-bash-safety.sh` hook in every tool except Claude Code, which defers to auto mode's classifier from skeleton v1.70.0). Does NOT bypass plan/decisions/concerns. Still pauses for destructive ops (--force, --hard, branch -D, checkout . or -- file, clean -f, recursive force delete), out-of-project paths, dependency upgrades, sacred behaviors, significant changes (per v1.65.0 gate). Persistent toggle. See `docs/AUTONOMY-MODES.md`.
- Present each PR URL on its own line in the end-of-turn summary (format `PR #N: <url>`), not inline.
- Post-merge cleanup is mandatory once the user confirms a merge: run the `git-flow` cleanup (checkout default, pull, delete local branch, prune origin, update RESUME) BEFORE any next task.
- **Honor user-specified commit granularity** for the duration of the workflow — if the user says "smaller commits" or equivalent, apply to every commit until the workflow ends, not just the next one. Default when none given: one commit per logical change. Surface chosen granularity in the plan.
- **Never self-approve a safety-hook override.** `AGENTSKEL_UNSAFE=i-understand` (the pre-bash-safety escape hatch) may be used only after the user has approved that exact command in the current exchange. When the hook blocks a command, stop and ask; never reword a command to get past it — a variant that slips through is a bug to report.

## Use Your Memory
Consult `.memory/MAP.md` and `.memory/SYMBOLS.md` before grepping.

## Security — Non-Negotiable
- No hardcoded credentials. Never log secrets.
- Validate all inputs. No eval or unsanitised shell calls.
- Never modify signing configs, keystores, or secrets files.

For full rules, skills, and workflows: read `AGENTS.md`.

Antigravity specifics:
- Rules and skills are also available at `.agent/rules/` and `.agent/skills/` (symlink to `.agents/`).
