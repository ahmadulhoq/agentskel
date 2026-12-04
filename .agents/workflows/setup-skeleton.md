---
name: setup-skeleton
description: When setting up agentskel on a project for the first time. Run once per project to install memory, rules, skills, workflows, entry points, and standards.
---

# Setup Skeleton Workflow

**Purpose:** Set up everything needed for agentic development on a project repo — memory files, rules, workflows, skills, entry points (AGENTS.md, CLAUDE.md, GEMINI.md, native tool configs), and CODEOWNERS.

**Scope:** This is a setup mission only. Do NOT modify any application code.

---

## Step 0 — Identify install mode

Before gathering inputs, ask the user what install mode applies:

- **A) Single-project** — This repo is a single platform. Install at root (default).
- **B) Workspace platform** — This is one platform inside a workspace. A workspace
  dispatcher exists at the parent directory (`../.agentskel-workspace.yml`). Install
  here as a platform subdir.
- **C) Workspace dispatcher** — Set up workspace dispatcher at root (no project
  code here, just routing to subdirs). **Use `setup-workspace` workflow instead,
  not this one.** Redirect the user.

**Auto-detect hints:**
- If parent directory has `.agentskel-workspace.yml` → suggest B.
- If CWD has no git repo (or CWD is not a project root) and has subdirs with git repos → suggest C.
- Otherwise default to A.

**If user picks C:** Stop this workflow. Tell user to run `setup-workspace` workflow
at this directory.

**If user picks A or B:** Continue to Step 1. For mode B, also collect the workspace
root path (typically `..`) — this will be used in Step 9 to update the workspace config.

---

## Step 1 — Gather required information

Ask the user for the following. Do not proceed until all are confirmed.

| Input | Example |
|-------|---------|
| Platform | `android` / `ios` / `backend` |
| App name | `My App` |
| GitHub slug | `org/my-app-android` |
| Default branch | `development` (or `main`) |
| Lead engineer GitHub handle | `lead-dev` |
| Leads team name (without org) | `android-leads` |
| GitHub org | `my-org` |
| Skeleton path on disk | Auto-resolved — do not ask the user unless all auto-resolve steps fail. Resolution order: (1) `Skeleton Path` in `.memory/CONFIG.md` if present; (2) `$CLAUDE_PLUGIN_ROOT` if set and contains `VERSION`; (3) `~/.agentskel/skeleton/` if present; (4) `../agentskel` (legacy probe); (5) not found → clone automatically: `git clone https://github.com/ahmadulhoq/agentskel ~/.agentskel/skeleton`. Clone failure → stop and report. Once resolved to `~/.agentskel/skeleton/`, pull latest: `git -C ~/.agentskel/skeleton pull --ff-only origin main 2>/dev/null \|\| warn`. |
| Blueprint path on disk (optional) | e.g. `../my-blueprint` (only for multi-project teams) |
| Supported tools | Comma-separated: `claude`, `antigravity`, `cursor`, `copilot`, `windsurf`, `codex`. Ask which tools the team uses. `AGENTS.md` is always installed. |

Present the collected values to the user and ask for explicit confirmation before continuing.

---

## Step 2 — Pre-flight checks

1. Confirm the current working directory is the target project repo (not the skeleton).
2. Confirm `git status` is clean — no uncommitted changes.
3. Confirm the `ai-memory` branch does NOT already exist:
   ```bash
   git branch -a | grep ai-memory
   ```
   If it exists, stop and notify the user — this repo may already be set up.
4. Confirm `.memory/` directory does NOT already exist as a worktree.
5. Confirm the skeleton (agentskel) is accessible at `[SKELETON_PATH]` (auto-resolved in Step 1).

---

## Step 3 — Create the ai-memory branch and worktree

The ai-memory branch is orphaned — it never touches the default branch and needs no review.

```bash
# Create orphaned ai-memory branch
git checkout --orphan ai-memory
git rm -rf .
git commit --allow-empty -m "init: ai-memory branch"
git push origin ai-memory

# Explicitly pin the GitHub default branch — on a brand-new repo, pushing
# ai-memory first would otherwise make it the default on GitHub.
gh repo edit [GITHUB_SLUG] --default-branch [DEFAULT_BRANCH]

# Return to default branch
git checkout [DEFAULT_BRANCH]
```

**Gate — verify branch before continuing:**
```bash
git branch --show-current
# Must output: [DEFAULT_BRANCH]
# If output is anything else (e.g. "ai-memory"), STOP.
# Do not run git worktree add or any further steps until resolved manually.
```

```bash
# Mount ai-memory as a worktree at .memory/
git worktree add .memory ai-memory
```

---

## Step 3b — Create the setup branch

All project files (`.agents/`, `CLAUDE.md`, `CODEOWNERS`, `.gitignore`) go on a dedicated branch so the team can review them before they land on `[DEFAULT_BRANCH]`.

```bash
git checkout -b chore/setup-skeleton
```

All subsequent file creation (Steps 4-7) happens on this branch.

---

## Step 4 — Populate memory files

Read each template from `[SKELETON_PATH]/core/memory/` and create the corresponding file in `.memory/`, replacing all placeholder tokens:

| Token | Replace with |
|-------|-------------|
| `[PLATFORM]` | platform (e.g. `Android`) |
| `[APP_NAME]` | app name (e.g. `My App`) |
| `[REPO_SHORT_NAME]` | Short repo name (e.g. `my-app-android`) |
| `[GITHUB_SLUG]` | GitHub slug (e.g. `org/my-app-android`) |
| `[DEFAULT_BRANCH]` | default branch from Step 1 (e.g. `development`, `main`, `master`) |
| `[SKELETON_VERSION]` | current skeleton version from `[SKELETON_PATH]/VERSION` |
| `[SUPPORTED_TOOLS]` | comma-separated tool list from Step 1 (e.g. `claude, cursor`) |

**Files to create in `.memory/`:**

