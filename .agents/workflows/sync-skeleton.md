---
name: sync-skeleton
description: When skeleton version in CONFIG.md is behind the current agentskel VERSION. Run by tech lead to apply upstream skeleton improvements to a project. Changes go through a PR — never directly to the default branch.
---

# Sync Skeleton

## Authorization

This workflow may only be run by the **project tech lead** or **project owner**.
If you are not sure whether the current user is authorized, ask before proceeding.

---

## When to Run

- At session start, if the `Skeleton Version` in `.memory/CONFIG.md` differs
  from the current skeleton version — surface the gap to the user and
  offer to run this workflow
- When a tech lead or project owner explicitly requests a skeleton sync

---

## Pre-Flight Checks

1. Confirm the current user is the project tech lead or project owner.
2. Confirm `git status` is clean — no uncommitted changes on the default branch.
3. Resolve the skeleton location — follow this order:
   - Check `.memory/CONFIG.md` for a `Skeleton Path` field. If set and the path exists on disk — use it as `[SKELETON_PATH]`.
   - If not set, check `$CLAUDE_PLUGIN_ROOT` — if set and contains a `VERSION` file, use it.
   - If not set, check `~/.agentskel/skeleton/` — if it exists and contains a `VERSION` file, use it.
   - If not set, probe `../agentskel` (legacy fallback).
   - If **no local path is found** — clone to the canonical location automatically:
     ```bash
     git clone https://github.com/ahmadulhoq/agentskel ~/.agentskel/skeleton
     ```
     If the clone fails (no network, auth error) — stop and report. The user must resolve connectivity before continuing.
   - Once `[SKELETON_PATH]` is resolved, if it is `~/.agentskel/skeleton/` — pull latest before reading:
     ```bash
     git -C ~/.agentskel/skeleton pull --ff-only origin main 2>/dev/null || echo "Warning — could not update skeleton. Using local copy."
     ```
   - If `[SKELETON_PATH]` was not stored in `CONFIG.md`, offer to save it now.
4. Read the current skeleton version from `[SKELETON_PATH]/VERSION`.
5. Read the project's recorded version from `.memory/CONFIG.md` (`Skeleton Version` field).
6. If `.memory/CONFIG.md` does not exist, the project is on a pre-v3.5 setup. Note this — a migration step is required (see Step 5b).
7. If versions match — no sync needed. Confirm to the user and stop.

---

## Step 0 — Self-Update

**Before processing any changes, update this workflow itself.**

The sync-skeleton workflow may have changed in the new skeleton version. If
the project's copy is outdated, it may reference wrong paths or miss migration steps.

1. Read the latest `sync-skeleton.md` from the skeleton:
   - Local: `[SKELETON_PATH]/roles/dev/workflows/sync-skeleton.md`
   - GitHub: `gh api repos/[ORG]/[SKELETON_REPO]/contents/roles/dev/workflows/sync-skeleton.md --jq '.content' | base64 -d`
2. Compare it to the project's `.agents/workflows/sync-skeleton.md`.
3. If they differ:
   - Copy the new version into `.agents/workflows/sync-skeleton.md`
   - **Re-read the updated workflow and continue from Step 1** using the new instructions.
   - This ensures migration steps, path references, and logic are current.
4. If they match — continue to Step 1.

> **Why this matters:** The sync workflow references skeleton paths to locate templates.
> If those paths changed (e.g. a structural reorganization), the old workflow would fail.
> Self-updating first prevents this chicken-and-egg problem.

---

## Step 1 — Identify Changes

1. Read `[SKELETON_PATH]/CHANGELOG.md`.
2. Extract all entries **after** the project's recorded version up to and including
   the current version (e.g. if project is on 1.2 and skeleton is at 1.5, extract
   entries for 1.3, 1.4, and 1.5).
3. Present the full list of changes to the user — one line per item, grouped by version.

---

## Step 2 — Classify Each Change

For each change listed, ask the user to decide:

| Option | Meaning |
|--------|---------|
| **Apply** | Adopt as-is — copy the updated template/rule/workflow into the project's `.agents/` or `.memory/` files |
| **Adapt** | Apply with platform-specific modifications — use the updated logic but replace generic references with project-specific commands/paths |
| **Skip** | Not applicable to this project — document as a known deviation so it is not flagged again |

Record the decisions. Do not apply any changes until all items are classified and the
user has confirmed the full list.

---

## Step 3 — Create the Sync Branch

```bash
git checkout [DEFAULT_BRANCH]
git pull origin [DEFAULT_BRANCH]
git checkout -b chore/sync-skeleton-v[CURRENT_VERSION]
```

All project file changes (`.agents/`, `CLAUDE.md`, `CODEOWNERS`, etc.) happen on
this branch. The `.memory/` (ai-memory) branch is handled separately in Step 5.

---

## Step 4 — Apply Changes to Project Files

Apply all **Apply** and **Adapt** decisions:

- Updated workflow templates: `.agents/workflows/`
- Updated rule templates: `.agents/rules/` and `.claude/rules/` (if `claude` in Supported Tools)
- Updated standard templates: `.agents/standards/`
- Updated skill templates: `.agents/skills/`
- Updated enforcement hooks: `.claude/hooks/` (if `claude` in Supported Tools)
- Updated `AGENTS.md` template: project root `AGENTS.md` (regenerate skill/workflow catalogs from frontmatter — same logic as setup-skeleton Step 5d)
- Updated `CLAUDE.md` template: project root `CLAUDE.md` (only if `claude` in Supported Tools)
- Updated `GEMINI.md` template: project root `GEMINI.md` (only if `antigravity` in Supported Tools)
- Updated native tool configs (only for tools listed in `Supported Tools` in `.memory/CONFIG.md`): `.cursor/rules/agentskel.mdc`, `.github/copilot-instructions.md`, `.windsurf/rules/agentskel.md`
- Updated `CODEOWNERS` pattern: `.github/CODEOWNERS`

Read individual template files from the appropriate `[SKELETON_PATH]` directory:
- Memory templates: `[SKELETON_PATH]/core/memory/[FILENAME]`
- Rules: `[SKELETON_PATH]/core/rules/[FILENAME]`
- Procedural skills: `[SKELETON_PATH]/core/skills/[SKILL_NAME]/SKILL.md`
- Domain skills: `[SKELETON_PATH]/roles/dev/skills/[SKILL_NAME]/SKILL.md`
- Workflows: `[SKELETON_PATH]/roles/dev/workflows/[FILENAME]`
- Standards: `[SKELETON_PATH]/roles/dev/standards/[FILENAME]`
- Entry point templates: `[SKELETON_PATH]/core/AGENTS.md.template`, `[SKELETON_PATH]/core/CLAUDE.md.template`, `[SKELETON_PATH]/core/GEMINI.md.template`
- Native tool config templates: `[SKELETON_PATH]/core/cursor-rule.mdc.template`, `[SKELETON_PATH]/core/copilot-instructions.md.template`, `[SKELETON_PATH]/core/windsurf-rule.md.template`

For each **Adapt** change, note the platform-specific modification made alongside the
standard template change.

For each **Skip**, do not modify the file — record only (Step 6 handles this).

### Step 4b — Platform Trimming (MANDATORY)

After copying updated files, trim platform-specific content that does not belong to
this project. Read `Platform` from `.memory/CONFIG.md`.

**Files to check:** All files in `.agents/skills/` and `.agents/standards/` that
contain `<!-- PLATFORM: X -->` markers.

**Procedure:**
1. For each `<!-- PLATFORM: X -->` / `<!-- END PLATFORM: X -->` block where X is
   NOT this project's platform: **remove the entire block** (opening comment,
   content, closing comment).
2. For blocks where X IS this project's platform: **keep the content but strip
   the comment markers** so the file reads cleanly.
3. Keep all unmarked (universal) content unchanged.

**Known files with platform markers:**
- `.agents/skills/developer/SKILL.md`
- `.agents/skills/code-reviewer/SKILL.md`
- `.agents/skills/test-engineer/SKILL.md`
- `.agents/standards/ARCHITECTURE.md`
- `.agents/standards/STYLE_GUIDE.md`
- `.agents/standards/DEPENDENCY_MANAGEMENT.md`
- `.agents/workflows/cut-release.md`

**Gate:** Do not proceed to Step 5 until all non-platform sections are removed.
Verify by searching for `<!-- PLATFORM:` — the only remaining markers should be
for this project's platform (and those should have their comment tags stripped).

---

### Step 4c — Refresh tool-specific stubs and enforcement hooks

**Skip stub regeneration entirely if neither `claude` nor `antigravity` is in Supported Tools.**

After updating `.agents/` sources in Step 4, refresh the derived artifacts so they reflect the new source content. Setup-skeleton generates these on first install; sync must refresh them, or downstream projects keep stale stubs and hooks.

#### `.claude/skills/` refresh (Claude Code) — only when `claude` in Supported Tools

Stubs use directory layout — `.claude/skills/<name>/SKILL.md`; same logic as setup-skeleton Step 5b:

1. **Pre-step — migrate legacy flat layout if present.** Pre-v1.60.0 stubs lived at `.claude/skills/<name>.md` (flat). Claude Code's loader silently ignores that layout. For each flat `.claude/skills/<name>.md` file (excluding `.gitignore`):
   - `mkdir -p .claude/skills/<name>` then `git mv .claude/skills/<name>.md .claude/skills/<name>/SKILL.md`
   - Use `git mv` (not plain `mv`) so the migration is tracked as a rename in the PR diff.
