# Session Resume

## Status: IDLE | IN_PROGRESS
IN_PROGRESS — PR #62 open (fix/bl-015-hook-path-resolution), 12 commits, awaiting merge. A second review pass on 2026-12-04 found and fixed a ship-blocker in the first pass (see below), so the PR has changed substantially since it was last described as ready. v1.69.0 (PR #61) merged 2026-12-02 and its remote branch deleted. Stale origin/feat/v1.68.0-batch still needs a human delete (BL-003). New: BL-017/018/019 from this review.

## Last Completed Task
- v1.69.1 second review pass (PR #62, open, 2026-12-04): `/code-review` on the PR returned 15 findings; all were verified before acting, 9 confirmed, 3 partly wrong, 3 nits. **One was a ship-blocker of my own making:** the five tool templates were all rewritten to invoke `.<tool>/hooks/run`, but setup-skeleton copies that dispatcher only in its Claude and Gemini sections — a fresh install with cursor/windsurf/codex had no dispatcher, so every hook entry walked to `/` and exited 2 (every shell command and every edit blocked, empty message) while stop-verify exited 0 and was silently dead. Reproduced by following the documented install verbatim, then re-proved fixed. Same bug as pre-v1.68.0, in the file that warns about it. Structural fix: **validate.py check 13, hook install coverage** — every file a shipped config references must be copied by the matching setup-skeleton section, dispatcher chmod'd by name, and agentskel's own .claude/hooks held to the templates; no suite can cover this because each copies the dispatcher in itself. Also: the finder now says why on stderr (a silent block invites a retry loop); pre-edit-check.sh is advisory so its absence no longer blocks edits (second exit-0 exception); suite 208 -> 224 (stdin passthrough, the dispatcher's own missing-hook branch, both dispatcher copies by name — the stdin case was initially testing the wrong copy, caught by mutation); sync-skeleton 5k/5n now say install the dispatcher first, 5m's self-contradicting cross-reference fixed, 5o's unrunnable project verification corrected. 8 mutation tests; the first draft of check 13 keyed on the bare word "run" and passed while the bug was present. Folded into unreleased v1.69.1, no new version. 6 commits. 224/224, 1413/1413, 81/81, 145/145, 13/13, 543 ok across 13 checks. **Two hook false positives hit during the work are logged as BL-019** — they block, never allow, but both push toward the override.
- v1.69.1 (PR #62, open, 2026-12-02): **BL-015 (P0)** — hooks were skipped whenever the session was not in the repo root. A tool runs its hook command from the session's current folder; every hook command the skeleton had ever shipped was a bare relative path, so from a subfolder or the `.memory/` worktree the shell could not find it — exit 127, not a blocking status, so the command ran unchecked with nothing logged. Reproduced before fixing (root=2, `.memory/`=127, `scripts/`=127); MCU-Watchlist had measured 479 of 3,584. Fixed 31 entries across 5 templates + agentskel's own `.claude/settings.json`: resolve the project root via `CLAUDE_PROJECT_DIR`, else `git rev-parse --git-common-dir` (not `--show-toplevel`, so a worktree resolves to the main repo). The git fallback is what covers Gemini/Cursor/Windsurf/Codex, whose project-dir variables are unverified — a bare `.` fallback is the bug itself. **Reworked after code review (2026-12-03).** The first attempt resolved the script PATH only — review caught that it made hooks RUN against the wrong repository, a regression: stop-verify reported a dirty `.memory/` worktree as "uncommitted project files" and would have blocked every stop (its RESUME.md filter applies only to the other check), `[ -d .memory ]` is false from any subfolder so the memory check silently passed, and pre-commit-check saw the branch as ai-memory and skipped. Now a dispatcher: each entry walks up with shell builtins, `cd`s to the root, and hands the hook name to `.claude/hooks/run`. Dropping git also fixed nested repos (git resolved to the inner repo and still 127'd) and safe.directory / git<2.31; ignores a stale inherited CLAUDE_PROJECT_DIR; forks nothing. Not-found now BLOCKS, except the Stop hook (exit 0) so it cannot strand a session. Suite 96 -> 208 cases, asserts cwd + self-counts + derives the config list; wired into CI (it was not). Also from review: 5k/5n stale bare paths + 5m's cross-reference, Step 5o's unrunnable verification, CHANGELOG 24/72 -> 24 of 96, and the wrapper suite's wiring check which assumed the old shape. 6 commits. 208/208, 1413/1413, 81/81, 145/145, 13/13, 499 ok. CI green on 4d20148.
- v1.69.0 (merged 2026-12-02, PR #61): merged after independent verification from this session — ran all five suites locally (1,413 + 81 + 145 + 13 + validator 499) and 15 own probes against the hook, confirming path-qualified git, nested `bash -c`, global options, `+refspec` and variable-written flags all block. All six version markers were consistent, which resolved the `.memory/CONFIG.md` 1.69.0 vs VERSION 1.68.1 drift that had `main` red locally. Note: the PR's own test plan left "independent review of the MCU merge" unchecked (two reviewer agents + code-review skill all hit API safeguards); this session's verification was mechanical, not a full adversarial review.
- v1.69.0 part 3 (PR #61, open, 2026-11-18): MCU-Watchlist #167 + #179 merged — suites three-way merged (1,373 cases), reader = MCU #179's + agentskel rules, MCU's quadratic NEUTRAL_AWK not ported (691 s at 160k hyphens on MCU main), owner decisions (ours/theirs blocked, branch -M/-C by repo state, nested deletes blocked, variable-built push options overridable), 11,599-cmd × 6-hook differential, 4 gaps fixed. Commits 2e8d67f 9a0bc49 3176976 26a7f4b 592e0e7. After merge: post-merge cleanup; MCU syncs via Step 5n and drops its deviation + repo-rules note.
- v1.69.0 part 2 (PR #61, open, 2026-11-07): reader decides every git/find/gh rule (BL-007/009/010), bounded python-built floors (BL-008), gh delete subcommands, gh api field-implied POST + GraphQL policy; differential 4,571 cmds (91 old-block->new-allow, all FPs); two adversarial reviewers -> 155 cases, 123 bypasses fixed, 61 s hyphen case made linear; re-probe found gh label delete. Lesson 010 addendum. 668/668, 81/81, MCU 387/387.
- v1.69.0 (PR #61, open): MCU-Watchlist hook + 2 helpers + 387-case suite ported; LC_ALL=C macOS awk fix; GIT_CMD prefix (path-qualified git, global options) + +refspec force push; wrappers for Gemini/Cursor/Windsurf/Codex around one engine (merged-delete ask -> block there); 'Never self-approve a safety-hook override' rule in 14 files; sync Step 5n; BL-006 fixed. Rules 421/421, wrappers 81/81.
- v1.68.1 (merged 2026-11-02, PR #60): validator check 12 uses `git log --first-parent -m -- VERSION` + uncommitted bump counts as pending. Tested in 5 repo states. Lesson 010 addendum.
- v1.68.0 (merged 2026-11-02, PR #59): commit hook repairs + merged remote branch deletes ask instead of block. 7 faults in the 1024-char description check fixed via shared check-skill-descriptions.py for all 4 tools; CHANGELOG/TIME_LOG commit gate removed and the check added to Cursor/Windsurf (both maintainer decisions); fail-open bug beyond downstream #159 (python3 exit 2 on missing script). pre-bash-safety asks for merged-branch deletes; found `-d` was allowed unprompted and setup-skeleton never installed the hook. Suites: 137/137 + 57/57 on bash 5.2 (docker) and 3.2; MCU 25/25. sync-skeleton Step 5m. Lesson 010. 499 ok / 0 fail.
- Doc batch (merged 2026-09-23, PR #58): items 1-3 from the parked v1.68.0 batch, doc-only, no VERSION bump (CONTRIBUTING.md + docs/AUTONOMY-MODES.md sit outside the core/roles/scripts/.agents scope that check 12 enforces). Item 1 = Autopilot Mode ↔ Claude Code Auto Mode composition. Item 2 = CONTRIBUTING self-sync tables refreshed to 6 skill / 8 workflow locations (was "4-location", stale since v1.60.0; caused the PR #55 contributor friction). Item 3 = **new find** while rebasing — the Validation section one heading below item 2's work claimed six checks when there are twelve, and its "descriptions don't fold across YAML lines" entry had been wrong since v1.54.0 added folded-scalar support, steering contributors away from something supported and hiding the real 1024-char limit. Rewritten as a numbered table so adding a check means adding a row. Shipped from a new branch rather than force-pushing the rebase: pre-bash-safety blocks force-push unconditionally with no agent-side override, which is the correct behavior. 499 ok / 0 fail.
- v1.67.1 (merged 2026-09-23, PR #57): retroactive release for PR #56, which merged 2026-09-22 having run none of the release protocol despite changing `core/claude-hooks/`. Three parts. (1) **Versioned the hook fix** that shipped unversioned — v1.66.1's broad `permissions.allow` granted `gh api -X DELETE` (repo deletion, branch-protection removal), `git push origin :main`, `git checkout -f`, `git stash drop/clear`, `find -delete` with no prompt and no block; `git -C <path>` evaded every git rule; `rm -r -f` bypassed the bundled-flag rule. 39-case suite passing. (2) **sync-skeleton Step 5l (new)** — PR #56 claimed downstream would pick the fix up on next sync; false, because Step 5k skips at v1.66.1+, which is exactly the affected population. Step 5l inverts the guard and mandates running the test suite rather than eyeballing a diff. (3) **New validator check `no unreleased skeleton changes`** — the root cause: both existing version checks are self-referential and reported 498 ok / 0 fail on a repo carrying an unreleased change. New check diffs core/roles/scripts/.agents against the last VERSION-touching commit; fails loudly on shallow clones; CI gained `fetch-depth: 0` so it isn't a silent no-op there. Also fixed pre-existing CHANGELOG hygiene (v1.66.1 ordered above v1.67.0; a v1.65.1 entry mislabelled v1.65.0) and backfilled v1.67.0 into `.memory/CHANGELOG.md` + `TIME_LOG.md`, which PR #55 had skipped. 5 logical commits. Lesson 009 written. 498 ok / 0 fail.
- v1.67.0 (merged 2026-08-17, PR #55): external contribution by Farooq Ahmad (farooqbitsmedia). Two new dev-role skills — `database-migration` (safe schema migrations across any tool: reversibility, zero-downtime sequencing, destructive-op confirmation gate, backfill-before-NOT-NULL, never edit an applied migration) and `data-model-mapping` (prevents silent-drop when a field added on one side of a mapping isn't propagated to others; requires round-trip test). Author fixed my CHANGES_REQUESTED review in one iteration (added missing gemini/cursor stubs + plugin manifest bumps, renamed v1.67.1 → v1.67.0 per my option-a preference). CI green: 497 ok, 0 fail. **Follow-up (already done):** feat/v1.67.0-batch rebased onto v1.67.0 and renamed → feat/v1.68.0-batch. Merged remote branch deleted.
- v1.66.1 (merged 2026-07-18, PR #54): Wire Direct-Commit + Autopilot Mode enforcement. Bug fix — v1.66.0 shipped both modes as prose-only. Direct-Commit: git-flow skill + workflows now check the flag. Autopilot: expanded permissions.allow + new pre-bash-safety.sh hook (14 test cases pass). Rule scope narrowed per user correction (harness prompts only, does NOT bypass plan/decisions/concerns). sync-skeleton Step 5k added for downstream. 5 logical commits, 482 ok / 0 fail.
- v1.66.0 (merged, PR #53): Autopilot Mode (new) + Fast Execution Mode → Direct-Commit Mode rename + docs/AUTONOMY-MODES.md (new canonical doc, both modes side-by-side) + default permissions.allow allowlist in settings.json template + session-start banner step + sync-skeleton Step 5j extended (rename + new field + settings merge). 5 logical commits dogfooding granularity. 482 ok / 0 fail.
- v1.65.1 (folded into v1.66.0): rename Fast Execution Mode → Direct-Commit Mode. User flagged the original name as ambiguous. Renamed CONFIG field + canonical rules + 10 inline files + git-flow skill (section heading, banner, refusal) + one-shot prefix `fast:` → `direct:` + validator REQUIRED_PHRASES + sync-skeleton Step 5j migration for downstream. 4 logical commits. No behavior change. 482 ok / 0 fail.
- v1.65.0: Agent rigor improvements (3 internal-team-feedback items, one PR with 4 logical commits — dogfooded Fix 2). (1) Architecture Survey sub-step in develop-feature + implement-task Phase 1 — read 2-3 nearest existing impls, list patterns, FLAG architecture concerns; skip-if-trivial carve-out; developer skill matching rule. (2) Commit Granularity section in git-flow + new core-behavior bullet propagated to all 10 inline-rule files; validator REQUIRED_PHRASES extended. (3) implement-from-ticket Phase 2 expanded from 1 step to 4 mandatory sub-steps: existing-impl review, edge case enumeration, significant-change gate (>30 lines / public API / sacred → separate confirmation required), draft+present including Fix 1+2 result. 482 ok / 0 fail.

## Previously Completed
- v1.63.2: 3 silent bugs caught by code-review bot on Muslim-Pro-Android v1.63.1 sync PR. (A) `Skeleton Path.*\.` regex matched any dot in the value — all downstream projects triggered skeleton-only checks. Fixed: strict markdown table row match. (B) `.memory` / `--amend` / `merge` greps matched commit message text. `git commit -m "fix .memory mount"` silently bypassed enforcement. Fixed: strip `-m '...'` before structural checks, tighten patterns to syntactic context. (C) create-blueprint Final Step instructed updating .memory/ files that don't exist in a blueprint. Fixed: clarified memory updates target calling project's .memory/. A+B fixed across all 4 hook scripts. 472 ok.

## Previously Completed
- v1.63.1: sync-skeleton doc gaps. Step 5 (memory updates) now enumerates historical CONFIG.md field additions (v1.22 Supported Tools, v1.23 Last Skeleton Check, v1.49.0 Atlassian section, v1.57.0 External Platform Skills) so downstream agents know what to add when jumping past releases. Step 8 (session reload) now explicitly says to restart the AI tool when sync touched any hook config, with per-tool restart behavior documented. No logic changes. 472 ok, 0 fail.

## Previously Completed
- v1.63.0: Cartography refresh — memory-only. MAP.md architecture pattern + module registry updated for v1.60-v1.62.x reality (per-tool entry points enumerated; cursor/gemini/windsurf hook dirs expanded; copilot-hooks removed; new tool-specific stub dirs `.gemini/skills/`, `.cursor/rules/`, `.windsurf/workflows/`, `.github/prompts/`). SYMBOLS.md scripts/validate.py refreshed (5 new functions, 1 removed). RESUME Cartography State: new HEAD, coverage target ~430. `.agent` symlink documented as legacy compat (kept). 472 ok, 0 fail.

## Previously Completed
- v1.62.2: Windsurf hook scripts wrong I/O contract — silent allow bug. Pre-v1.62.2 sourced from `core/claude-hooks/` which reads `tool_input.command`; Windsurf nests as `tool_info.command_line`. COMMAND var was always empty → every commit/push silently allowed. Wrote 4 Windsurf-format scripts in `core/windsurf-hooks/`. Added pre_write_code event (plan-gate, matches other tools). stop-verify can't block post_cascade_response per docs — stderr+exit 0. Codex verified compatible with Claude — no changes. 472 ok, 0 fail.

## Previously Completed
- v1.62.1: Self-audit follow-up. v1.62.0 forgot to bump gemini-extension.json + .claude-plugin/plugin.json (stayed at 1.61.0). Bumped both to 1.62.1 (matching VERSION). Extended validator check_version_consistency to cover plugin manifests (regression-tested: it caught the drift before fix). Disambiguated setup-skeleton "same 3 hook scripts" text for Windsurf and Codex with explicit source paths + honest disclaimer about unverified I/O contracts. 472 ok, 0 fail.

## Previously Completed
- v1.62.0: Cross-tool discoverability bundle (Cursor, Windsurf, Copilot, Codex). Audited remaining tools against current 2026 docs. Cursor hooks were silently inactive since v1.22 (wrong path + invented matcher syntax + broken sessionStart) — fixed all three + wrote 4 Cursor-format scripts (Cursor I/O differs from Claude). Generated 50 per-file `.cursor/rules/<name>.mdc` (alwaysApply:false). Windsurf `stop` hook was silent no-op — replaced with `post_cascade_response`; generated 33 `.windsurf/workflows/<name>.md`. Copilot has no hooks concept — deleted `core/copilot-hooks/`; generated 33 `.github/prompts/<name>.prompt.md`. Codex verified working. Validator +3 parity checks (cursor/windsurf/copilot) via factored _flat_stub_parity. 470 ok, 0 fail.

## Previously Completed
- v1.61.0: Gemini CLI / Antigravity parity bundle (3 items): 50 stubs in `.gemini/skills/<name>/SKILL.md` so workflows are skill-discoverable to Gemini; `gemini-extension.json` + `.claude-plugin/plugin.json` bumped to v1.61.0; new `core/gemini-hooks/` with 4 JSON-contract hook scripts + settings.json template; setup-skeleton + sync-skeleton + validator updated. 354 ok, 0 fail.

## Previously Completed
- v1.60.0: Fix Claude Code skill discovery — root cause of "Claude misses all workflows." All 50 stubs migrated from `.claude/skills/<name>.md` (flat, silently ignored by Claude Code's loader) to `.claude/skills/<name>/SKILL.md` (directory, the spec-required format). setup-skeleton + sync-skeleton + validator updated. Downstream migration step added so existing projects auto-convert on next sync via `git mv`. Verified empirically: all 50 skills now appear in the available-skills list.

## Previously Completed
- v1.59.2: Suppress misleading `fatal:` git stderr. `install-agent.sh` memory pull and `sync-skeleton` Step 0 skeleton self-update both redirect `git pull` stderr to `/dev/null`, matching the pattern already used in session-start and pre-memory-push.sh. The `||` fallback still prints the friendly warning. setup-skeleton instruction text also updated. Surfaced by v1.59.1 dogfood test.

## Previously Completed
- v1.59.1: Auto-link external skills on session-start. New Step 1b detects missing symlinks (manifest in `.agents/skills/.gitignore`) and runs `install-agent.sh` once (idempotent). sync-skeleton Step 7 PR body gained accurate post-merge teammate instructions. Replaces the manual "remember to run install-agent.sh" friction surfaced during a downstream sync.
- v1.59.0: Canonical skeleton location at `~/.agentskel/skeleton/`. setup-skeleton and sync-skeleton auto-resolve + auto-update the skeleton source — no "where is your agentskel clone?" prompt for new users.
- v1.58.0: Shared external skills store at `~/.agentskel/skills/`. Projects get gitignored symlinks. New `core/external-skills.yml` manifest (adding packs requires only a YAML entry). New `update-external-skills` workflow. sync-skeleton Step 4d migrates old-style installs automatically. install-agent.sh recreates symlinks on clone via `.gitignore` manifest.
- v1.57.3: setup-skeleton Step 9c install verification gate — tightened wording so agents don't flip `External Platform Skills` flag to `installed` without a confirming filesystem scan.
- v1.57.2: setup-skeleton step ordering fix (Step 9c moved before git commit) + `gh repo edit --default-branch` added after ai-memory push (pin GitHub default branch on brand-new repos).

## Previously Completed
- v1.57.0: External platform skills (Android, reference-don't-vendor). docs/PLATFORM-SKILLS.md, setup-skeleton Step 9c, sync-skeleton Step 4d (30-day refresh cadence + 3-option prompt + declined flag), CONFIG.md fields (External Platform Skills, Last External Skills Check), developer/SKILL.md pointer, validator distinguishes first-party vs third-party for stub + catalog parity. Also fixed pre-existing README v1.55.4 + Skeleton Version v1.50.0 drift. PR #37 merged.

## Previously Completed
- v1.55.0: Post-sync workflow/skill triage via affected: field. CHANGELOG entries for skeleton now include affected: names. sync-skeleton Step 4d + Final Step triage. task-completion + checklist updated.

## Previously Completed
- v1.54.2: Workflow plan gate strengthening. "Concerns ≠ plan" definition added to develop-feature, implement-task, fix-tech-debt, refactor-code. Missing approval gate added to debug-issue before Phase 4. 10 workflow files changed.

## Previously Completed
- v1.54.1: agentskills.io Gaps 1+2+4 — license: MIT (all SKILL.md), compatibility (skill-authoring), task-completion/references/, skill-authoring guide updated. Gap 5 N/A.
- v1.54.0: agentskills.io Gap 3 — multi-line YAML description support. validate.py _extract_description(), 1024-char limit, pre-commit hook, skill-authoring, sync-skeleton Step 4c.

## Previously Completed
- v1.53.1: Fix session-start not triggered post-setup (folded into Final Step). Add post-merge cleanup to git-flow (branch -d, remote prune, RESUME update).
- v1.35-v1.36: Pre-commit hook worktree detection fix, sync-skeleton cd .memory directory bleed fix.
- v1.34: Native-first rule delivery + deterministic enforcement hooks. .claude/rules/ auto-load, AGENTS.md inline, condensed configs, pre-commit hook, 10 skill-wiring gaps fixed. PR #31 merged.
- v1.31: refactor-code workflow (4-phase safe restructure). CSO description fixes (systematic-debugger, domain-expert, task-planner wired into develop-feature). Session-start mandate added directly to all tool config files and templates (CLAUDE.md, GEMINI.md, Cursor, Copilot, Windsurf) — was only in AGENTS.md which tools read lazily. sync-skeleton propagates fix to downstream projects.

## Next Task
- (none)

## Session Notes
- **feat/v1.68.0-batch — items 3-6 are lost.** The branch carries 2 finished commits (item 1: Autopilot ↔ Claude Code Auto Mode composition in docs/AUTONOMY-MODES.md; item 2: CONTRIBUTING.md self-sync refresh, 6 skill + 8 workflow locations, surfaced by PR #55 friction). Items 3-6 were referenced by number only and never recorded — not in BACKLOG, Session Notes, TECH_DEBT, any commit, the reflog, or a PR (none was ever opened). Searched 2026-09-23; unrecoverable from the repo. Tracked as BL-001.
- **Memory had gone uncommitted for ~3 months.** At the 2026-09-22 session start, the committed RESUME.md was still at v1.64.0/IDLE (timestamp 2026-06-07) while the working tree held unrecorded entries through v1.67.0. Those were swept into commit 9da9381 rather than being surfaced first — session-start Step 7 was run against the main repo's git status but not the `.memory` worktree's. **Check `git -C .memory status` at session start, not just `git status`.**

## Context Notes (Persistent)
- agentskel is the skeleton repo itself — Skeleton Path = `.` in CONFIG.md
- `.agents/` contains copies (not symlinks) of core/ and roles/dev/ files, synced via sync-skeleton
- MASTER_PLAN.md tracked in git since v1.6; MAINTAIN_MASTER_PLAN.md is gitignored (private maintenance checklist)
- roles/devops/ is a placeholder (not implemented)
- CONFIG.md Skeleton Version is tracked in `.memory/CONFIG.md` (currently 1.59.2 as of 2026-06-03)
- RULES.md now holds project context + project rules only (behavioral rules in .agents/rules/)
- CONFIG.md has Description field for project identity (moved from RULES.md in v1.18)
- v1.19: All operational timestamps use ISO 8601 UTC format (YYYY-MM-DDTHH:MMZ)
- v1.20: Cartographer indexes ADR sections into MAP.md (step 6b)
- v1.21: AGENTS.md is the universal entry point (AGENTS.md open standard, Linux Foundation). CLAUDE.md/GEMINI.md are thin wrappers. One canonical source (.agents/ + .memory/), many entry points.
- v1.22: Tool configs are opt-in via Supported Tools field. Native thin wrappers for Cursor/Copilot/Windsurf. Only AGENTS.md is unconditional.
- v1.23: Session reload triggers — session-start re-executes after sync, setup, or 24h staleness.
- v1.24: Skill authoring guide (meta-skill) + CSO descriptions for 11 workflows.
- v1.25: Rationalization resistance tables + subagent-dispatch skill with prompt templates.
- v1.26: Plugin-based install (Claude Code, Cursor, Gemini CLI) + session-start hook + README simplification.
- v1.27: Renamed senior-developer→developer. Extracted skeleton checklist from task-completion.
- v1.28: Platform trimming gate in sync-skeleton (Step 4b). Caught by PR review on Muslim-Pro-Android.

- v1.29: All named functions in SYMBOLS + module-based split (5+ modules) + codebase-navigator skill.
- v1.30: brainstorm-feature + debug-issue workflows. TDD, systematic-debugger, using-git-worktrees skills.
- v1.31-v1.33: refactor-code workflow, CSO sharpening, session-start mandate in all tool configs, VERSION bump in skeleton checklist.
- v1.34: Native-first rule delivery (.claude/rules/ auto-load, AGENTS.md inline, condensed configs). Deterministic pre-commit hook. 10 skill-wiring gaps fixed.

## Cartography State
- Last indexed commit: 4537ff49e0f1c5e59f613de3757c4170742d0eb4
- Last indexed date: 2026-06-07
- Coverage target: ~430 source files (.md, .sh, .py, .yml, .json, .mdc, .template; excluding .git/ and .memory/). Big jump from previous 262 — driven by v1.60-v1.62 generating per-tool stub/workflow/prompt directories.
- Symbols format: single (SYMBOLS.md holds all symbols directly — agentskel itself has few code symbols beyond scripts/validate.py)
- [x] core/memory (18 files)
- [x] core/rules (2 files)
- [x] core/skills (9 directories)
- [x] core/claude-rules (3 files), core/claude-hooks (5 files)
- [x] core/cursor-hooks (5 files — 4 scripts + hooks.json; new scripts in v1.62.0)
- [x] core/gemini-hooks (5 files — 4 scripts + settings.json; **new directory in v1.61.0**)
- [x] core/windsurf-hooks (5 files — 4 scripts + hooks.json; new scripts in v1.62.2)
- [x] core/codex-hooks (1 file — hooks.json; scripts sourced from core/claude-hooks/)
- [x] core/copilot-hooks **REMOVED in v1.62.0** (Copilot has no hooks concept)
- [x] core/workspace-templates (7 files)
- [x] core/ root (8 files — entry-point + native-config templates + condensed-rules.md + external-skills.yml)
- [x] roles/dev/workflows (33 files)
- [x] roles/dev/skills (8 directories)
- [x] roles/dev/standards (7 files), roles/dev/prompts (8 files), roles/devops (1 placeholder)
- [x] .agents/ (60 installed copies — 17 skills, 33 workflows, 3 rules, 7 standards)
- [x] .claude/skills/ (50 stubs, **directory layout `<name>/SKILL.md`** since v1.60.0)
- [x] .claude/rules/ (3 files), .claude/hooks/ (4 scripts + settings.json)
- [x] .claude-plugin/ (2 files — plugin.json, marketplace.json; version tracks agentskel)
- [x] .gemini/skills/ (50 stubs — **new in v1.61.0**)
- [x] .cursor/rules/ (51 .mdc files — 1 always-on `agentskel.mdc` + 50 per-name with `alwaysApply: false`; **expanded in v1.62.0**)
- [x] .cursor/hooks.json (workspace root, **moved from `.cursor/hooks/hooks-cursor.json` in v1.62.0** — old path was silently inactive)
- [x] .windsurf/rules/ (1 file — agentskel.md)
- [x] .windsurf/workflows/ (33 files — **new in v1.62.0**, slash-invokable)
- [x] .windsurf/hooks.json (workspace root)
- [x] .github/copilot-instructions.md
- [x] .github/prompts/ (33 .prompt.md files — **new in v1.62.0**, Copilot slash commands)
- [x] .github/CODEOWNERS
- [x] docs/ (4 files)
- [x] scripts/ (2 files — install-agent.sh, validate.py with 10 deterministic checks)
- [x] gemini-extension.json (version tracks agentskel)
- [x] Root files (VERSION, CHANGELOG.md, README.md, MASTER_PLAN.md, MAINTAIN_MASTER_PLAN.md, AGENTS.md, CLAUDE.md, GEMINI.md, CONTRIBUTING.md, INSTALL.md, LICENSE, .gitignore, .claudeignore) + `.agent` symlink (legacy compat)
- Coverage gate passed — all top-level directories under git tracking accounted for. 0 unprocessed.
- Note: this was a v1.63.0 cartography refresh that updates module registry + cartography state after the v1.60-v1.62.x cross-tool work (5 releases of structural changes). SYMBOLS.md scripts/validate.py section also updated (5 new functions, 1 removed). Not a full per-file re-index — deferred to a future cartographer run when justified.

## Timestamp (UTC)
- 2026-12-03T00:30Z