- `CONFIG.md` — fill all placeholders including `[SUPPORTED_TOOLS]`; set `Status: pilot`
- `RULES.md` — fill `[APP_NAME]` placeholder; leave Project Context and Project Rules sections for the team to populate
- `MAP.md` — fill placeholders; leave module content blank (cartographer will populate it)
- `SYMBOLS.md` — fill placeholders; leave symbol content blank (cartographer will populate it)
- `RESUME.md` — set Status: `IDLE`, all other fields blank
- `VERSIONS.md` — fill `[DEFAULT_BRANCH]` and `[SKELETON_VERSION]`; leave dependency rows blank (sync-versions + check-dependencies will populate them)
- `CONVENTIONS.md` — fill placeholders; leave content blank (team to fill in)
- `SACRED.md` — fill placeholders; leave content blank (cartographer will populate it)
- `TECH_DEBT.md` — fill placeholders; leave rows blank
- `NEEDS_REVIEW.md` — fill placeholders; leave rows blank
- `LESSONS.md` — fill placeholders; leave rows blank
- `CHANGELOG.md` — fill placeholders; add one entry: `[today] — initial agentic setup via setup-skeleton workflow`
- `TIME_LOG.md` — fill placeholders; leave rows blank
- `DEPENDENCY_ALERTS.md` — create with empty Active Alerts section
- `DEPENDENCY_HISTORY.md` — create with header comment only; first entry will be added at first release
- `BACKLOG.md` — fill `[APP_NAME]`; leave item rows empty

Commit all memory files to the ai-memory branch:
```bash
git -C .memory add -A
git -C .memory commit -m "setup-skeleton: initialise memory files"
git -C .memory push origin ai-memory
```

---

## Step 5 — Set up .agents/ structure

Create `.agents/rules/`, `.agents/workflows/`, `.agents/skills/`, and `.agents/standards/` directories.

**Rules** — copy from `[SKELETON_PATH]/core/rules/` and customise for platform:

- `.agents/rules/core-behavior.md` — from `[SKELETON_PATH]/core/rules/core-behavior.md`
- `.agents/rules/security-non-negotiables.md` — from `[SKELETON_PATH]/core/rules/security-non-negotiables.md`; add any platform-specific security rules (e.g. Android: never modify Keystore files, never trust intent extras without validation)
- `.agents/rules/repo-rules.md` — create with header only. This file is for project-specific rules that are unique to this repo (e.g. sacred patterns, domain constraints). It is never overwritten by setup or sync.

**Workflows** — copy from `[SKELETON_PATH]/roles/dev/workflows/`. Platform-specific notes:

| Workflow | Android | iOS | Backend |
|----------|---------|-----|---------|
| `cartographer.md` | yes | yes | yes |
| `develop-feature.md` | yes | yes | yes |
| `fix-tech-debt.md` | yes | yes | yes |
| `hotfix.md` | yes | yes | yes |
| `parity-check.md` | yes | yes | yes |
| `sync-skeleton.md` | yes | yes | yes |
| `check-skeleton.md` | yes | yes | yes |
| `sync-versions.md` | yes — fill in actual version file paths (`libs.versions.toml`, `Dependencies.kt`, etc.) | yes — fill in `Package.swift` / `Podfile` | yes — fill in relevant files |
| `check-dependencies.md` | yes | yes | yes |
| `update-conventions.md` | yes — trim reference table to Android/Kotlin sections | yes — trim reference table to iOS/Swift sections | yes — trim to matching backend stack section |
| `cut-release.md` | yes — fill in variant table and CI workflow names | yes — fill in CI workflow names | not applicable |
| `janitor.md` | yes | yes | yes |

For each workflow copied, fill in any `[TODO: platform-specific]` markers with the actual platform details.

**Standards** — copy from `[SKELETON_PATH]/roles/dev/standards/` into `.agents/standards/` and trim to the project's platform:

| Standard | Setup action |
|----------|-------------|
| `ARCHITECTURE.md` | Remove `<!-- PLATFORM: ... -->` sections for other platforms. Keep universal sections and the project's platform section(s). |
| `STYLE_GUIDE.md` | Remove `<!-- PLATFORM: ... -->` sections for other platforms. Keep universal sections and the project's language section(s). |
| `DEPENDENCY_MANAGEMENT.md` | Remove `<!-- PLATFORM: ... -->` sections for other platforms. Keep universal sections and the project's platform section(s). |
| `GIT_WORKFLOW.md` | Copy as-is. |
| `API_CONTRACT.md` | Copy as-is (stub — to be filled when backend is onboarded). |
| `ANDROID_ARCHITECTURE.md` | Copy only for Android projects. Adapt examples to match project domain. |
| `IOS_ARCHITECTURE.md` | Copy only for iOS projects. Adapt examples to match project domain. |

Platform sections in these files are marked with `<!-- PLATFORM: X -->` and `<!-- END PLATFORM: X -->` HTML comments. Remove the irrelevant platform blocks entirely (including the comment markers) so the installed copy reads cleanly for the project's stack.

**Skills** — copy from `[SKELETON_PATH]/core/skills/` (procedural) and `[SKELETON_PATH]/roles/dev/skills/` (domain):

Procedural (copy unchanged):
- `.agents/skills/session-start/SKILL.md` — from `core/skills/session-start/`
- `.agents/skills/task-completion/SKILL.md` — from `core/skills/task-completion/`
- `.agents/skills/git-flow/SKILL.md` — from `core/skills/git-flow/`

Domain (copy, then trim platform sections):
- `.agents/skills/developer/SKILL.md` — from `roles/dev/skills/developer/`
- `.agents/skills/test-engineer/SKILL.md` — from `roles/dev/skills/test-engineer/`
- `.agents/skills/code-reviewer/SKILL.md` — from `roles/dev/skills/code-reviewer/`
- `.agents/skills/task-planner/SKILL.md` — from `roles/dev/skills/task-planner/`
- `.agents/skills/domain-expert/SKILL.md` — from `roles/dev/skills/domain-expert/` (rename and fill in project domain)

Domain skills (`developer`, `code-reviewer`, `test-engineer`) contain `<!-- PLATFORM: X -->` markers — the same format as standards. After copying, remove platform sections for other platforms. Keep the project's platform section(s) and any unmarked universal content.

---

## Step 5b — Generate .claude/skills/ stubs (Claude Code)

**Skip this step if `claude` is not in Supported Tools.**

Claude Code auto-discovers project-level skills from `.claude/skills/<name>/SKILL.md` (directory format — each skill is its own directory with `SKILL.md` as the entrypoint). Flat `.claude/skills/<name>.md` files are silently ignored. Generate a lightweight stub for each skill and workflow in `.agents/` in the directory format.

```bash
mkdir -p .claude/skills
```

For each file matching `.agents/skills/*/SKILL.md` and `.agents/workflows/*.md`:

1. Read the YAML frontmatter (`name` and `description` fields).
2. Create the stub directory and SKILL.md: `mkdir -p .claude/skills/[name] && write to .claude/skills/[name]/SKILL.md`.
3. Stub format:

```markdown
---
description: [description from frontmatter]
---

Read and follow the full [skill|workflow] at `[relative path to the source file]`.
```

This generates stubs automatically — no separate template files to maintain.
When skills or workflows are added/removed, re-running setup or sync regenerates the stubs.

---

## Step 5b1 — Generate .gemini/skills/ stubs (Gemini CLI / Antigravity)

**Skip this step if `antigravity` is not in Supported Tools.**

Gemini CLI discovers workspace skills from `.gemini/skills/<name>/SKILL.md` (directory format — same agentskills.io open standard as Claude). Gemini also supports `.agents/skills/<name>/SKILL.md` as an interop alias and reads it directly, so first-party skills already in `.agents/skills/` are discovered without stubs.

**Why we still generate `.gemini/skills/` stubs:** agentskel's workflows live in `.agents/workflows/*.md`, which Gemini's auto-discovery does NOT scan. Without stubs, the 33 workflows would be invisible to Gemini as skills. Stubs in `.gemini/skills/` surface them as discoverable skills with full progressive disclosure, slash-command auto-binding (`/develop-feature`, `/debug-issue`, etc.), and `/skills disable/enable` control.

```bash
mkdir -p .gemini/skills
```

For each file matching `.agents/skills/*/SKILL.md` and `.agents/workflows/*.md`:

1. Read the YAML frontmatter (`name` and `description` fields).
2. Create the stub directory and SKILL.md: `mkdir -p .gemini/skills/[name] && write to .gemini/skills/[name]/SKILL.md`.
3. Stub format (same as Claude — single source of truth for both tools):

```markdown
---
name: [name from frontmatter]
description: [description from frontmatter, normalized to a single line]
---

Read and follow the full [skill|workflow] at `[relative path to the source file]`.
```

---

## Step 5b1a — Generate .cursor/rules/<name>.mdc stubs (Cursor)

**Skip this step if `cursor` is not in Supported Tools.**

Cursor reads `.cursor/rules/*.mdc` files. Generate one per skill and workflow with `alwaysApply: false` so Cursor invokes them on description match (agent-requested). The existing always-on `.cursor/rules/agentskel.mdc` stays as the core rule. The per-name rules give Cursor discoverable, scoped procedural guidance.

```bash
mkdir -p .cursor/rules
```

For each file matching `.agents/skills/*/SKILL.md` and `.agents/workflows/*.md`:

1. Read frontmatter `description`.
2. Write `.cursor/rules/<name>.mdc`:

```markdown
---
description: [description from frontmatter]
alwaysApply: false
---

Read and follow the full [skill|workflow] at `[source path]`.
```

---

## Step 5b1b — Generate .windsurf/workflows/<name>.md (Windsurf slash commands)

**Skip this step if `windsurf` is not in Supported Tools.**

Windsurf has first-class workflows at `.windsurf/workflows/<name>.md`, invoked via `/<name>`. Without these, every agentskel workflow is buried inside one always-on rule file (and not slash-invokable).

```bash
mkdir -p .windsurf/workflows
```

For each file matching `.agents/workflows/*.md`:

1. Read frontmatter `description`.
2. Write `.windsurf/workflows/<name>.md`:

```markdown
# /<name>

<description from frontmatter>

Read and follow the full workflow at `<source path>`.
```

Note: Windsurf workflows are markdown only (no required frontmatter). 12k char limit per file.

---

## Step 5b1c — Generate .github/prompts/<name>.prompt.md (GitHub Copilot)

**Skip this step if `copilot` is not in Supported Tools.**

Copilot reads `.github/prompts/*.prompt.md` slash-invokable prompt files. Each becomes `/<name>` in Copilot Chat / Agent mode.

```bash
mkdir -p .github/prompts
```

For each file matching `.agents/workflows/*.md`:

1. Read frontmatter `description`.
2. Write `.github/prompts/<name>.prompt.md`:

```markdown
---
description: [description from frontmatter]
mode: agent
---

Read and follow the full workflow at `<source path>`.
```

---

## Step 5b2 — Generate .claude/rules/ (Claude Code native auto-load)

**Skip this step if `claude` is not in Supported Tools.**

Claude Code natively auto-loads all `.md` files in `.claude/rules/` — no instruction
chain needed. Copy rules here so they are enforced even if the agent skips session-start.

```bash
mkdir -p .claude/rules
```

Copy from `[SKELETON_PATH]/core/claude-rules/`:
1. `core-behavior.md` → `.claude/rules/core-behavior.md`
2. `security.md` → `.claude/rules/security.md`
3. `bootstrap.md` → `.claude/rules/bootstrap.md`

If `.agents/rules/repo-rules.md` exists (project-specific rules), also copy it to
`.claude/rules/repo-rules.md`.

---

## Step 5b3 — Install enforcement hooks

Enforcement hooks block commits whose skill/workflow descriptions exceed the
1024-char spec limit, block destructive shell commands (every tool with hooks,
since v1.69.0), and auto-pull before ai-memory pushes. Install for each
supported tool.

The destructive-command hook has **one rule engine** in every tool:
`[SKELETON_PATH]/core/claude-hooks/pre-bash-safety.sh` plus its two helpers,
`pre-bash-heredocs.py` and `pre-bash-commands.py`, which must sit in the same
folder. From v1.70.0 Claude Code does NOT wire this hook at all — auto mode's classifier
covers it — so the paragraph below applies to the other tools. The file is still installed at
`.claude/hooks/pre-bash-safety.sh`.
Every other tool installs it as `pre-bash-safety-engine.sh` next to that tool's
thin wrapper (`core/<tool>-hooks/pre-bash-safety.sh`), which converts the tool's
hook JSON and blocks, instead of asking, for a merged remote-branch delete.

Every tool's `pre-commit-check.sh` calls `check-skill-descriptions.py` from its
own directory, so that file is copied next to it for **every** tool below. One
source: `[SKELETON_PATH]/core/claude-hooks/check-skill-descriptions.py`.