2. For each `.agents/skills/*/SKILL.md` and `.agents/workflows/*.md`, regenerate `.claude/skills/<name>/SKILL.md` with the current frontmatter `description`. Use YAML-aware extraction (handle both single-line values and multi-line folded scalars `>`); normalize to a single line in the stub (join continuation lines with spaces). The `_extract_description()` function in `scripts/validate.py` is the reference implementation. Stub body: `Read and follow the full [skill|workflow] at \`[source path]\`.`
3. **Orphan detection:** list existing `.claude/skills/<name>/` directories whose corresponding source was renamed or removed in Step 4 (and which aren't third-party / external pack skills). Delete each orphan directory and report it to the user.
4. Report the net change: N stubs migrated from flat layout, M stubs regenerated, K stubs added, L orphans deleted.

#### `.gemini/skills/` refresh (Gemini CLI / Antigravity) — only when `antigravity` in Supported Tools

Stubs use the same agentskills.io directory layout — `.gemini/skills/<name>/SKILL.md`. Gemini reads `.agents/skills/` directly as an alias, so first-party skills already in `.agents/skills/` don't need stubs — but workflows in `.agents/workflows/` are not auto-discovered by Gemini, so they need `.gemini/skills/<workflow>/SKILL.md` stubs.

1. For each `.agents/skills/*/SKILL.md` and `.agents/workflows/*.md`, regenerate `.gemini/skills/<name>/SKILL.md` using the same logic and stub body format as the Claude refresh above. (Yes, both tools get stubs for first-party skills too — keeps the generator symmetric and the tools-list explicit.)
2. **Orphan detection:** same logic as the Claude refresh. Delete `.gemini/skills/<name>/` directories whose source was renamed or removed.
3. Report the net change.

#### `.cursor/rules/<name>.mdc` refresh (Cursor) — only when `cursor` in Supported Tools

Cursor reads per-file rules at `.cursor/rules/*.mdc`. For workflow discoverability, generate one rule per skill and workflow with `alwaysApply: false` (agent-requested by description).

1. Preserve the existing always-on `.cursor/rules/agentskel.mdc` (core rules).
2. For each `.agents/skills/*/SKILL.md` and `.agents/workflows/*.md`, regenerate `.cursor/rules/<name>.mdc` (same logic as setup-skeleton Step 5b1a).
3. Orphan detection: delete `.cursor/rules/<name>.mdc` (not `agentskel.mdc`) whose source was renamed/removed.

#### `.windsurf/workflows/<name>.md` refresh (Windsurf) — only when `windsurf` in Supported Tools

Windsurf has first-class workflows at `.windsurf/workflows/<name>.md`, invoked via `/<name>`.

1. For each `.agents/workflows/*.md`, regenerate `.windsurf/workflows/<name>.md` (same logic as setup-skeleton Step 5b1b).
2. Orphan detection: delete `.windsurf/workflows/<name>.md` whose source was removed.

#### `.github/prompts/<name>.prompt.md` refresh (Copilot) — only when `copilot` in Supported Tools

Copilot's prompt files at `.github/prompts/*.prompt.md`.

1. For each `.agents/workflows/*.md`, regenerate `.github/prompts/<name>.prompt.md` (same logic as setup-skeleton Step 5b1c).
2. Orphan detection: delete `.github/prompts/<name>.prompt.md` whose source was removed.

#### Refresh enforcement hooks — for each tool in Supported Tools, re-copy the latest scripts from `[SKELETON_PATH]/core/*-hooks/`:

| Tool | Hook scripts | Settings/config |
|---|---|---|
| `claude` | `.claude/hooks/` — `run` (the dispatcher; `chmod +x` it — the `*.sh` globs do not match it), `pre-bash-safety.sh`, `pre-commit-check.sh`, `pre-memory-push.sh`, `pre-edit-check.sh`, `stop-verify.sh` | `.claude/settings.json`; and **always overwrite** `.claude/settings.headless.json` + `settings.headless.README.md` — unlike the other settings files they carry no project-specific entries, and a project whose CI points at a stale finder command keeps it otherwise |
| `antigravity` | `.gemini/hooks/` — same 4 (Gemini-format: JSON stdin/stdout, `BeforeTool`/`AfterAgent` events) | `.gemini/settings.json` |
| `cursor` | `.cursor/hooks/` — same 4 (Cursor-format: `command` at stdin root, JSON `{permission,user_message,agent_message}` on stdout) | **`.cursor/hooks.json`** at workspace root (NOT `.cursor/hooks/`) |
| `windsurf` | `.windsurf/hooks/` — 4 scripts from `core/windsurf-hooks/` (Windsurf-format: reads `tool_info.command_line` / `tool_info.file_path` from stdin; exit-code based) | `.windsurf/hooks.json` at workspace root; uses `pre_run_command` / `pre_write_code` / `post_cascade_response` |
| `copilot` | none — Copilot has no hooks concept | none |
| `codex` | `.codex/hooks/` — same 3 | `.codex/hooks.json` |

Every tool's hook directory except Copilot's also gets `core/claude-hooks/run` — the dispatcher every config entry invokes (v1.69.1) — which must be copied **and `chmod +x`'d by name** on every refresh, since a dispatcher that is stale, missing or non-executable makes every hook in that tool silently not run. It also gets the destructive-command hook (v1.69.0): for `claude`, `pre-bash-safety.sh` + `pre-bash-heredocs.py` + `pre-bash-commands.py` from `core/claude-hooks/`; for every other tool, that tool's wrapper `core/<tool>-hooks/pre-bash-safety.sh` plus `core/claude-hooks/pre-bash-safety.sh` installed as `pre-bash-safety-engine.sh` and the same two helpers. See Step 5n.

Every tool's hook directory except Copilot's also gets `check-skill-descriptions.py`, copied from `core/claude-hooks/` (one source for all tools, since v1.68.0).

**Pre-v1.62.0 migrations (apply once during sync):**

- Cursor: if `.cursor/hooks/hooks-cursor.json` exists, `git rm` it and copy the new file to `.cursor/hooks.json` (workspace root). The old path was silently inactive — Cursor reads `.cursor/hooks.json`.
- Cursor: re-copy scripts from `core/cursor-hooks/` (not `core/claude-hooks/` — pre-v1.62.0 setup-skeleton sourced from the wrong directory).
- Windsurf: re-copy `.windsurf/hooks.json` — `stop` event is now `post_cascade_response`. Pre-v1.62.0 `stop` hook was a silent no-op.
- Copilot: if `.github/hooks/` exists, `git rm` the directory. Copilot has no hooks concept; these files never executed.

**Pre-v1.62.2 Windsurf migration (apply once during sync):**

- Windsurf: re-copy scripts from `core/windsurf-hooks/` (not `core/claude-hooks/`). Pre-v1.62.2 setup-skeleton sourced from `core/claude-hooks/`, which reads `tool_input.command` — but Windsurf sends `tool_info.command_line`. Result: the `COMMAND` variable was always empty, and `pre-commit-check.sh` / `pre-memory-push.sh` silently allowed every commit and push. Force-overwrite the four scripts in `.windsurf/hooks/` with the new versions.
- Windsurf: re-copy `.windsurf/hooks.json` to pick up the new `pre_write_code` event wiring (`pre-edit-check.sh` plan-gate reminder).

Run `chmod +x` on each copied script. Do not overwrite the per-tool settings/hooks JSON unless adopting the v1.62.0 migration — the user may have merged project-specific entries. If the skeleton's settings template has new fields not in the project copy, merge only the new fields.

**Gate:** Do not proceed to Step 5 until stubs, workflows, prompts, and hook scripts match `[SKELETON_PATH]/core/*-hooks/` and `[SKELETON_PATH]/.{cursor,windsurf,github}/` byte-for-byte (run `diff` to verify).

---

### Step 4d — External platform skills (refresh / re-suggest)

Read `[SKELETON_PATH]/core/external-skills.yml` for the full pack registry.
For each pack where `platform_match` matches the project's `Platform`:

**Migration — old-style install detection (run once, before reconcile):**

Scan `.agents/skills/*/SKILL.md` for entries with `metadata.author: [pack.author_tag]`
where the parent directory is a **real directory** (not a symlink). This indicates a
pre-v1.58.0 install where skills landed directly in the project.

For each such real directory (e.g. `.agents/skills/r8-analyzer/`):
1. Create `~/.agentskel/skills/[pack.id]/` if it doesn't exist.
2. Move the directory to the shared store:
   ```bash
   mv .agents/skills/[skill-dir] ~/.agentskel/skills/[pack.id]/[skill-dir]
   ```
3. Replace with a symlink:
   ```bash
   ln -sfn ~/.agentskel/skills/[pack.id]/[skill-dir] .agents/skills/[skill-dir]
   ```
4. Append `[skill-dir]` to `.agents/skills/.gitignore` (create if missing; avoid duplicates).

After migrating all dirs for this pack, commit the `.gitignore` change:
```bash
git add .agents/skills/.gitignore
git commit -m "chore: migrate [pack.name] to shared store (~/.agentskel/skills/)"
```

If any move fails (permission error, disk full), stop and report — do not leave a
partially migrated state. The original dirs are safe until the move succeeds.

**Reconcile shared store with CONFIG flag** (after migration):
- Scan `~/.agentskel/skills/[pack.id]/*/SKILL.md` for `metadata.author: [pack.author_tag]`.
- Scan finds skills + flag is `(empty)` → set flag to `installed`, set `Last External Skills Check` to now.
- Scan finds nothing + flag is `installed` → shared store missing or emptied. Set flag to `(empty)`.
- Verify symlinks in `.agents/skills/` are valid (not broken). Recreate broken ones.

**Then act per state:**

| State | Action |
|---|---|
| `installed` and `Last External Skills Check` <30 days ago | Skip silently. |
| `installed` and `Last External Skills Check` >=30 days ago | Run the **`update-external-skills`** workflow. |
| `(empty)` | Re-suggest install using the same prompt as setup-skeleton Step 9c (y/n/d). On `y`: run **`update-external-skills`**. |
| `declined` | Skip silently. |

---

### Step 4e — Record updated workflows and skills for post-sync triage

From the CHANGELOG entries identified in Step 1, collect all `affected:` line values
across every **applied** entry (skip Skipped entries). These name the workflows and
skills that were updated in this sync.

Write a single entry to `.memory/RESUME.md` Session Notes:
```
SYNC PENDING TRIAGE: develop-feature, debug-issue, task-completion, ...
```

If no `affected:` lines were found in any applied entry, write:
```
SYNC PENDING TRIAGE: none
```

Do not clear or act on this entry yet — it is resolved in the Final Step after
all other sync work is complete.

---

## Step 5 — Update Agent Memory (ai-memory branch)

These changes go directly to the ai-memory branch — no PR required.

> **Important:** Use `git -C .memory` for all memory operations. Do NOT `cd .memory` —
> the Bash tool persists working directory between calls, which causes subsequent
> commands (e.g. `gh pr create`) to run from inside `.memory/` on the wrong branch.

Apply any memory file template updates (e.g. new sections in `RULES.md`,
updated `VERSIONS.md` schema). Then:

1. Update `.memory/CONFIG.md` — Operational Config:
   - Set `Skeleton Version` to `[CURRENT_VERSION]`
   - Update `Last Skeleton Check` to today's date
   - Add any **Skip** entries to the Intentional Deviations section (add this section
     at the bottom of CONFIG.md if it doesn't exist yet)
   - **Apply field additions from any release the project is jumping past.** Compare the project's existing `.memory/CONFIG.md` row set against `[SKELETON_PATH]/core/memory/CONFIG.md`. Any field in the template that doesn't yet exist in the project's CONFIG.md should be added with its template default. Historical additions to be aware of (the agent should still diff the template, not rely on this list):
     - v1.22: `Supported Tools`
     - v1.23: `Last Skeleton Check`
     - v1.49.0: Atlassian Integration section (`Jira Site`, `Jira Project Key`, `Confluence Space Key`, parents)
     - v1.57.0: `External Platform Skills`, `Last External Skills Check`

2. Commit and push:
```bash
git -C .memory add -A
git -C .memory commit -m "sync to skeleton v[CURRENT_VERSION]"
git -C .memory push origin ai-memory
```

---

## Step 5c — Migration: v1.20 to v1.21 (AGENTS.md universal entry point)

Skip this step if the project is already on skeleton v1.21+.

If the project's recorded skeleton version is < 1.21, the following one-time
migration is required:

1. Generate `AGENTS.md` in the repo root using the setup-skeleton Step 5d logic:
   - Read `[SKELETON_PATH]/core/AGENTS.md.template`
   - Replace `[APP_NAME]` and `[PLATFORM]` tokens (read from `.memory/CONFIG.md`)
   - Generate `[SKILLS_CATALOG]` from `.agents/skills/*/SKILL.md` YAML frontmatter
   - Generate `[WORKFLOWS_CATALOG]` from `.agents/workflows/*.md` YAML frontmatter
2. Update `CLAUDE.md` from `[SKELETON_PATH]/core/CLAUDE.md.template` (now a thin
   wrapper referencing AGENTS.md). Replace `[APP_NAME]` and `[PLATFORM]`.
3. Update `GEMINI.md` from `[SKELETON_PATH]/core/GEMINI.md.template` (now a thin
   wrapper referencing AGENTS.md). Replace `[APP_NAME]` and `[PLATFORM]`.

Include `AGENTS.md`, `CLAUDE.md`, and `GEMINI.md` in the Step 6 commit.

---

## Step 5d — Migration: v1.21 to v1.22 (Supported Tools + native tool configs)

Skip this step if the project is already on skeleton v1.22+.

If the project's recorded skeleton version is < 1.22, the following one-time
migration is required:

1. Add the `Supported Tools` field to `.memory/CONFIG.md` Operational Config table.
   Populate it by detecting which tool configs already exist:
   - `claude` — if `CLAUDE.md` exists in repo root
   - `antigravity` — if `GEMINI.md` or `.agent` exists in repo root
   - `codex` — if the user confirms they use Codex CLI
   Ask the user if they want to add support for any additional tools: `cursor`, `copilot`, `windsurf`.

2. For each newly added tool, create the native config:
   - **Cursor** (if `cursor` added) — create `.cursor/rules/agentskel.mdc` from
     `[SKELETON_PATH]/core/cursor-rule.mdc.template`. Replace `[APP_NAME]`.
   - **Copilot** (if `copilot` added) — create `.github/copilot-instructions.md` from
     `[SKELETON_PATH]/core/copilot-instructions.md.template`. Replace `[APP_NAME]` and
     `[PLATFORM]`. If `.github/copilot-instructions.md` already exists (user-created),
     do not overwrite — notify the user and skip.
   - **Windsurf** (if `windsurf` added) — create `.windsurf/rules/agentskel.md` from
     `[SKELETON_PATH]/core/windsurf-rule.md.template`. Replace `[APP_NAME]`.

Include any new tool config files in the Step 6 commit.

---

## Step 5e — Migration: v1.25 to v1.26 (plugin-based skeleton resolution)

Skip this step if the project is already on skeleton v1.26+.

If the project's recorded skeleton version is < 1.26, the following one-time
migration is required:

1. In `.agents/skills/session-start/SKILL.md` Step 4, update the skeleton version
   resolution chain from:
   `Skeleton Path in CONFIG.md → ../agentskel → GitHub fetch fallback`
   to:
   `Skeleton Path in CONFIG.md → $CLAUDE_PLUGIN_ROOT → ../agentskel → GitHub fetch fallback`

2. In `.agents/workflows/setup-skeleton.md` Step 1, update the `Skeleton path on disk`
   input to include: "If `$CLAUDE_PLUGIN_ROOT` is set and contains a `VERSION` file, use it."

3. In `.agents/workflows/sync-skeleton.md` Pre-Flight step 3, add `$CLAUDE_PLUGIN_ROOT`
   check between CONFIG.md and `../agentskel` in the resolution chain.

4. In `.agents/workflows/check-skeleton.md` Step 1, add `$CLAUDE_PLUGIN_ROOT`
   check between CONFIG.md and `../agentskel` in the resolution chain.

Include these changes in the Step 6 commit.

---

## Step 5f — Migration: v1.26 to v1.27 (skill rename + task-completion extraction)

Skip this step if the project is already on skeleton v1.27+.

If the project's recorded skeleton version is < 1.27, the following one-time
migration is required:

1. Rename the `developer` skill (formerly `senior-developer`):
   ```bash
   mv .agents/skills/senior-developer .agents/skills/developer
   mv .claude/skills/senior-developer.md .claude/skills/developer.md
   ```
   Update the `name:` field in `.agents/skills/developer/SKILL.md` frontmatter
   from `senior-developer` to `developer`.
   Update the path in `.claude/skills/developer.md` to point to `.agents/skills/developer/SKILL.md`.

2. Update all references to `senior-developer` in:
   - `AGENTS.md` catalog table
   - `.agents/workflows/develop-feature.md`, `fix-tech-debt.md`, `implement-task.md`
   - Any project-specific files that reference the skill by name

3. Replace `task-completion` Steps 5-5d with the new Step 5 that references
   `skeleton-contribution-checklist.md`. Copy the new checklist file from
   `[SKELETON_PATH]/core/skills/task-completion/skeleton-contribution-checklist.md`
   to `.agents/skills/task-completion/`.

Include these changes in the Step 6 commit.

---

## Step 5g — Migration: v1.28 to v1.29 (module-based symbols + all named functions)

Skip this step if the project is already on skeleton v1.29+.

If the project's recorded skeleton version is < 1.29, the following one-time
migration is required:

1. **Symbols scope change:** SYMBOLS.md now indexes all named functions (public,
   internal, private, protected) — not just public. The existing index is incomplete.

2. **Split mode (if project has 5+ modules in MAP.md):**
   - Create `.memory/symbols/` directory
   - Split each `## Module Name` section from SYMBOLS.md into its own
     `symbols/[module-name].md` file
   - Rewrite SYMBOLS.md as a lightweight index:
     ```
     | Module | Classes | Functions | File |
     |--------|---------|-----------|------|
     | [name] | [count] | [count]   | symbols/[name].md |
     ```

3. **Reset cartographer for full re-index:**
   - In RESUME.md, clear `Last indexed commit` (set to empty)
   - Uncheck all module completion markers (`[x]` → `[ ]`)
   - Next cartographer run will do a full re-index with all named functions
   - Note: full re-index takes multiple sessions for large codebases

4. Commit `.memory/` changes (including `symbols/` if created) to ai-memory branch.

---

## Step 5h — Migration: v1.33 to v1.34 (native-first rule delivery + enforcement hooks)

Skip this step if the project is already on skeleton v1.34+.

If the project's recorded skeleton version is < 1.34, the following one-time
migration is required:

1. **Create `.claude/rules/` with native auto-load rules** (if `claude` in Supported Tools):
   ```bash
   mkdir -p .claude/rules
   ```
   Copy from `[SKELETON_PATH]/core/claude-rules/`:
   - `core-behavior.md` → `.claude/rules/core-behavior.md`
   - `security.md` → `.claude/rules/security.md`
   - `bootstrap.md` → `.claude/rules/bootstrap.md`
   If `.agents/rules/repo-rules.md` exists, copy to `.claude/rules/repo-rules.md`.

2. **Install enforcement hooks** (if `claude` in Supported Tools):
   ```bash
   mkdir -p .claude/hooks
   ```
   Copy `[SKELETON_PATH]/core/claude-hooks/pre-commit-check.sh` → `.claude/hooks/`
   Copy `[SKELETON_PATH]/core/claude-hooks/settings.json` → `.claude/settings.json`
   (merge hooks section if settings.json already exists)

3. **Regenerate AGENTS.md** from updated template — rules are now inline instead
   of referenced via `.agents/rules/`.

4. **Update native tool configs** with condensed rules inline:
   - `.cursor/rules/agentskel.mdc` (if cursor in Supported Tools)
   - `.windsurf/rules/agentskel.md` (if windsurf in Supported Tools)
   - `.github/copilot-instructions.md` (if copilot in Supported Tools)

5. **Update CLAUDE.md** from new template (slimmer — rules now in .claude/rules/).

Include all files in the Step 6 commit.

---

## Step 5i — Migration: v1.50.2 to v1.51.0 (BACKLOG.md)

Skip this step if the project is already on skeleton v1.51.0+.

If `.memory/BACKLOG.md` does not exist:

1. Copy `[SKELETON_PATH]/core/memory/BACKLOG.md` to `.memory/BACKLOG.md`.
2. Replace `[APP_NAME]` with the project name from `.memory/CONFIG.md`.
3. Leave all item rows empty — the agent will populate on first use.
4. Include in the Step 5 memory commit.

---

## Step 5j — Migration: v1.65.0 → v1.65.1 → v1.66.0 (autonomy modes)

Skip this step if the project is already on skeleton v1.66.0+.

**v1.65.1 rename: Fast Execution Mode → Direct-Commit Mode.**

In v1.64.0 a CONFIG.md field `Fast Execution Mode` was introduced. In v1.65.1 it was renamed to `Direct-Commit Mode` (the original name was ambiguous — "fast" could mean any kind of speed, not specifically the branch+PR bypass). The mode's behavior is unchanged.

If the project's recorded skeleton version is between v1.64.0 and v1.65.0 inclusive (so they have the old field name):

1. In `.memory/CONFIG.md`, rename the row:
   - `| Fast Execution Mode | <value> |` → `| Direct-Commit Mode | <value> |`
   Preserve the existing value (`on` / `off`) — only the field name changes.
2. Search the project for any references to `fast:` as a one-shot prefix (project notes, RESUME.md, internal docs). Replace with `direct:`.

If the project's recorded skeleton version is pre-v1.64.0 the field never existed — the field-additions logic in Step 5 will add `Direct-Commit Mode` directly from the template; no rename needed.

**v1.66.0 addition: Autopilot Mode.**

v1.66.0 introduces a second autonomy mode — `Autopilot Mode` — for reducing per-step approval friction once a plan is approved (orthogonal to Direct-Commit Mode, which skips branch + PR ceremony). Reduce-friction-mid-task vs reduce-friction-at-end-of-task.

If the project's recorded skeleton version is pre-v1.66.0:

1. In `.memory/CONFIG.md`, add the row directly after `Direct-Commit Mode`:
   - `| Autopilot Mode | off |`
2. The field-additions logic in Step 5 would catch this on its own, but explicitly call it out here so the agent knows the new mode exists and can mention it to the user.
3. Read [`docs/AUTONOMY-MODES.md`](../docs/AUTONOMY-MODES.md) from the skeleton — this is the canonical doc for both modes. Make sure it's accessible from the project (no copy needed; it lives in the skeleton).

**v1.66.0 addition: settings.json permission allowlist.**

v1.66.0 ships a default `permissions.allow` block in `core/claude-hooks/settings.json` for read-only Bash patterns (`ls`, `grep`, `find`, `git log`, `git status`, `git diff`, etc.) so the harness stops prompting on near-zero-risk commands. If the project's `.claude/settings.json` exists but has no `permissions` block:

1. Merge the `permissions.allow` array from `[SKELETON_PATH]/core/claude-hooks/settings.json` into the project's `.claude/settings.json`. Preserve any existing `permissions` block — only add missing entries.
2. If the project's settings.json file has user-edited `permissions.allow` entries that go beyond the skeleton defaults, preserve them.

Include all of the above in the Step 5 memory commit.

---

## Step 5k — Migration: v1.66.0 → v1.66.1 (wire Autopilot Mode enforcement)

Skip this step if the project is already on skeleton v1.66.1+.

v1.66.0 shipped Autopilot Mode as a documented rule with no procedural enforcement — the harness kept prompting on every write/git operation because the `permissions.allow` list only covered read-only Bash. v1.66.1 fixes this with expanded allowlist + safety hook.

For any project whose recorded skeleton version is between v1.66.0 and v1.66.0 (or that has Autopilot Mode marked `on` but still sees per-step prompts):

1. **Merge expanded `permissions.allow` into `.claude/settings.json`.** Read `[SKELETON_PATH]/core/claude-hooks/settings.json` and identify the entries under `permissions.allow` (safe write patterns + safe git/gh ops added in v1.66.1). For each entry not already present in the project's `.claude/settings.json`, append it. Preserve any user-edited entries that go beyond the skeleton defaults — don't remove them.

2. **Install `pre-bash-safety.sh`.** Copy `[SKELETON_PATH]/core/claude-hooks/pre-bash-safety.sh` to `.claude/hooks/pre-bash-safety.sh`. Ensure it is executable (`chmod +x`).

3. **Wire the hook into `.claude/settings.json` `PreToolUse.Bash.hooks`.** Add an unconditional entry at the top of the Bash hooks array:
   ```json
   { "type": "command", "command": "d=$PWD; while [ ! -x \"$d/.claude/hooks/run\" ]; do [ \"$d\" = / ] && { echo \"agentskel: pre-bash-safety.sh did not run - no .claude/hooks/run above $PWD (if this is an agentskel project, reinstall its hooks: sync-skeleton Step 5o)\" >&2; exit 0; }; d=${d%/*}; d=${d:-/}; done; cd \"$d\" 2>/dev/null || { echo \"agentskel: pre-bash-safety.sh did not run - cannot enter $d\" >&2; exit 0; }; exec .claude/hooks/run pre-bash-safety.sh" }
   ```
   It must run BEFORE the existing `pre-commit-check.sh` and `pre-memory-push.sh` hooks so destructive patterns are blocked regardless of which subsequent hook would run.

   **If this sync continues to v1.70.0, Step 5p removes this entry again** (Claude Code defers to auto mode's classifier). Wiring it here is still correct: it keeps every intermediate version guarded, and 5p takes it out only once the allow rules have been narrowed.

   **The dispatcher must exist before this rewrite lands.** The command above runs `.<tool>/hooks/run`; until Step 5o item 1 has copied it, every entry you write here walks to `/`, warns on stderr and allows. If this sync goes to v1.69.1 or later, do Step 5o item 1 first, then come back — a sync interrupted between the two leaves a project whose hooks are all wired and none of them run, which looks exactly like a working install.

4. **Cross-tool coverage.** Do NOT copy the Claude script into another tool's folder: it reads Claude's JSON (`tool_input.command`), so under Cursor or Windsurf it sees an empty command and allows everything (corrected in v1.69.0; pre-v1.69.0 this step said to copy it). The other tools get the safety hook through their own wrappers in **Step 5n**. Copilot has no hooks; enforcement there is behavioral only.

5. **Session-restart hint.** After sync, tell the user: "You must restart your AI tool for the new `permissions.allow` allowlist and hooks to take effect. The `Autopilot Mode | on` flag will now actually reduce harness prompts, subject to the safety-hook boundaries."

Include all of the above in the Step 5 memory commit.

---

## Step 5l — Migration: v1.66.1 → v1.67.1 (close destructive-command gaps in pre-bash-safety)

**Do NOT skip this step for projects already on v1.66.1 or v1.67.0 — those are precisely the affected projects.** Skip only if the project is already on skeleton v1.67.1+, or has never installed `pre-bash-safety.sh` (pre-v1.66.1 projects get the fixed version through Step 5k instead).

v1.66.1 paired a broad `permissions.allow` with `pre-bash-safety.sh`. The hook was wired correctly and blocked everything it claimed to, but the allowlist granted several destructive commands the hook never inspected — so they were auto-approved with no prompt and no block:

| Command | Effect |
|---|---|
| `gh api -X DELETE /repos/:owner/:repo` | deletes the repository |
| `gh api -X DELETE .../branches/main/protection` | removes branch protection |
| `git push origin :main` / `git push --delete` | deletes the remote branch |
| `git checkout -f` | discards all uncommitted work |
| `git stash drop` / `git stash clear` | destroys stashed work |
| `find . -delete` / `find . -exec rm` | bulk delete |

Two rule bypasses were also fixed: `git -C <path> <cmd>` evaded every git rule (they required `git` immediately followed by the subcommand), and the `rm` rule only matched bundled flags, so `rm -r -f` and `rm --recursive --force` walked through.

`Bash(gh api *)` is the serious one — `gh api` is a general-purpose authenticated GitHub client, so allowing it wholesale allows anything the token can do.

1. **Replace `pre-bash-safety.sh`.** Copy `[SKELETON_PATH]/core/claude-hooks/pre-bash-safety.sh` over `.claude/hooks/pre-bash-safety.sh` — overwrite, don't merge. Ensure it stays executable (`chmod +x`). The new patterns are strictly additive: nothing that was allowed before is blocked now except the destructive commands listed above.

2. **Narrow `Bash(gh api *)` in `.claude/settings.json`.** Find the `permissions.allow` entry `Bash(gh api *)` and replace that single entry with the two read-only forms:
   ```
   "Bash(gh api --method GET *)",
   "Bash(gh api -X GET *)"
   ```
   If the project has no `Bash(gh api *)` entry, nothing to do here. Leave every other allowlist entry untouched — the hook, not the allowlist, is what blocks the remaining destructive variants.

3. **Verify the hook actually blocks.** Copy `[SKELETON_PATH]/core/claude-hooks/pre-bash-safety.test.sh` into the project (or run it from the skeleton against the installed script) and run it:
   ```bash
   bash core/claude-hooks/pre-bash-safety.test.sh
   ```
   Expect `0 failed` (39 cases at v1.67.1; later releases add more, so don't pin the count). These rules **fail open** — a broken regex does not error, it silently stops blocking, and that stays invisible until the day it matters. Do not mark this step done on a visual diff alone.

4. **Cross-tool coverage.** Before v1.69.0 there were no Gemini, Cursor, Windsurf or Codex copies of this hook (an earlier version of this step said otherwise). If a project copied the Claude script into one of those folders, remove that copy: it reads the wrong JSON and allows everything. Step 5n installs the real per-tool wrappers. Copilot has no hooks; behavioral rule only.

5. **Session-restart hint.** After sync, tell the user: "Restart your AI tool for the narrowed `permissions.allow` and updated safety hook to take effect."

**Known gap, not fixed in v1.67.1:** `Bash(echo *)` still permits `echo "" > file` to truncate a file through shell redirection. Blocking redirection generically is a larger change than this release.

Include all of the above in the Step 5 memory commit.

---

## Step 5m — Migration: → v1.68.0 (commit hook repairs + merged-branch delete asks)

Skip this step only if the project is already on skeleton v1.68.0+.

The 1024-char skill-description check in every tool's `pre-commit-check.sh` never worked (bash 5.2 crash, blind stdin, wrong content, wrong checkout, narrow trigger, skipped in every main checkout). v1.68.0 replaces it with a shared checker and removes the CHANGELOG/TIME_LOG commit gate, which never ran in a main checkout. See the v1.68.0 CHANGELOG entry for the fault table.

1. **Replace the commit hooks and install the checker** — for each tool in Supported Tools (overwrite, don't merge):

   | Tool | Copy | Into |
   |---|---|---|
   | `claude` | `core/claude-hooks/pre-commit-check.sh`, `core/claude-hooks/check-skill-descriptions.py` | `.claude/hooks/` |
   | `codex` | `core/claude-hooks/pre-commit-check.sh`, `core/claude-hooks/check-skill-descriptions.py` | `.codex/hooks/` |
   | `antigravity` | `core/gemini-hooks/pre-commit-check.sh`, `core/claude-hooks/check-skill-descriptions.py` | `.gemini/hooks/` |
   | `cursor` | `core/cursor-hooks/pre-commit-check.sh`, `core/claude-hooks/check-skill-descriptions.py` | `.cursor/hooks/` |
   | `windsurf` | `core/windsurf-hooks/pre-commit-check.sh`, `core/claude-hooks/check-skill-descriptions.py` | `.windsurf/hooks/` |

   `chmod +x` the `.sh` files.

   **Projects carrying MCU-Watchlist's local fix (PR #159 / TD-011)** — `.claude/hooks/check-skill-descriptions.py` and `.claude/hooks/tests/pre-commit-check.test.sh` already exist. Overwrite the checker with the skeleton's (a superset: same behaviour plus multi-tool input parsing and a fail-open fix). Keep the local test file or delete it — the skeleton's suite covers all 25 of its cases. Run the local one once after the overwrite as a regression check; expect `25 passed, 0 failed`.

2. **Widen the commit triggers** (these files are not overwritten by sync, so edit the one entry):
   - `.claude/settings.json`: in the `pre-commit-check.sh` hook entry, replace `"if": "Bash(git commit*)"` with `"if": "Bash(git*commit*)"`.
   - `.cursor/hooks.json`: set the `pre-commit-check.sh` entry's `matcher` to `git.*commit`.
   - `.windsurf/hooks.json`: set the `pre-commit-check.sh` entry's `matcher` to `git.*commit`.
   - Gemini / Codex: no change (they run the hook on every shell command).

   If the existing value is not the old default (the project customised it), do not overwrite it — tell the user what the skeleton default is now and why (`git -C <dir> commit` must reach the hook).

3. **Replace `pre-bash-safety.sh`** (Claude Code only). Copy `core/claude-hooks/pre-bash-safety.sh` → `.claude/hooks/pre-bash-safety.sh`, `chmod +x`. If this sync also goes to v1.69.0 or later, do Step 5n as well: from v1.69.0 the hook needs its two helpers next to it, and without them it blocks every `rm` and `git branch` delete. If the file did not exist yet, this is the pre-v1.68.0 setup-skeleton gap (the settings template wired a script setup never copied) — installing it now is the fix. Confirm `.claude/settings.json` lists it as the first `PreToolUse` Bash hook.

   **If this sync continues to v1.70.0, Step 5p removes this entry again** (Claude Code defers to auto mode's classifier). Wiring it here is still correct: it keeps every intermediate version guarded, and 5p takes it out only once the allow rules have been narrowed. **Use the command form from Step 5o.** Step 5k item 3 already shows it. If you are working from a copy of this workflow older than v1.69.1, ignore its bare relative path: a bare path means the hook is not found from any folder but the repo root.

4. **Run both suites from the skeleton against the installed hooks** — do not mark this done on a visual diff (these hooks fail open, so a broken one is silent):
   ```bash
   bash [SKELETON_PATH]/core/claude-hooks/pre-commit-check.test.sh   # expect 0 failed
   bash [SKELETON_PATH]/core/claude-hooks/pre-bash-safety.test.sh    # expect 0 failed
   ```
   Then `diff` each installed `pre-commit-check.sh` / `check-skill-descriptions.py` / `pre-bash-safety.sh` against its skeleton source to confirm the suites tested what is installed.

5. **Tell the user** what changed in behaviour:
   - Commits whose staged skill/workflow descriptions exceed 1024 chars are now blocked in every checkout (previously never). Nothing else is newly blocked: the CHANGELOG/TIME_LOG gate is gone.
   - Deleting an already-merged remote branch now brings up the tool's approval prompt instead of a hard block.
   - Restart the AI tool so the changed hook config (`settings.json` / `hooks.json`) is reloaded.

Include all of the above in the Step 6 project-files commit; the Skeleton Version bump goes in the Step 5 memory commit.

---

## Step 5n — Migration: → v1.69.0 (safety hook upstreamed from MCU-Watchlist; every tool)

Skip this step only if the project is already on skeleton v1.69.0+.

v1.69.0 replaces `pre-bash-safety.sh` with the version MCU-Watchlist developed over five rounds of adversarial review. It adds two helpers the hook cannot run without (`pre-bash-heredocs.py`, `pre-bash-commands.py`) and wrappers for every tool that has hooks. Behaviour changes users will notice:
- Real hyphenated file names are no longer blocked (`rm …the-fantastic-four….json`). `rm -rf` is still blocked in every spelling and position, including `bash -c`, `$( )` and brace expansion.
- Text that only *mentions* a dangerous command may be blocked when it reaches a command that could run it, e.g. `echo "rm -rf is dangerous"` or `gh pr create --body "…rm path -rf…"`. That is the deliberate fail-safe cost. To write such text, use `git commit -F - <<'EOF'` or `gh … --body-file - <<'EOF'`: heredoc bodies are skipped only for those shapes and for `cat > FILE` / `tee FILE > /dev/null`. `-m "$(cat <<'EOF' …)"` is checked in full.
- `AGENTSKEL_UNSAFE=i-understand <one command>` is an explicit override (first word of a single command; never for remote deletes). The agent may use it **only after the user approved that exact command** (core-behavior rule "Never self-approve a safety-hook override").
- Newly caught: `git restore`, `git clean --force`, `git worktree remove -f`, every spelling of a force branch delete, `git push origin +branch`, `/usr/bin/git …`, and `git --no-pager …` (or any other global option) in front of a destructive subcommand.
- Every rule is now decided one command at a time, including inside `bash -c`, `eval`, `ssh`, `$( )` and backticks. So `git push origin main && rm -f tmp` is no longer read as a force push. Also newly blocked:
  - a lone `git checkout <file>` when that file exists;
  - `git checkout --ours` / `--theirs`;
  - destructive git aliases (`git -c alias.x=reset x --hard`, `git config alias.x 'reset --hard'`) and plumbing (`update-ref -d`, `reflog expire`, …);
  - `GIT reset --hard` (macOS file systems are case-insensitive);
  - `gh repo` / `issue` / `release` / `label delete`;
  - `gh api` with `-f` / `-F` / `--input`, which POST without `-X`;
  - `gh api graphql` mutations.
- A merged remote-branch delete still asks, but it is blocked when the same command changes which repo it runs in (`cd`, `pushd`, `GIT_DIR=…`).

1. **Install the engine and helpers** (overwrite, don't merge), for each tool in Supported Tools:

   | Tool | Copy | Into |
   |---|---|---|
   | `claude` | `core/claude-hooks/pre-bash-safety.sh`, `pre-bash-heredocs.py`, `pre-bash-commands.py` | `.claude/hooks/` |
   | `antigravity` | `core/gemini-hooks/pre-bash-safety.sh` (wrapper); `core/claude-hooks/pre-bash-safety.sh` **as** `pre-bash-safety-engine.sh`; the two helpers | `.gemini/hooks/` |
   | `cursor` | `core/cursor-hooks/pre-bash-safety.sh` (wrapper); engine as `pre-bash-safety-engine.sh`; the two helpers | `.cursor/hooks/` |
   | `windsurf` | `core/windsurf-hooks/pre-bash-safety.sh` (wrapper); engine as `pre-bash-safety-engine.sh`; the two helpers | `.windsurf/hooks/` |
   | `codex` | `core/codex-hooks/pre-bash-safety.sh` (wrapper); engine as `pre-bash-safety-engine.sh`; the two helpers | `.codex/hooks/` |

   `chmod +x` the `.sh` files.

2. **Wire the wrappers** (these files are not overwritten by sync, so add one entry each; it must come first and have no matcher, so it sees every shell command):
   - `.gemini/settings.json`: first hook under the `BeforeTool` entry with `"matcher": "run_shell_command"`: `{ "type": "command", "command": "d=$PWD; while [ ! -x \"$d/.gemini/hooks/run\" ]; do [ \"$d\" = / ] && { echo \"agentskel: pre-bash-safety.sh did not run - no .gemini/hooks/run above $PWD (if this is an agentskel project, reinstall its hooks: sync-skeleton Step 5o)\" >&2; printf '{\"decision\":\"allow\"}\\n'; exit 0; }; d=${d%/*}; d=${d:-/}; done; cd \"$d\" 2>/dev/null || { echo \"agentskel: pre-bash-safety.sh did not run - cannot enter $d\" >&2; printf '{\"decision\":\"allow\"}\\n'; exit 0; }; exec .gemini/hooks/run pre-bash-safety.sh", "name": "agentskel-pre-bash-safety" }`.
   - `.cursor/hooks.json`: first entry of `beforeShellExecution`: `{ "command": "d=$PWD; while [ ! -x \"$d/.cursor/hooks/run\" ]; do [ \"$d\" = / ] && { echo \"agentskel: pre-bash-safety.sh did not run - no .cursor/hooks/run above $PWD (if this is an agentskel project, reinstall its hooks: sync-skeleton Step 5o)\" >&2; printf '{\"permission\":\"allow\"}\\n'; exit 0; }; d=${d%/*}; d=${d:-/}; done; cd \"$d\" 2>/dev/null || { echo \"agentskel: pre-bash-safety.sh did not run - cannot enter $d\" >&2; printf '{\"permission\":\"allow\"}\\n'; exit 0; }; exec .cursor/hooks/run pre-bash-safety.sh" }`.
   - `.windsurf/hooks.json`: first entry of `pre_run_command`: `{ "command": "d=$PWD; while [ ! -x \"$d/.windsurf/hooks/run\" ]; do [ \"$d\" = / ] && { echo \"agentskel: pre-bash-safety.sh did not run - no .windsurf/hooks/run above $PWD (if this is an agentskel project, reinstall its hooks: sync-skeleton Step 5o)\" >&2; exit 0; }; d=${d%/*}; d=${d:-/}; done; cd \"$d\" 2>/dev/null || { echo \"agentskel: pre-bash-safety.sh did not run - cannot enter $d\" >&2; exit 0; }; exec .windsurf/hooks/run pre-bash-safety.sh" }`.
   - `.codex/hooks.json`: first hook under the `PreToolUse` entry with `"matcher": "Bash"`: `{ "type": "command", "command": "d=$PWD; while [ ! -x \"$d/.codex/hooks/run\" ]; do [ \"$d\" = / ] && { echo \"agentskel: pre-bash-safety.sh did not run - no .codex/hooks/run above $PWD (if this is an agentskel project, reinstall its hooks: sync-skeleton Step 5o)\" >&2; exit 0; }; d=${d%/*}; d=${d:-/}; done; cd \"$d\" 2>/dev/null || { echo \"agentskel: pre-bash-safety.sh did not run - cannot enter $d\" >&2; exit 0; }; exec .codex/hooks/run pre-bash-safety.sh" }`.
   - Claude Code: already wired since v1.66.1 (Step 5k item 3).

   Outside Claude Code, a merged remote-branch delete is **blocked** rather than asked: only Claude Code has a verified approval prompt that the agent cannot answer itself. Tell the user they run those deletes by hand.

   **The dispatcher must exist before this rewrite lands.** The command above runs `.<tool>/hooks/run`; until Step 5o item 1 has copied it, every entry you write here walks to `/`, warns on stderr and allows. If this sync goes to v1.69.1 or later, do Step 5o item 1 first, then come back — a sync interrupted between the two leaves a project whose hooks are all wired and none of them run, which looks exactly like a working install.

3. **Projects carrying MCU-Watchlist's local version** (`.claude/hooks/pre-bash-heredocs.py` already present, a `.claude/rules/repo-rules.md` rule saying not to overwrite the hook on sync). The skeleton's copy contains MCU-Watchlist's hook as of PR #179 (main 6aed1746: #164, #165, #167, #179), merged with agentskel's own v1.69.0 rules (gh, find / fd, any-case names, stored aliases, nested deletes) and a linear rm floor (MCU's `NEUTRAL_AWK` pass kept the hook past Claude Code's 600 s timeout on 160,000 hyphens). Its suite holds every MCU-Watchlist case. Overwrite all three files as in item 1. Then remove the "never overwrite on sync" carve-out from `repo-rules.md`, and the matching Intentional Deviations row in `.memory/CONFIG.md`. Run the project's own `.claude/hooks/tests/pre-bash-safety.test.sh` once against the overwritten hook. Expect failures only of these kinds, each an agentskel owner decision (2026-11-17), and nothing else:
   - `git checkout --theirs -- src/a.ts`, `git checkout --ours a.ts b.ts`, `git checkout --ours -- src/a.ts`: blocked (they overwrite the file);
   - `git push origin --delete merged-a && echo "next: git push origin --delete merged-b"`: blocked (a delete in quoted text never rides along with an asked one);
   - any `git branch -M` / `-C` / `-f -m` / `--move --force` case (up to 12): the result now depends on whether the target branch exists in the repo the suite runs in (blocked if it does or can't be checked, allowed if it doesn't). Run from the agentskel repo, MCU's #179 suite shows 13 differences in all: 3 + 1 + 9.
   After that delete the local test file: the skeleton's suite covers it.

4. **Run the suites against the INSTALLED hooks.** A suite that only tests the skeleton's copy passes after a bad overwrite. These hooks fail closed or open silently, so do not mark this done on a visual diff:
   ```bash
   bash [SKELETON_PATH]/core/claude-hooks/pre-bash-safety.test.sh .claude/hooks/pre-bash-safety.sh   # expect 0 failed
   # each other installed tool, through its wrapper (Gemini and Codex take Claude-shaped JSON):
   EXPECT_NO_ASK=1 bash [SKELETON_PATH]/core/claude-hooks/pre-bash-safety.test.sh .gemini/hooks/pre-bash-safety.sh
   EXPECT_NO_ASK=1 bash [SKELETON_PATH]/core/claude-hooks/pre-bash-safety.test.sh .codex/hooks/pre-bash-safety.sh
   bash [SKELETON_PATH]/core/claude-hooks/pre-bash-safety-tools.test.sh   # wrapper contracts, all four tools
   ```
   Then `diff` each installed engine and helper against its skeleton source, so you know the suites tested what is installed.

5. **Restart the AI tool** so the changed hook config is reloaded.

Include the project-file changes in the Step 6 commit; the Skeleton Version bump goes in the Step 5 memory commit.

---

## Step 5o — Migration: → v1.69.1 (hooks must be found, and must run at the project root)

**Do NOT skip this for v1.69.0 projects — they have the fault.** Skip only at v1.69.1+, or where no hook config was ever installed. This is independent of which hook version a project runs: every skeleton that has ever shipped a hook config wrote the paths this way, so every project with hooks installed is affected.

A tool runs its hook command from the session's **current folder**, not the project root. Every hook command the skeleton had shipped was a bare relative path (`.claude/hooks/pre-bash-safety.sh`). So whenever the session sits anywhere but the repo root — a subfolder, or the `.memory/` worktree — the shell cannot find the hook. It exits 127, which is **not** a blocking status, so the command runs with no check at all. Nothing is logged; the only sign is a block that never happens.

Upstream MCU-Watchlist (PR #191, TD-024) replayed its history and found **479 of 3,584 commands** had gone unchecked this way.

**Resolving the path alone is not enough** — that was the first attempt here, and it is a trap. The hooks read the repository relative to their working folder, so a hook that is found but runs in the wrong folder reads the wrong repository: `stop-verify` reports a dirty `.memory/` worktree as "uncommitted project files" and blocks every stop, `[ -d ".memory" ]` is false from any subfolder so the memory check silently passes, and `pre-commit-check` sees `git branch --show-current` as `ai-memory` and skips its checks entirely. The hook must be found **and** run at the project root.

1. **Install the dispatcher, and make every copy executable.** Copy `[SKELETON_PATH]/core/claude-hooks/run` → `.claude/hooks/run`, and into every other installed tool's hook folder too (`.gemini/hooks/run`, `.cursor/hooks/run`, `.windsurf/hooks/run`, `.codex/hooks/run`) — each tool loads its own folder. Then `chmod +x` **each** copy by name:

   ```bash
   for t in claude gemini cursor windsurf codex; do
     [ -d ".$t/hooks" ] && chmod +x ".$t/hooks/run"
   done
   ```

   The `chmod +x .<tool>/hooks/*.sh` lines elsewhere do **not** match `run` — it has no extension — and the finder tests `-x`, so a dispatcher that is present but not executable behaves exactly like a missing one.

2. **Rewrite every hook command.** In each installed config, replace the whole command with the finder below. Three things change per entry and must agree: the folder in the `-x` test, the folder and hook name in the `exec`, and the hook name in the message. The Claude Code form is:

   ```
   d=$PWD; while [ ! -x "$d/.claude/hooks/run" ]; do [ "$d" = / ] && { echo "agentskel: pre-bash-safety.sh did not run - no .claude/hooks/run above $PWD (if this is an agentskel project, reinstall its hooks: sync-skeleton Step 5o)" >&2; exit 0; }; d=${d%/*}; d=${d:-/}; done; cd "$d" 2>/dev/null || { echo "agentskel: pre-bash-safety.sh did not run - cannot enter $d" >&2; exit 0; }; exec .claude/hooks/run pre-bash-safety.sh
   ```

   **If the dispatcher cannot be found, every entry warns on stderr and ALLOWS.** That is deliberate, and it is the one thing not to "fix" while copying. Denying there sounds safer and is not: a session whose folder has no dispatcher above it then has *every* command denied, including the `cd` that would get it back to the project — no way out but editing the config or restarting. It was reproduced that way during this release, from nothing more than a scratch directory. A hook that cannot run says so loudly; it does not pretend to enforce, and it does not brick the session.

   What stops a broken install from quietly shipping is **`scripts/validate.py` check 13**, which refuses any config that names a file `setup-skeleton` does not install, plus the dispatcher-present check in item 4 — neither of which existed when BL-015 shipped.

   **"Allow" is not the same word in every tool.** Claude Code, Codex and Windsurf read exit 0; Gemini needs `{"decision":"allow"}` on stdout; Cursor needs `{"permission":"allow"}`. A bare `exit 0` under Cursor or Gemini is a hook *error*, not an allow. Copy each tool's entry from that tool's shipped config rather than adapting Claude's.

   This sits inside a JSON string, so each `"` in it must be written `\"`. **Parse each file with a JSON reader afterwards** — a malformed config means no hooks at all, which fails open in exactly the way this step exists to fix.

3. **Why this shape.** It walks up using shell builtins only: no `git` (which answers the wrong repository inside a submodule or vendored clone, and answers nothing when it refuses the directory over `safe.directory`), no `CLAUDE_PROJECT_DIR` (only Claude Code sets it, and a stale inherited value would silently point at another project), and no subprocesses in the finder itself, so the walk up costs nothing per command.

4. **Verify it, and do not accept a diff.** The hook reads its command from JSON on **stdin** — invoking it with no stdin exits 0 however correct the path is, so a naive check looks like a failure and tempts you to re-edit a config that was already right. Instead install a throwaway stub that prints its own working folder and exits 2, point the finder at that stub instead of a real hook, and run it from the project root, from `.memory/` and from a subfolder.

   Every run must print the **project root**, and the exit status must be 2. A 127 means the hook is still not found. A path that is not the project root means the `cd` is missing — the trap described above. Delete the stub afterwards.

   The skeleton's own `core/claude-hooks/hook-path-resolution.test.sh` does exactly this across every config and folder, including a nested repository and a stale `CLAUDE_PROJECT_DIR` — but it runs against the **skeleton's own templates**, in the skeleton checkout. It is not a check on this project: copied into a project it exits 1 (`expected >=6 configs`), because it looks for `core/*-hooks/`. Run it from `[SKELETON_PATH]` to confirm the templates are sound, and use the stub above for this install.

   Then confirm the dispatcher is actually on disk for every installed tool, which is the one thing a template test can never tell you:

   ```bash
   for t in claude gemini cursor windsurf codex; do
     [ -d ".$t/hooks" ] || continue
     [ -x ".$t/hooks/run" ] && echo "  ok   .$t/hooks/run" || echo "  MISSING .$t/hooks/run"
   done
   ```

5. **Restart the AI tool** so the changed hook config is reloaded.

Include the project-file changes in the Step 6 commit; the Skeleton Version bump goes in the Step 5 memory commit.

---

## Step 5p — Migration: → v1.70.0 (Claude Code defers to auto mode)

**Skip this step if the project is already on skeleton v1.70.0+, or if `claude` is not in Supported Tools.** It changes nothing for any other tool.

Claude Code's **auto mode** sends each tool call through a classifier, and from v2.1.283 it is the built-in starting permission mode for interactive terminal and VS Code sessions on every plan and provider. It already blocks force push, irreversible destruction of files that existed before the session, piping a download into a shell, and production deploys — and it judges intent, which a pattern cannot.

The skeleton's own blocklist now stands down **under Claude Code only**. Every other tool keeps it, because no other tool has a classifier.

**Do item 1 before item 2.** Narrowing first is safe at every point: until the hook comes out it is still backstopping whatever the allowlist admits. Unwiring first is not — a migration that stops halfway leaves the project with the old broad rules AND no hook, which is strictly worse than either endpoint, and `Bash(git push *)` would then auto-approve a force push that neither the hook nor the classifier ever sees.

1. **Narrow the allow rules that admit a destructive form.** This is the half that matters, and it is easy to skip. Allow rules resolve *before* the classifier — auto mode sets aside only rules broad enough to grant arbitrary code execution, so a narrow-looking `Bash(git push *)` stays in effect and the classifier never sees the force push it would have blocked.

   Replace each of these, if present, with the narrow forms from `[SKELETON_PATH]/core/claude-hooks/settings.json`:

   | drop | because it also matched | keep instead |
   |---|---|---|
   | `Bash(git checkout *)` | the form that discards unstaged changes | — (the classifier decides; `Bash(git checkout -b *)` is NOT a safe replacement, it also matches `-b tmp -f`) |
   | `Bash(git push *)` | force push, remote branch delete | — (the classifier decides) |
   | `Bash(git branch*)` | deleting an unmerged branch | `Bash(git branch)`, `Bash(git branch --list*)`, `Bash(git branch --show-current*)` |
   | `Bash(git stash*)` | dropping or clearing stashes | `Bash(git stash list*)` |
   | `Bash(git worktree*)` | removing a worktree with changes | `Bash(git worktree list*)` only — `add*` also matches `add --force` |
   | `Bash(gh pr *)` | merging and closing | `Bash(gh pr view*)`, `list*`, `checks*`, `diff*`, `create*`, `comment*` |
   | `Bash(gh issue *)` | closing and deleting | `Bash(gh issue view*)`, `Bash(gh issue list*)` |
   | `Bash(find *)` | `-delete`, `-exec rm` | — (the classifier decides) |
   | `Bash(git fetch*)`, `Bash(git pull*)` | a refspec like `+main:main` force-updates a local ref | — (the classifier decides) |
   | `Bash(git remote*)` | `remote remove`, `remote set-url` | `Bash(git remote -v)`, `Bash(git remote get-url*)` |

   Preserve any project-specific entries that go beyond the skeleton defaults — don't replace the list wholesale.

2. **Unwire the safety hook from `.claude/settings.json`.** Remove the `PreToolUse` → `Bash` entry whose command ends `run pre-bash-safety.sh`. Leave the other entries alone: `pre-commit-check.sh`, `pre-memory-push.sh`, `pre-edit-check.sh` and `stop-verify.sh` are narrow and stay.

   Leave `.claude/hooks/pre-bash-safety.sh` and its two helpers **on disk**. Re-enabling is one config entry, and `sync-skeleton` keeps them current.

3. **Tell the user what changed in behaviour.** Under Claude Code the hard refusals are gone: where agentskel refused outright with no override, the classifier now *asks*, and they can approve. Trivial commands still resolve immediately and do not prompt. Everything the skeleton used to block is still blocked or asked — by a different mechanism, and one that can be overridden by a human who means it.

4. **If the project also has `.gemini/`, `.cursor/`, `.windsurf/` or `.codex/`, change nothing there.** Those configs keep `pre-bash-safety.sh` wired, because those tools have no classifier. A project on several tools runs with Claude Code deferring and the others enforcing — that is intended, not drift.

5. **Correct the text the project still carries.** Two places now assert a guard that is gone, and this step is the only moment the workflow has them open:
   - `.claude/settings.json`'s `_note`, if it says destructive variants are blocked by `pre-bash-safety.sh` regardless of the allowlist — replace it with the `_note` from `[SKELETON_PATH]/core/claude-hooks/settings.json`.
   - `.claude/rules/core-behavior.md`'s Autopilot Mode bullet, if it still says "Enforced via expanded `permissions.allow` ... + `pre-bash-safety.sh` hook" — take the current wording from `[SKELETON_PATH]/core/claude-rules/core-behavior.md`. That file is loaded into every session, so a stale copy actively misleads the agent.

6. **Note the gap for headless runs.** Auto mode is the starting mode for *interactive* sessions; it is off by default for `claude -p` and the Agent SDK. Hooks still run there. If this project runs Claude Code headless in CI, **Step 5q installs the re-wire** (`.claude/settings.headless.json`) — do that step too rather than hand-rolling an entry here.

7. **Restart the AI tool** so the changed config is loaded. Until then the old hooks stay active in the running session.

Include the project-file changes in the Step 6 commit; the Skeleton Version bump goes in the Step 5 memory commit.

---

## Step 5q — Migration: → v1.71.0 (re-wire for sessions with no classifier)

**Skip this step if the project is already on skeleton v1.71.0+, or if `claude` is not in Supported Tools.**

v1.70.0 unwired the blocklist under Claude Code because auto mode's classifier covers that ground. It does — but only where it runs. Auto mode is the starting permission mode for **interactive** terminal and VS Code sessions; it is off by default for `claude -p` and the Agent SDK, and PreToolUse hooks still fire there. A headless run on v1.70.0 therefore has neither guard.

1. **Install the re-wire.** Copy `[SKELETON_PATH]/core/claude-hooks/settings.headless.json` → `.claude/settings.headless.json`. It wires `pre-bash-safety.sh` and nothing else, and it is inert unless something loads it, so installing it changes nothing for interactive work.

2. **Ask whether this project runs Claude Code headless** — a CI job, a cron, a script calling `claude -p`, anything on the Agent SDK. If it does, point that run's `--settings` at the file, or merge its `hooks` and `env` into a settings file that **nothing interactive loads**. Not `.claude/settings.json`: a CI job running inside the repo loads that file, but so does every interactive session, and putting the blocklist back in front of the classifier is exactly what v1.70.0 removed.

   **Also set `AGENTSKEL_NO_ASK=1` in the CI environment itself.** The file sets it under `env`, but whether a `--settings` file's `env` reaches the hook subprocess is not verified — the environment variable is the certain path, and without it a merged-branch delete returns an approval prompt that a headless run cannot answer.

3. **Do not load it in interactive sessions.** There the classifier already covers this ground, and the hook on top of it only reproduces the false positives v1.70.0 removed.

4. **Refresh the `_headless` note in `.claude/settings.json`.** A project arriving from v1.70.0 carries wording that tells the reader to hand-roll a `PreToolUse` entry — which v1.71.0 forbids. Step 5p item 5 is skipped for such a project, and Step 4 merges only *new* fields, so nothing else will fix it. Replace the `_headless` value with the one from `[SKELETON_PATH]/core/claude-hooks/settings.json`.

5. **Note what `AGENTSKEL_NO_ASK=1` in that file does.** A merged-remote-branch delete normally returns the tool's own approval prompt rather than a block. In a headless run there is nobody to answer a prompt, so the file turns that ask back into a block — the same reason the other four tools' wrappers set it.

Include the project-file changes in the Step 6 commit; the Skeleton Version bump goes in the Step 5 memory commit.

---

## Step 5r — Migration: → v1.72.0 (backlog sweep: seven guard defects)

**Skip this step if the project is already on skeleton v1.72.0+.**

Every fix in this release lives in a hook *script*, which Step 4's "Refresh
enforcement hooks" table already re-copies for each tool in Supported Tools. So
there is no new file to install and nothing to hand-edit — but there are
behaviour changes to tell the user about, and one of them can surprise.

1. **Confirm the refresh actually ran** for every tool in Supported Tools:
   `pre-bash-safety.sh` (and each tool's wrapper), `pre-commit-check.sh`,
   `pre-edit-check.sh` and `stop-verify.sh` must match the skeleton. `diff` each
   one; a project that skipped Step 4 gets none of this.

2. **Tell the user what changes in behaviour:**
   - **Editing a hook script or a hook config is now refused** from inside a
     session. Through Edit/Write everywhere except Cursor (its edit hook fires
     after the write). Through `rm`, `mv`, `chmod -x` or a truncating redirect
     **only where the engine is wired** — which since v1.70.0 is every tool
     except interactive Claude Code, so on a Claude-only project just the
     Edit/Write half applies. Installing is unaffected: `chmod +x` and `cp`
     still work, which is how this very step installs them. Cursor is not
     covered for Edit/Write, because its edit hook fires after the write.
   - **A commit that carries a git global option is now checked.**
     `git -C <dir> commit`, `git -c x=y commit` and a path-qualified
     `/usr/bin/git commit` previously skipped the skeleton VERSION/README
     checks. A project whose markers disagree will start seeing those blocks
     on commands that used to pass.
   - **A new, non-blocking stop notice** appears when the newest project commit
     is newer than the newest `.memory/CHANGELOG.md` commit. It never blocks.
   - **Fewer false blocks.** When the command reader cannot run, the fallback no
     longer matches a destructive word inside an ordinary one — `confirmed`,
     `performed` and `warm` used to be refused.

3. **A crashed rule engine now blocks** instead of allowing, in the four
   non-Claude tools. If a project has a flaky `python3` in its agent
   environment, that surfaces here as blocks rather than as silence. Fix the
   environment; do not re-disable the check.

4. **Restart the AI tool** so the changed hook scripts are picked up.

Include the project-file changes in the Step 6 commit; the Skeleton Version bump goes in the Step 5 memory commit.

---

## Step 5x — Adding New Migration Steps

When a breaking skeleton version requires project-level migration, add a new
migration step here following this pattern:

```
## Step 5[letter] — Migration: v[OLD] to v[NEW] ([short description])

Skip this step if the project is already on skeleton v[NEW]+.

If the project's recorded skeleton version is < [NEW], the following one-time
migration is required:

[numbered steps with exact commands and file changes]

Include these changes in the Step 5 memory commit and the Step 6 project files commit.
```

**Important:** Breaking changes to the skeleton MUST include a corresponding migration
step here. This is enforced by the task-completion checklist. See the CHANGELOG entry
for details on what changed and why migration is needed.

---

## Step 6 — Commit Project Files

Only include tool-specific files for tools listed in `Supported Tools`:

```bash
git add .agents/ AGENTS.md .github/CODEOWNERS .gitignore scripts/install-agent.sh
# Add only tool-specific files that exist (based on Supported Tools):
# claude: .claude/ CLAUDE.md .claudeignore
# antigravity: .agent GEMINI.md
# cursor: .cursor/
# copilot: .github/copilot-instructions.md
# windsurf: .windsurf/
git commit -m "[chore] sync agent setup to skeleton v[CURRENT_VERSION]

Changes applied from skeleton CHANGELOG:
[paste each applied change as a bullet point]

Skipped (not applicable):
[paste each skipped change with reason]

git push origin chore/sync-skeleton-v[CURRENT_VERSION]
```

---

## Step 7 — Open PR for Review

```bash
gh pr create \
  --title "Sync agent setup to skeleton v[CURRENT_VERSION]" \
  --body "$(cat <<'EOF'
## Skeleton sync: v[PROJECT_VERSION] -> v[CURRENT_VERSION]

### Applied
[bullet list of applied changes]

### Adapted (with project-specific modifications)
[bullet list of adapted changes and what was changed]

### Skipped (not applicable)
[bullet list of skipped changes and reason]

### Memory files
`.memory/CONFIG.md` Skeleton Version updated to v[CURRENT_VERSION] (already pushed to ai-memory).

### After merge — for teammates pulling this branch
External skill symlinks under `.agents/skills/` are gitignored (machine-local). They do not arrive with `git pull`. Your AI agent's `session-start` workflow detects this and runs `scripts/install-agent.sh` automatically on next session start. If your shared `~/.agentskel/skills/` store does not yet contain a pack listed in `.agents/skills/.gitignore`, session-start will surface the missing pack and offer to run the `update-external-skills` workflow.

If you want to run the script manually before opening your agent: `bash scripts/install-agent.sh`.

**Review notes:** Check that adapted changes correctly reflect [PLATFORM]-specific commands and paths.
EOF
)" \
  --base [DEFAULT_BRANCH]
```

**Do NOT merge yourself.** The tech lead or project owner must review before merge.

---

## Step 8 — Session Reload

After sync is complete, re-execute the **`session-start`** skill (full procedure,
Steps 1–8) including a re-read of all `.agents/rules/` files. Rules, skills, and
workflows may have changed — the agent must internalize the updated versions before
continuing any other work.

**Tell the user to restart their AI tool** if the sync touched any hook config (`.cursor/hooks.json`, `.windsurf/hooks.json`, `.gemini/settings.json`, `.claude/settings.json`, `.codex/hooks.json`). Most tools load hook configuration once at session start — they don't pick up edits live:

- Cursor: requires session restart for `.cursor/hooks.json` reload.
- Windsurf: hooks are merged from multiple paths at session start; restart picks up workspace changes.
- Claude Code: settings.json is read once per session; restart required for hook changes (skill/rule files are watched live).
- Codex: project hooks load at session start when the repo is trusted.
- Gemini CLI: settings.json + extension manifest read at startup; user must restart `gemini`.

Skill, workflow, prompt, and rule changes are usually picked up live (Claude Code watches `.claude/skills/`, Gemini supports `/skills reload`, etc.) — only hook config changes hard-require a restart.

---

## Classifying Changes: Quick Reference

| Change type | Decision |
|-------------|----------|
| Workflow logic, new rule, policy update | Apply |
| Generic tool reference (e.g. "run static analysis") | Adapt — replace with project-specific command |
| Rule for a platform or feature this repo doesn't use | Skip |
| Change already present in this repo (implemented ahead of skeleton) | Skip — note "already applied" |
| New memory file added to templates (e.g. `CONFIG.md`) | Apply — create the file in `.memory/` from the template, populating from existing memory where possible (see Step 5b) |

---

## GitHub Fetch Reference

Use these commands only when no local skeleton clone is available and the user chose option B in Pre-Flight step 3. Requires `gh` CLI installed and authenticated (`gh auth login`).

| File | Command |
|------|---------|
| `VERSION` | `gh api repos/[ORG]/[SKELETON_REPO]/contents/VERSION --jq '.content' \| base64 -d` |
| `CHANGELOG.md` | `gh api repos/[ORG]/[SKELETON_REPO]/contents/CHANGELOG.md --jq '.content' \| base64 -d` |
| `AGENTS.md.template` | `gh api repos/[ORG]/[SKELETON_REPO]/contents/core/AGENTS.md.template --jq '.content' \| base64 -d` |
| Memory template | `gh api repos/[ORG]/[SKELETON_REPO]/contents/core/memory/[FILENAME] --jq '.content' \| base64 -d` |
| Rule template | `gh api repos/[ORG]/[SKELETON_REPO]/contents/core/rules/[FILENAME] --jq '.content' \| base64 -d` |
| Workflow template | `gh api repos/[ORG]/[SKELETON_REPO]/contents/roles/dev/workflows/[FILENAME] --jq '.content' \| base64 -d` |
| `cursor-rule.mdc.template` | `gh api repos/[ORG]/[SKELETON_REPO]/contents/core/cursor-rule.mdc.template --jq '.content' \| base64 -d` |
| `copilot-instructions.md.template` | `gh api repos/[ORG]/[SKELETON_REPO]/contents/core/copilot-instructions.md.template --jq '.content' \| base64 -d` |
| `windsurf-rule.md.template` | `gh api repos/[ORG]/[SKELETON_REPO]/contents/core/windsurf-rule.md.template --jq '.content' \| base64 -d` |

---

## Notes

- Never commit sync changes directly to the default branch.
- The ai-memory branch (`CONFIG.md` update) does not need a PR — it is internal agent state.
- If a skip is later reversed (the feature is adopted), re-run this workflow or apply the change manually and remove it from Intentional Deviations.

---

## Final Step — Task Completion Checklist

Before responding to the user or starting the next task, run the Task Completion Checklist
from `core-behavior.md`. This is not optional.

At minimum:
- Update **RESUME.md** with task outcome
- Write **TIME_LOG.md** entry (if this was an implementation task)
- Write **CHANGELOG entry** (if any files changed)
- Update **SYMBOLS.md / MAP.md** (if structure changed)

### Post-Sync Workflow/Skill Triage

After task-completion, triage the pending list:

1. Read `SYNC PENDING TRIAGE:` from `.memory/RESUME.md` Session Notes.
2. If the value is `none` or the entry is absent — skip.
3. For each workflow/skill name in the list:
   - Check if it appears in RESUME.md `In-Progress` or Session Notes as currently active.
   - **If active:** re-read `.agents/workflows/[name].md` or
     `.agents/skills/[name]/SKILL.md`. Tell the user:
     > "[name] was updated in this sync and is currently active. Continuing with
     > the new version from [phase/step where session left off]."
   - **If not active:** add to the surface list.
4. Tell the user:
   > "Updated in this sync — re-read on next invocation: [list of non-active names]."
5. Remove the `SYNC PENDING TRIAGE:` line from Session Notes.