**Claude Code** (if `claude` in Supported Tools):
```bash
mkdir -p .claude/hooks
```
1. Copy `[SKELETON_PATH]/core/claude-hooks/pre-commit-check.sh` and `check-skill-descriptions.py` → `.claude/hooks/`
2. Copy `[SKELETON_PATH]/core/claude-hooks/pre-memory-push.sh` → `.claude/hooks/pre-memory-push.sh`
3. Copy `[SKELETON_PATH]/core/claude-hooks/pre-edit-check.sh` → `.claude/hooks/pre-edit-check.sh`
4. Copy `[SKELETON_PATH]/core/claude-hooks/stop-verify.sh` → `.claude/hooks/stop-verify.sh`
5. Copy `[SKELETON_PATH]/core/claude-hooks/run` (the hook dispatcher — every config entry invokes this, and without it no hook is found), `pre-bash-safety.sh`, `pre-bash-heredocs.py` and `pre-bash-commands.py` → `.claude/hooks/`, and `chmod +x` the dispatcher. **From v1.70.0 the Claude settings template does NOT wire `pre-bash-safety.sh`** — Claude Code's auto mode reviews each tool call with a classifier, so the skeleton's blocklist stands down there. The files are still installed so a project can re-enable it with one entry under `PreToolUse` → `Bash`, and so `sync-skeleton` keeps them current. Every other tool still wires it; those have no classifier.
6. `chmod +x .claude/hooks/*.sh .claude/hooks/run` (the `*.sh` glob does NOT match `run`)
7. If `.claude/settings.json` does not exist, copy `[SKELETON_PATH]/core/claude-hooks/settings.json` → `.claude/settings.json`

8. If `.claude/settings.json` already exists: merge the `hooks` section from the template, **and reconcile `permissions.allow` by hand.** A merge cannot remove, so a project installed before v1.70.0 keeps both its broad allow rules and its wired `pre-bash-safety.sh` entry — ending up on the v1.70.0 skeleton with none of its actual change. Remove any `PreToolUse` → `Bash` entry running `pre-bash-safety.sh`, and replace the broad patterns (`Bash(git push *)`, `Bash(git checkout *)`, `Bash(git branch*)`, `Bash(git stash*)`, `Bash(git worktree*)`, `Bash(git fetch*)`, `Bash(git pull*)`, `Bash(git remote*)`, `Bash(gh pr *)`, `Bash(gh issue *)`, `Bash(find *)`) with the narrow ones from the template. Keep any project-specific entries.
9. **Always** copy `[SKELETON_PATH]/core/claude-hooks/settings.headless.json` → `.claude/settings.headless.json` and `settings.headless.README.md` beside it — whichever of 7 or 8 applied. It is inert unless something loads it. This is the re-wire for sessions that get **no classifier**: auto mode is the starting mode for interactive terminal and VS Code sessions, but it is off by default for `claude -p` and the Agent SDK, where hooks still run. Tell the user: if anything here runs Claude Code headless (CI, scripts), point that run's `--settings` at the file, or merge its `hooks` and `env` into a settings file that **nothing interactive loads** — not `.claude/settings.json`, which every interactive session also loads. **Only for runs inside this project**: this config is fail-closed, so merged into a user- or bot-level settings file it denies every Bash call in any checkout without `.claude/hooks/run`, including the `cd` that would recover. **Also set `AGENTSKEL_NO_ASK=1` in the CI environment itself** — the `env` route is unverified. `settings.headless.README.md` beside it explains all of this.

**Gemini CLI / Antigravity** (if `antigravity` in Supported Tools):
```bash
mkdir -p .gemini/hooks
```
1. Copy `[SKELETON_PATH]/core/gemini-hooks/pre-commit-check.sh` → `.gemini/hooks/pre-commit-check.sh`, and `[SKELETON_PATH]/core/claude-hooks/check-skill-descriptions.py` → `.gemini/hooks/`
2. Copy `[SKELETON_PATH]/core/gemini-hooks/pre-memory-push.sh` → `.gemini/hooks/pre-memory-push.sh`
3. Copy `[SKELETON_PATH]/core/gemini-hooks/pre-edit-check.sh` → `.gemini/hooks/pre-edit-check.sh`
4. Copy `[SKELETON_PATH]/core/gemini-hooks/stop-verify.sh` → `.gemini/hooks/stop-verify.sh`
5. Copy `[SKELETON_PATH]/core/claude-hooks/run` → `.gemini/hooks/run` (`chmod +x`; each tool loads its own hook folder, so the dispatcher is copied into each), `[SKELETON_PATH]/core/gemini-hooks/pre-bash-safety.sh` → `.gemini/hooks/pre-bash-safety.sh` (the wrapper), `[SKELETON_PATH]/core/claude-hooks/pre-bash-safety.sh` → `.gemini/hooks/pre-bash-safety-engine.sh` (the rules), and `[SKELETON_PATH]/core/claude-hooks/pre-bash-heredocs.py`, `pre-bash-commands.py` → `.gemini/hooks/`
6. `chmod +x .gemini/hooks/*.sh .gemini/hooks/run` (the `*.sh` glob does NOT match `run`)
7. If `.gemini/settings.json` does not exist, copy `[SKELETON_PATH]/core/gemini-hooks/settings.json` → `.gemini/settings.json`
8. If `.gemini/settings.json` already exists, merge the `hooks` block from the template (the `agentskel-pre-bash-safety` entry goes first under `run_shell_command`).

Gemini hooks use a different I/O contract than Claude's (JSON stdin/stdout, different event names: `BeforeTool`/`AfterAgent`). The Gemini scripts are dedicated bash files in `core/gemini-hooks/` — not the same scripts as Claude's.

**Cursor** (if `cursor` in Supported Tools):
```bash
mkdir -p .cursor/hooks
```
1. Copy `[SKELETON_PATH]/core/cursor-hooks/pre-commit-check.sh` → `.cursor/hooks/pre-commit-check.sh`, and `[SKELETON_PATH]/core/claude-hooks/check-skill-descriptions.py` → `.cursor/hooks/`
2. Copy `[SKELETON_PATH]/core/cursor-hooks/pre-memory-push.sh` → `.cursor/hooks/pre-memory-push.sh`
3. Copy `[SKELETON_PATH]/core/cursor-hooks/pre-edit-check.sh` → `.cursor/hooks/pre-edit-check.sh`
4. Copy `[SKELETON_PATH]/core/cursor-hooks/stop-verify.sh` → `.cursor/hooks/stop-verify.sh`
5. Copy `[SKELETON_PATH]/core/cursor-hooks/pre-bash-safety.sh` → `.cursor/hooks/pre-bash-safety.sh` (the wrapper), `[SKELETON_PATH]/core/claude-hooks/pre-bash-safety.sh` → `.cursor/hooks/pre-bash-safety-engine.sh` (the rules), and `[SKELETON_PATH]/core/claude-hooks/pre-bash-heredocs.py`, `pre-bash-commands.py` → `.cursor/hooks/`
6. Copy `[SKELETON_PATH]/core/claude-hooks/run` → `.cursor/hooks/run` (the hook dispatcher — every entry in the config invokes it, so without it **no hook runs at all**: each entry warns on stderr and allows, which in practice means the tool is installed and unguarded)
7. `chmod +x .cursor/hooks/*.sh .cursor/hooks/run` (the `*.sh` glob does NOT match `run` — it has no extension, and the finder's `-x` test makes a non-executable dispatcher identical to a missing one)
8. Copy `[SKELETON_PATH]/core/cursor-hooks/hooks.json` → `.cursor/hooks.json` (workspace root — NOT `.cursor/hooks/`; pre-v1.62.0 path was wrong and Cursor silently ignored it)

Cursor hook scripts use Cursor's own I/O contract — `command` at the top level of stdin JSON; `{"permission":"allow"|"deny", "user_message", "agent_message"}` JSON on stdout. Not the same as Claude's scripts.

**Windsurf** (if `windsurf` in Supported Tools):
```bash
mkdir -p .windsurf/hooks
```
1. Copy from `[SKELETON_PATH]/core/windsurf-hooks/`:
   - `pre-commit-check.sh` → `.windsurf/hooks/pre-commit-check.sh`
   - `pre-memory-push.sh` → `.windsurf/hooks/pre-memory-push.sh`
   - `pre-edit-check.sh` → `.windsurf/hooks/pre-edit-check.sh`
   - `stop-verify.sh` → `.windsurf/hooks/stop-verify.sh`
   - and `[SKELETON_PATH]/core/claude-hooks/check-skill-descriptions.py` → `.windsurf/hooks/`
   - and `[SKELETON_PATH]/core/claude-hooks/run` → `.windsurf/hooks/run` (the hook dispatcher — every entry in the config invokes it, so without it **no hook runs at all**: each entry warns on stderr and allows, which in practice means the tool is installed and unguarded)
   - copy `[SKELETON_PATH]/core/windsurf-hooks/pre-bash-safety.sh` → `.windsurf/hooks/pre-bash-safety.sh` (the wrapper), `[SKELETON_PATH]/core/claude-hooks/pre-bash-safety.sh` → `.windsurf/hooks/pre-bash-safety-engine.sh` (the rules), and `[SKELETON_PATH]/core/claude-hooks/pre-bash-heredocs.py`, `pre-bash-commands.py` → `.windsurf/hooks/`
2. `chmod +x .windsurf/hooks/*.sh .windsurf/hooks/run` (the `*.sh` glob does NOT match `run` — it has no extension, and the finder's `-x` test makes a non-executable dispatcher identical to a missing one)
3. Copy `[SKELETON_PATH]/core/windsurf-hooks/hooks.json` → `.windsurf/hooks.json`

Notes:
- Windsurf's `hooks.json` uses `post_cascade_response` (not `stop` — Windsurf has no `stop` event). Pre-v1.62.0 installs referenced `stop` and the hook was silently dead.
- Windsurf scripts read `tool_info.command_line` from stdin (NOT `tool_input.command` like Claude/Codex). Pre-v1.62.2 sourced scripts from `core/claude-hooks/`, which read the wrong JSON key — the COMMAND variable was always empty, and the hooks silently allowed every commit / push regardless of state. Scripts now live in `core/windsurf-hooks/` with the correct contract.
- `post_cascade_response` is a post-event in Windsurf — per the docs, post-hooks cannot block (exit 2 is pre-hook only). `stop-verify.sh` surfaces warnings via stderr and exits 0.

**Copilot** (if `copilot` in Supported Tools):
GitHub Copilot does NOT support hooks. The pre-v1.62.0 `.github/hooks/` install was dead code on every Copilot install. No hook installation for Copilot.

**Codex** (if `codex` in Supported Tools):
```bash
mkdir -p .codex/hooks
```
1. Copy from `[SKELETON_PATH]/core/claude-hooks/`:
   - `pre-commit-check.sh` → `.codex/hooks/pre-commit-check.sh`
   - `pre-memory-push.sh` → `.codex/hooks/pre-memory-push.sh`
   - `stop-verify.sh` → `.codex/hooks/stop-verify.sh`
   - `check-skill-descriptions.py` → `.codex/hooks/check-skill-descriptions.py`
   - `run` → `.codex/hooks/run` (the hook dispatcher — every entry in the config invokes it, so without it **no hook runs at all**: each entry warns on stderr and allows, which in practice means the tool is installed and unguarded)
   - copy `[SKELETON_PATH]/core/codex-hooks/pre-bash-safety.sh` → `.codex/hooks/pre-bash-safety.sh` (the wrapper), `[SKELETON_PATH]/core/claude-hooks/pre-bash-safety.sh` → `.codex/hooks/pre-bash-safety-engine.sh` (the rules), and `[SKELETON_PATH]/core/claude-hooks/pre-bash-heredocs.py`, `pre-bash-commands.py` → `.codex/hooks/`
2. `chmod +x .codex/hooks/*.sh .codex/hooks/run` (the `*.sh` glob does NOT match `run` — it has no extension, and the finder's `-x` test makes a non-executable dispatcher identical to a missing one)
3. Copy `[SKELETON_PATH]/core/codex-hooks/hooks.json` → `.codex/hooks.json`

After install, the user must run `codex` once in the project and accept the trust prompt so `.codex/hooks.json` activates (project hooks load only when the repo is marked trusted).

Codex's hook I/O contract is verified to match Claude's: `tool_input.command` for shell commands, exit-code-based blocking (0/2/other), stderr for rejection reason. Sourcing scripts from `core/claude-hooks/` is intentional and supported. If Codex's spec changes in a future release, the audit lives in v1.62.2 CHANGELOG.

Hook scripts are tool-specific because each tool has its own I/O contract. The scripts in each `core/<tool>-hooks/` directory follow that tool's spec. Common enforcement logic (description length via the shared `check-skill-descriptions.py`, ai-memory auto-pull, plan-gate reminder, stop-verify) is mirrored across tools but wrapped in tool-specific JSON I/O. The pre-v1.68.0 CHANGELOG/TIME_LOG commit gate was removed: it never ran in a main checkout, and turning it on would refuse the first commit of every task.

Verify the hooks before finishing (expect `0 failed` from each; these hooks fail open or closed silently, so a visual diff is not enough):
- Commit hook, all four variants: `bash [SKELETON_PATH]/core/claude-hooks/pre-commit-check.test.sh`
- Safety rules, against the installed engine: `bash [SKELETON_PATH]/core/claude-hooks/pre-bash-safety.test.sh .claude/hooks/pre-bash-safety.sh` — **this verifies the file, not the install.** From v1.70.0 Claude Code does not wire it (auto mode's classifier covers that ground), so a pass here says the engine is intact for the tools that do wire it, and for this project if it ever re-enables it.
- Safety wrappers for the other tools: `bash [SKELETON_PATH]/core/claude-hooks/pre-bash-safety-tools.test.sh`
- Every config finds its hook and runs it at the project root: `bash [SKELETON_PATH]/core/claude-hooks/hook-path-resolution.test.sh` (this runs against the skeleton's own templates, not this install — see the installed-config check below)

Then confirm **this** install actually resolves, which the suite above cannot do for you (it tests the templates). For each tool in Supported Tools, from the project root:
```bash
for t in claude gemini cursor windsurf codex; do
  [ -d ".$t/hooks" ] || continue
  [ -x ".$t/hooks/run" ] && echo "  ok   .$t/hooks/run" || echo "  MISSING .$t/hooks/run — NO HOOK WILL RUN for $t"
done
```
Every folder that exists must report `ok`. A `MISSING` line means the dispatcher copy above was skipped, and the failure is **quiet**: every hook entry in that tool's config walks to `/`, prints a line to stderr and allows the command. Nothing is blocked, nothing is checked — which is the fail-open BL-015 was about, so do not read "commands are working" as "the install is fine".

---

## Step 5c — Set up .agent/ symlink (Antigravity)

**Skip this step if `antigravity` is not in Supported Tools.**

Antigravity expects `.agent/skills/`, `.agent/rules/`, `.agent/workflows/`. Create a
symlink so both tools share the same source of truth:

```bash
ln -s .agents .agent
```

---

## Step 5d — Add AGENTS.md (universal entry point)

Generate `AGENTS.md` in the repo root. This is the self-contained entry point for all tools
(Codex CLI, Cursor, Copilot, Windsurf, and any future tool that reads `AGENTS.md`).

1. Read `[SKELETON_PATH]/core/AGENTS.md.template`.
2. Replace `[APP_NAME]` and `[PLATFORM]` tokens.
3. Generate `[SKILLS_CATALOG]` by iterating `.agents/skills/*/SKILL.md`:
   - Read the YAML frontmatter (`name` and `description` fields) from each file.
   - Build a markdown table row: `| skill-name | description | .agents/skills/skill-name/SKILL.md |`
4. Generate `[WORKFLOWS_CATALOG]` by iterating `.agents/workflows/*.md`:
   - Read the YAML frontmatter (`name` and `description` fields) from each file.
   - Build a markdown table row: `| workflow-name | description | .agents/workflows/workflow-name.md |`
5. Write the completed `AGENTS.md` to the repo root.

This uses the same frontmatter-reading logic as Step 5b (`.claude/skills/` stub generation).

---

## Step 5e — Add GEMINI.md (Antigravity entry point)

**Skip this step if `antigravity` is not in Supported Tools.**

Create `GEMINI.md` in the repo root from `[SKELETON_PATH]/core/GEMINI.md.template`, replacing `[APP_NAME]` and `[PLATFORM]`.

---

## Step 5f — Add native tool configs (Cursor, Copilot, Windsurf)

**Only create configs for tools listed in Supported Tools.** Skip this step entirely if none of `cursor`, `copilot`, `windsurf` are in the list.

For each selected tool, create the thin wrapper config:

1. **Cursor** (if `cursor` in Supported Tools) — create `.cursor/rules/agentskel.mdc` from `[SKELETON_PATH]/core/cursor-rule.mdc.template`, replacing `[APP_NAME]`.
2. **Copilot** (if `copilot` in Supported Tools) — create `.github/copilot-instructions.md` from `[SKELETON_PATH]/core/copilot-instructions.md.template`, replacing `[APP_NAME]` and `[PLATFORM]`.
3. **Windsurf** (if `windsurf` in Supported Tools) — create `.windsurf/rules/agentskel.md` from `[SKELETON_PATH]/core/windsurf-rule.md.template`, replacing `[APP_NAME]`.

Each file is a thin wrapper that tells the tool to read `AGENTS.md`. This ensures agents get bootstrapped via the tool's own config mechanism, not just AGENTS.md fallback.

---

## Step 6 — Add CLAUDE.md

**Skip this step if `claude` is not in Supported Tools.**

Create `CLAUDE.md` in the repo root from `[SKELETON_PATH]/core/CLAUDE.md.template`, replacing `[APP_NAME]` and `[PLATFORM]`.

---

## Step 6b — Add .claudeignore

**Skip this step if `claude` is not in Supported Tools.**

Create `.claudeignore` in the repo root from `[SKELETON_PATH]/core/.claudeignore`. Copy as-is — no placeholders to replace.

This file tells Claude which files to skip when reading the codebase. It prevents the agent from reading secret files, credentials, keystores, and local config that should never be surfaced.

---

## Step 7 — Set up CODEOWNERS

Create `.github/CODEOWNERS`. Use the pattern from the dependency management standard, filled in with the lead engineer handle and leads team:

**Android:**
```
# Code Owners
# Policy: see dependency management standard

# Gradle wrapper — controls Gradle version (toolchain)
/gradle/wrapper/gradle-wrapper.properties    @[LEAD_ENGINEER]

# Version catalog — controls all library and plugin versions (project dependencies)
/gradle/libs.versions.toml                   @[LEAD_ENGINEER] @[ORG]/[LEADS_TEAM]

# buildSrc constants — SDK levels and Java version are toolchain; Dependencies.kt is project dependencies
/buildSrc/src/main/java/BuildInfo.kt         @[LEAD_ENGINEER]
/buildSrc/src/main/java/Dependencies.kt      @[LEAD_ENGINEER] @[ORG]/[LEADS_TEAM]

# Root build file — controls AGP plugin version (toolchain)
/build.gradle                                @[LEAD_ENGINEER]

# CODEOWNERS itself
/.github/CODEOWNERS                          @[ORG]/[LEADS_TEAM]
```

**iOS:**
```
# Code Owners
# Policy: see dependency management standard

# Toolchain
/.xcode-version                              @[LEAD_ENGINEER]

# Project dependencies
/Package.swift                               @[LEAD_ENGINEER] @[ORG]/[LEADS_TEAM]
/Podfile                                     @[LEAD_ENGINEER] @[ORG]/[LEADS_TEAM]

# CODEOWNERS itself
/.github/CODEOWNERS                          @[ORG]/[LEADS_TEAM]
```

---

## Step 8 — Generate install-agent.sh

Create `scripts/install-agent.sh` in the project repo. This is the single command every
developer runs after cloning — it detects whether the project has ai-memory and acts
accordingly.

```bash
mkdir -p scripts
cat > scripts/install-agent.sh << 'SCRIPT'
#!/bin/bash
set -e

# install-agent.sh — Mount AI agent memory for this project.
# Run this once after cloning. Re-running is safe (idempotent).

if [ -d ".memory" ]; then
  echo "Done — .memory/ already exists. Nothing to do."
  exit 0
fi

echo "Fetching latest branches..."
git fetch origin

if git branch -r | grep -q origin/ai-memory; then
  echo "Found ai-memory branch. Mounting worktree..."
  git worktree add .memory ai-memory
  echo ""
  echo "Done — AI memory loaded at .memory/"
  echo "  Start Claude Code and begin working."
else
  echo ""
  echo "Error — This project has no AI memory yet."
  echo "  Ask your tech lead to run the setup-skeleton workflow first."
  exit 1
fi
SCRIPT
chmod +x scripts/install-agent.sh
```

Add `scripts/install-agent.sh` to the git staging in Step 9.

---

## Step 9 — Commit and open PR

> **Ordering:** Complete Steps 9b and 9c below **before** the git commands in
> "Commit". Any files they generate — external skills, regenerated `.claude/skills/`
> stubs, updated `AGENTS.md` — must be included in the setup commit.

---

### Step 9b — Register with workspace (mode B only)

**Skip if install mode is A (single-project).**

If install mode B (workspace platform):
1. `cd` to the workspace root (parent directory or user-specified path from Step 0).
2. Read `.agentskel-workspace.yml`.
3. Add the new platform entry to `platforms` list:
   ```yaml
   - name: [SUBDIR_NAME]
     path: ./[SUBDIR_NAME]
     setup_complete: true
   ```
4. Regenerate workspace root `AGENTS.md` from
   `[SKELETON_PATH]/core/workspace-templates/AGENTS.md.template` with updated
   platforms list.
5. Commit the workspace config + AGENTS.md changes separately (workspace root
   may be its own git repo or not — handle both cases).
6. `cd` back to the platform subdir.

---

### Step 9c — Suggest external platform skills (platform-aware)

For platforms with canonical externally-maintained skill packs, suggest installation.
**Only suggest if not already installed and not previously declined.**

Read `[SKELETON_PATH]/core/external-skills.yml` for the full pack registry.
Match packs where `platform_match` is a case-insensitive substring of the project's `Platform`.

**Detection** (do both):
1. **Shared store scan:** any `~/.agentskel/skills/*/SKILL.md` whose frontmatter has
   `metadata.author: [pack.author_tag]`. If found → already installed in shared store.
2. **CONFIG flag:** read `External Platform Skills` from `.memory/CONFIG.md`.
   Values: `(empty)`, `installed`, or `declined`.

**Decision logic:**
- Scan finds skills AND flag is `(empty)` or `installed` → set flag to `installed`,
  update `Last External Skills Check` to now, skip suggestion.
- Scan finds nothing AND flag is `declined` → skip silently.
- Scan finds nothing AND flag is `(empty)` → suggest install (below). Record outcome.

**Prompt** (per matching pack):
```
[pack.name] maintains an open-standard skill pack at [pack.clone_url]
covering [pack.description]. Skills install into ~/.agentskel/skills/ (shared
across all your projects on this machine) and are linked into .agents/skills/.

Install now?
  (y) Yes — show me the install command
  (n) No, but ask me again next sync
  (d) No, don't ask again

See docs/PLATFORM-SKILLS.md for details.
```

**On `y` — install to shared store and link:**
1. Run `[pack.install_cmd]` (e.g. `android skills add --all --project=.`).
2. Move any newly-created skill dirs from `.agents/skills/` to `~/.agentskel/skills/[pack.id]/`.
3. Create gitignored symlinks: for each skill dir moved,
   `ln -sfn ~/.agentskel/skills/[pack.id]/[skill-dir] .agents/skills/[skill-dir]`.
4. Append each symlinked dir name to `.agents/skills/.gitignore` (create if needed; avoid duplicates).
5. **Re-scan** `~/.agentskel/skills/[pack.id]/*/SKILL.md` for `metadata.author: [pack.author_tag]`:
   - One or more found → set flag to `installed`, set `Last External Skills Check` to now.
   - None found → **DO NOT set flag**. Leave `(empty)`, report scan output, stop.
     sync-skeleton will re-suggest on next run.

**On `n`:** leave flag `(empty)`. sync-skeleton will re-suggest.

**On `d`:** set flag to `declined`.

After install, regenerate `.claude/skills/` stubs (if `claude` in Supported Tools) and
AGENTS.md catalog so newly-linked skills are discoverable. Use the same logic as
Step 5b and Step 5d.

---

### Commit

Commit all project files to the setup branch and open a PR for review.

Only include tool-specific files that were created (based on Supported Tools):

```bash
git add .gitignore .agents/ AGENTS.md .github/CODEOWNERS scripts/install-agent.sh
# Add only tool-specific files that were created:
# claude: .claudeignore .claude/ CLAUDE.md
# antigravity: .agent GEMINI.md
# cursor: .cursor/
# copilot: .github/copilot-instructions.md
# windsurf: .windsurf/
git commit -m "[chore] setup agentic development infrastructure

- .gitignore: exclude .memory/ worktree
- .claudeignore: prevent agent from reading secrets and credentials
- .agents/rules/: core-behavior, security-non-negotiables
- .agents/workflows/: cartographer, check-dependencies, check-skeleton,
  cut-release, develop-feature, fix-tech-debt, hotfix, janitor,
  parity-check, sync-skeleton, sync-versions, update-conventions
- .agents/standards/: architecture, style-guide, dependency-management,
  git-workflow, api-contract (trimmed to [PLATFORM])
- .agents/skills/: developer, test-engineer, code-reviewer,
  task-planner, domain-expert, session-start, task-completion, git-flow
- .claude/skills/: Claude Code stub files for auto-discovery
- .agent: symlink to .agents/ for Antigravity compatibility
- AGENTS.md: universal entry point (Codex CLI, Cursor, Copilot, Windsurf)
- CLAUDE.md: Claude Code entry point (thin wrapper → AGENTS.md)
- GEMINI.md: Antigravity entry point (thin wrapper → AGENTS.md)
- .cursor/rules/agentskel.mdc: Cursor native config (thin wrapper → AGENTS.md)
- .github/copilot-instructions.md: Copilot native config (thin wrapper → AGENTS.md)
- .windsurf/rules/agentskel.md: Windsurf native config (thin wrapper → AGENTS.md)
- .github/CODEOWNERS: toolchain and dependency ownership
- scripts/install-agent.sh: developer onboarding script"
git push origin chore/setup-skeleton
```

Open a PR: `chore/setup-skeleton` -> `[DEFAULT_BRANCH]`

```bash
gh pr create \
  --title "Setup agentic development infrastructure" \
  --body "Sets up rules, workflows, standards, skills, CLAUDE.md, and CODEOWNERS for agentic development.

## What's included
- \`.agents/rules/\` — core behavior and security rules
- \`.agents/workflows/\` — cartographer, check-dependencies, check-skeleton, cut-release, develop-feature, fix-tech-debt, hotfix, janitor, parity-check, sync-skeleton, sync-versions, update-conventions
- \`.agents/standards/\` — architecture, style guide, dependency management, git workflow, API contracts (trimmed to [PLATFORM])
- \`.agents/skills/\` — developer, test-engineer, code-reviewer, task-planner, domain-expert, session-start, task-completion, git-flow
- \`.claude/skills/\` — Claude Code stub files for auto-discovery
- \`.agent\` — symlink to .agents/ for Antigravity compatibility
- \`AGENTS.md\` — universal entry point (Codex CLI, Cursor, Copilot, Windsurf)
- \`CLAUDE.md\` — Claude Code entry point (thin wrapper → AGENTS.md)
- \`GEMINI.md\` — Antigravity entry point (thin wrapper → AGENTS.md)
- \`.cursor/rules/agentskel.mdc\` — Cursor native config (thin wrapper → AGENTS.md)
- \`.github/copilot-instructions.md\` — Copilot native config (thin wrapper → AGENTS.md)
- \`.windsurf/rules/agentskel.md\` — Windsurf native config (thin wrapper → AGENTS.md)
- \`.claudeignore\` — prevents agent from reading secrets, credentials, and key files
- \`.github/CODEOWNERS\` — toolchain and dependency ownership rules
- \`scripts/install-agent.sh\` — developer onboarding: run once after cloning to mount AI memory
- \`.gitignore\` — excludes \`.memory/\` worktree

## Review notes
- Workflows are customised for [PLATFORM] — check \`[TODO]\` markers are fully resolved
- CODEOWNERS references: lead engineer \`@[LEAD_ENGINEER]\`, leads team \`@[ORG]/[LEADS_TEAM]\`
- The \`ai-memory\` branch and \`.memory/\` worktree are already set up locally — this PR does not affect them

**Do not merge until the team has reviewed the rules and workflows.**" \
  --base [DEFAULT_BRANCH]
```

**Do NOT merge the PR yourself.** The team should review the installed rules and workflows before they land on `[DEFAULT_BRANCH]`.

Return the main worktree to the default branch so subsequent git operations
(branch deletion, worktree checks) don't fail:

```bash
git checkout [DEFAULT_BRANCH]
```

**Gate — verify branch before continuing:**
```bash
git branch --show-current
# Must output: [DEFAULT_BRANCH]
# If not, STOP — do not proceed until resolved manually.
```

---

## Step 10 — Report and next steps

Report to the user:
- ai-memory branch created and mounted at `.memory/`
- Memory files initialised (MAP.md, SYMBOLS.md, RULES.md, etc.)
- `.agents/` structure set up with rules, workflows, and skills (including procedural skills)
- AGENTS.md added (universal entry point — always installed)
- Supported Tools: [list the tools selected in Step 1]
- For each supported tool, report which files were created (e.g. CLAUDE.md, .claude/skills/, .claudeignore, GEMINI.md, .agent, .cursor/, .github/copilot-instructions.md, .windsurf/)
- CODEOWNERS configured
- `scripts/install-agent.sh` generated (developers run this after cloning)

**Next step:** Run the **`cartographer`** workflow to build the agent's memory of the codebase.

**Next steps (optional Atlassian integration):**
- Run `setup-team` to capture the team roster (~7-15 questions, uses GitHub if available)
- Run `setup-jira` if your team uses Jira (~8-10 questions, introspects project via Atlassian MCP)
- Run `setup-confluence` to enable publishing ADRs, postmortems, specs to Confluence (~6-8 questions)

See `docs/TEAM-COORDINATION.md` for how the three layers (memory, Jira, Confluence) work together, and `docs/ATLASSIAN-SETUP.md` for per-tool MCP setup.

**For other developers:** After the setup PR is merged, any developer can start agentic
development by running `./scripts/install-agent.sh` after cloning the repo.

---

## Notes

- Never modify application code during this workflow.
- If any step fails, report the error clearly and stop. Do not attempt to work around it silently.
- If the repo already has a partial setup (some files exist), do not overwrite — report what exists and ask the user how to proceed.

---

## Final Step — Task Completion + Session Reload

**1. Run task-completion** — update CHANGELOG, TIME_LOG, RESUME, and commit memory.

At minimum:
- Update **RESUME.md** with task outcome
- Write **TIME_LOG.md** entry
- Write **CHANGELOG entry**
- Update **SYMBOLS.md / MAP.md** (if structure changed)

**2. Run session-start immediately after** — full procedure, Steps 1–8, including
re-reading all `.agents/rules/` files. The agent just installed everything and must
internalize the full setup before continuing any other work (e.g. the cartographer).

**Do not skip step 2.** Without it the agent operates on stale context — it does not
yet know the installed rules, memory structure, or skeleton version.
