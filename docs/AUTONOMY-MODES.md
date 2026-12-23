# Autonomy Modes — agentskel

agentskel has two independent toggles in `.memory/CONFIG.md` that reduce friction during agent work. They address **different** sources of friction and can be used independently or combined.

| Mode | What it skips | When to use | Toggle |
|---|---|---|---|
| **Direct-Commit Mode** | End-of-workflow ceremony: branch + PR | Trivial work where review value is near zero (typo fix, version marker, lockfile bump) | `Direct-Commit Mode \| on` in CONFIG.md, OR one-shot `direct:` prefix |
| **Autopilot Mode** | Mid-workflow per-step approval prompts | Routine work where the plan is clear and you trust the agent to execute within scope | `Autopilot Mode \| on` in CONFIG.md (persistent only) |

The two modes are **orthogonal**. You can have neither, either, or both on:

| Direct-Commit | Autopilot | Resulting flow |
|---|---|---|
| off | off | Traditional: prompts at every step + branch+PR ceremony |
| **on** | off | Direct commits to default branch + still prompts per step |
| off | **on** | Branch+PR flow + no per-step prompts (work proceeds smoothly within approved plan) |
| **on** | **on** | Minimum friction: direct commits + no per-step prompts (only significant changes pause) |

---

## Direct-Commit Mode

### What it does

Skips the **branch + PR ceremony**. Agent commits and pushes directly to `[Default Branch]`. Everything else stays: plan-first approval gate, task-completion checklist, validator, sacred-behaviors check.

### Procedure when active

1. Plan-first still applies — user must approve the change before any Edit/Write tool call.
2. Surface a banner BEFORE any commit:
   ```
   DIRECT-COMMIT MODE ACTIVE — committing directly to [DEFAULT_BRANCH] (no PR).
   ```
   Surfacing is non-optional — ceremony-skipping must be visible.
3. Verify the work is genuinely trivial. Anything touching logic, security, schema, or sacred behaviors → Direct-Commit Mode does NOT apply; fall back to the full flow and inform the user.
4. Commit directly to `[Default Branch]` (no feature branch).
5. Push directly to origin (no PR opened).
6. Task-completion checklist still runs in full: CHANGELOG, TIME_LOG, RESUME, memory commit. Validator still runs.

### Toggling

- **Persistent:** edit `.memory/CONFIG.md` `Direct-Commit Mode` field to `on` or `off`.
- **One-shot:** prefix a single request with `direct:` (e.g. `direct: bump python in versions.md`). The flag stays off; only that one task uses Direct-Commit Mode.

### When to refuse

The agent refuses Direct-Commit Mode for:
- Changes to `.agents/`, `core/`, `roles/`, or any skill/workflow/rule logic
- Changes to `.memory/SACRED.md`-listed behavior
- More than ~3 files modified
- Any non-trivial logic change

If the user invokes Direct-Commit Mode for one of these, surface a one-line objection:
```
Refusing Direct-Commit Mode — change touches X; switching to full flow.
```
and proceed with the normal branch + PR flow.

---

## Autopilot Mode

### What it does

Reduces **harness-level permission prompts** for safe, routine operations. When Autopilot Mode is on, the tool (Claude Code / Cursor / etc.) stops asking you "Approve `git status`? Y/N" and "Edit this file? Y/N" for near-zero-risk commands. Trivial permission friction disappears; substantive gates stay.

### What Autopilot Mode does NOT do

Autopilot Mode **does not bypass**:

- **Plan approval.** Every workflow still requires the user to approve a plan before implementation starts. Plan-first is unchanged.
- **Design decisions.** Any real decision the user has to make is still surfaced. Concerns raised by the agent (architecture flags, potential-conflict warnings) are still presented for user response.
- **Significant-change gate.** The v1.65.0 gate for `SIGNIFICANT CHANGE` rows still fires: >30 lines of existing logic altered / public API change / documented behavior removal / sacred behavior touch → separate explicit confirmation required.
- **Concerns.** If the agent has doubts or discovers something the plan didn't anticipate, the agent stops and asks.

The mode is about eliminating **the "approve every tool call" tax**, not about eliminating **the "approve every decision" gate**.

### How it works

Enforcement lives inside `.claude/settings.json`. Under Claude Code it is now a **single** layer — the allowlist — with auto mode's classifier behind it; the other tools keep both layers:

**Layer 1 — a deliberately narrow `permissions.allow` allowlist:**

The template ships pre-approvals for read-only ops (already in v1.66.0) plus safe writes and safe git operations:

- Reads: `ls`, `cat`, `grep`, `git log`, `git status`, `git diff`, etc. (`find` was dropped in v1.70.0 — it also matches `-delete` and `-exec rm`.)
- Writes: `Edit(**)`, `Write(**)` — file edits within the project
- Git: `git add`, `git commit`, `git merge`, and the read-only queries. **v1.70.0 dropped `git push`, `git pull`, `git fetch`, `git checkout`, `git branch`, `git stash`, `git worktree` and `git remote`** — each also matched a destructive form, and an allow rule resolves before the classifier, so a broad rule hides the dangerous variant from the only thing left watching.
- GitHub CLI: `gh pr view|list|checks|diff|create|comment`, `gh issue view|list`, and read-only `gh api` (v1.70.0 narrowed the first two from `gh pr *` / `gh issue *`, which also matched merging, closing and deleting) (`--method GET` / `-X GET`). `gh api *` wholesale was narrowed in v1.67.1: it can delete the repository.

**Layer 2 — `pre-bash-safety.sh` hook (every tool with hooks EXCEPT Claude Code, since v1.70.0):**

Blocks destructive patterns with exit code 2 + a stderr message, **regardless of what the allowlist accepts**. A broad glob matcher admits more than it looks like it does, so the safety hook enforces the block explicitly.

> **Claude Code no longer wires this hook (v1.70.0).** Auto mode's classifier
> reviews each tool call and already covers this ground, including intent —
> which a pattern cannot judge. The allow rules were narrowed in the same
> release, because an allow rule resolves *before* the classifier: a broad one
> kept the dangerous forms away from the guard that would have caught them. The
> engine is still installed under `.claude/hooks/`, so re-enabling it is one
> entry under `PreToolUse` → `Bash`. Everything below applies to Gemini CLI,
> Cursor, Windsurf and Codex, which have no classifier. See
> the Autopilot design review (`docs/AUTOPILOT-DESIGN-REVIEW.md`, added separately) for how that decision was reached.

One rule engine serves every tool that wires it: `core/claude-hooks/pre-bash-safety.sh` with its helpers `pre-bash-heredocs.py` and `pre-bash-commands.py`. Gemini CLI, Cursor, Windsurf and Codex run it through a thin wrapper of their own (`core/<tool>-hooks/pre-bash-safety.sh`) that converts their hook JSON. Copilot has no hooks. The v1.69.0 engine was developed in MCU-Watchlist over five rounds of independent adversarial review and upstreamed with its 387-case suite. It then took in MCU-Watchlist's PR #167 (every git rule decided per command, six review rounds) and PR #179 (the rm floor reads each `rm`'s own arguments; flags written in a variable or an `echo` in the same command count), merged with agentskel's own v1.69.0 rules. The suite has about 1,350 cases.

Blocked operations. Each applies in every position: after `&&` or `;`, inside `bash -c`, `eval`, `ssh`, `$( )` or backticks, behind a path-qualified binary (`/usr/bin/git`), and behind any global options before the subcommand (`git --no-pager …`, `git -C <path> …`). Long options count by any unambiguous prefix, as git accepts them (`git reset --h`). The command name is matched the way the shell and file system will find it: any case (`GIT`, because macOS file systems are case-insensitive), as a glob (`/usr/bin/gi?`), as zsh `=git`, as git's dashed builtin (`git-reset`), and with an always-empty expansion glued on (`${x}git`, `--ha$()rd`).
- `git push --force` / `-f` (in any cluster, e.g. `-uf`) / `--force-with-lease`; a `+refspec` push (`git push origin +main`); `--mirror` and `--prune`, which delete remote branches
- `git reset --hard`
- force branch delete in every spelling (`-D`, `-d -f`, `--delete --force`, …); a force move or copy (`-M`, `-C`, `-f -m`, `--move --force`) only when the target branch already exists, because it is replaced. It is also blocked when the target can't be checked: a variable, another repo (`cd`, `git -C`, `GIT_DIR`), or a branch an earlier command in the line may create. `git branch -M main` in a new repo, or renaming onto the current branch, is allowed. The same rule covers a forced create onto an existing branch (BL-014): `git branch -f <branch> [<start>]`, `git checkout -B <branch> [<start>]` and `git switch -C <branch> [<start>]` move the branch, and its own commits survive only in the reflog. Allowed: a branch that doesn't exist yet, `git branch -f` of the current branch (git refuses), and `-B` / `-C` of the current branch with no start point (nothing moves).
- `git checkout -f`, `git checkout -- <file>`, `git checkout .`, `git checkout <tree-ish> <paths>`, `--ours` / `--theirs` / `--conflict` / `-p` with a path (they overwrite the file; MCU-Watchlist allows `--ours`/`--theirs`, agentskel does not), and a lone argument that is a path (`./`, `..`, `:/`, a glob, or a file that exists in the session folder and is not also a branch); `git switch -f` / `--discard-changes`; `git restore` (all discard uncommitted changes). `git restore --staged` alone only unstages and is allowed.
- `git clean -f` / `--force` (force-remove untracked)
- `git stash drop` / `git stash clear`
- plumbing that discards work: `update-ref -d`, `read-tree --reset -u`, `checkout-index -f`, `send-pack --force`, `reflog delete` / `expire`, `submodule update -f` / `deinit -f`
- git aliases that run any of the above. Aliases are resolved from `-c alias.*`, `--config-env`, `GIT_CONFIG_COUNT`/`KEY`/`VALUE`, `GIT_CONFIG_PARAMETERS`, a `git config alias.*` earlier in the same command, and aliases already stored in the repo's config. A shell alias (`!…`) defined and run in one command is blocked. So is `git config` storing a destructive or shell alias.
- config that makes a plain command destructive: `remote.*.mirror`, `remote.*.push=+…`, `clean.requireForce=false` (through `-c` or `git config`)
- recursive force `rm` in every spelling and position: `-rf`, `-r -f`, `--recursive --force`, `rm x -rf`, brace expansion, and a flag written in a variable or an `echo` in the same command (`x=-f; rm -r $x y`, `rm -r $(echo -f) x`). The same goes for every git flag (`x=--hard; git reset $x`).
- `find … -delete`, or `-exec` / `-execdir` / `-ok` running a remover (`rm`, `unlink`, `shred`, or a shell script that runs one), through wrappers; the same for `fd -x` / `-X`
- `git worktree remove --force` / `-f`
- `gh` subcommands that delete on GitHub (`gh repo delete`, `gh issue delete`, `gh release delete-asset`, `gh label delete`, `… remove`). `gh alias delete` and `gh extension remove` touch only local gh config and are allowed.
- `gh api` writes:
  - a writing method (`POST`/`PUT`/`PATCH`/`DELETE`, quoted or not);
  - **and the POST that `-f`, `-F`, `--field`, `--raw-field` or `--input` imply without `-X`**.

  `gh api graphql` is allowed only for an inline query that is not a `mutation`, does not come from a file, `--input` or `$( )`, and contains no `$` that bash would expand. A GraphQL variable inside single quotes (`'query($owner: String!) …'`) is fine.
- Remote branch deletes, **except** the case below. A delete nested anywhere (inside `bash -c`, `$( )`, backticks or quoted text) is always blocked, because nothing can ask about a command it cannot see. That includes quoted text chained after a delete that could be asked about (`… --delete merged-a && echo "git push origin --delete b"`; MCU-Watchlist asks there).

**How commands are decided.** `pre-bash-commands.py` reads the command the way bash splits it: quotes, `$''`, braces, `${ }`, `$( )`, backticks, `<( )`, arithmetic, `case`, redirections and comments. It decides every rule above, one command at a time, and reads nested shells as commands. It also fills in what the command itself spells out: a variable given a plain value earlier in the same command, and an `echo` / `printf` of plain words inside `$( )`. MCU-Watchlist built the reader for `rm` and `git branch` and then extended it to every git rule (PR #167) and to those filled-in values (PR #179); agentskel added gh, find / fd, any-case names and stored aliases. The old regexes still run as a floor, so the reader can only *add* blocks. Each floor rule stops at the end of its own command (and a git rule at a `--` word) and ignores hyphens inside words. The `rm` floor reads only that `rm`'s own arguments where it can tell where they end, and the old reach elsewhere. That is why:
- real hyphenated file names (`the-fantastic-four-first-steps.json`) are allowed;
- `rm x.jpg; ffmpeg -i a.mp4 -frames:v 1 b.jpg` is not a recursive force delete (accepted, owner 2026-11-17: the floor no longer catches a delete the old rule caught only because an unrelated word on the line held the letters `-rf`; the reader still reads `rm`'s own options);
- `git push origin main && rm -f tmp` is not a force push;
- `git checkout x && git update-ref …` is not a forced checkout;
- `git clean -n -- -f` is not a forced clean;

while every spelling of the destructive forms is still caught. If the reader cannot run, the hook blocks every `rm` and every destructive git, find or gh api word until a person runs the command.

**Text that mentions a dangerous command.** Quoted text is read as commands unless it is a search pattern (`grep`, `rg`, `git log -S`) or a message value (`-m`, gh `--title`/`--body`). So `echo "rm -rf is dangerous"` is blocked: that is the deliberate fail-safe cost. To write a commit message or PR body that mentions a blocked command, use `git commit -F - <<'EOF'` or `gh … --body-file - <<'EOF'`. Heredoc bodies are skipped only for those shapes and for `cat > FILE` / `tee FILE > /dev/null`, each with a quoted end marker and nothing after it. `-m "$(cat <<'EOF' …)"` is checked in full.

**Override.** `AGENTSKEL_UNSAFE=i-understand <one command>`, as the first word of a single command, runs it past the block rules (never past remote branch deletes). It is refused for a command that runs its arguments as code, because that could be more than one command: `$'…'`, `<<<`, or a word such as `bash`, `sh`, `eval`, `env`, `sudo`, `xargs`, `ssh`, `python`. It shows up in the transcript. **An agent may use it only after the user has approved that exact command in the current exchange** (core-behavior rule "Never self-approve a safety-hook override"; the block message says so too). Rewording a command to slip past the hook is never acceptable: a variant that gets through is a bug to report.

**Accepted limits.** The hook reads command text before it runs. It cannot see what only exists at run time, and it is not a sandbox:
- **A flag assembled at run time**, from a substitution's output or from word splitting (`rm $(echo x-rf | cut -c2-) y`, `IFS=a; rm $(echo a-rf) y`), does not exist in the command text until bash runs it, so no static check can see it. Allowing real hyphenated file names necessarily allows these. The old coarse rule blocked them only as a side effect of its false positives. Documented in `pre-bash-commands.py`.
- **Other values that only exist at run time**, the same class (found in the v1.69.0 review, BL-013). A flag written as a plain value in the same command *is* seen (`x=--hard; git reset $x`, since MCU-Watchlist PR #179). These are not:
  - an array holding the flag (`git "${x[@]}"`), or a value set in an earlier, separate command;
  - a command name from a substitution or variable (`$(command -v git) reset --hard`, `${GIT:-git} …`);
  - arguments read from stdin (`… | xargs git push origin`, `parallel git ::: …`);
  - a shell alias or function that wraps a command (`f(){ git reset "$@"; }; f --hard`).
- **Naming a hook path in a bare quoted argument blocks** (BL-011, v1.72.0). The enforcement-file rule is a pattern match, not the per-command reader, so it cannot tell `rm .claude/hooks/run` from `echo "never run: rm .claude/hooks/run"`. Heredoc bodies and `-m` messages are stripped before it runs, so documentation and commit messages pass; a bare `echo "…"` does not. It blocks rather than allows, and the block is `no-override`, so write such prose in a heredoc or through the Edit tool.
- **The strict fallback reads words, not shapes** (BL-019, v1.72.0). When the per-command reader cannot run, the engine falls back to blunt matching, and that matching now requires a non-letter before `rm`/`git`/`gh` — otherwise it refused `echo clean restore confirmed`. Two shapes are given up with it, both needing the reader to be broken first: `-O'rm …'` and `eval$IFS'rm …'`, where the word is glued to a letter once quoting is stripped.
- **A nested repository is judged by the outer project** (BL-022, accepted v1.72.0). The
  walk-up stops at the first ancestor holding `<tool>/hooks/run`, with no check that it
  owns the repository the command targets, so inside a vendored clone or submodule
  `stop-verify` reports the outer repo's dirty files and `pre-commit-check` reads the
  outer `.memory/CONFIG.md`. Left as is deliberately: before v1.69.1 those commands
  exited 127 and ran unchecked, so this is strictly more checking, just sometimes the
  wrong repository's. A nested repo that wants its own verdict installs its own hooks.
- **The enforcement files can still be overwritten by a copy** (BL-011, v1.72.0). Writing,
  chmod-ing off, moving or deleting a hook script or hook config is blocked, and
  `pre-edit-check` denies an Edit/Write aimed at one. `cp` is deliberately left alone,
  because copying a file into place is how `setup-skeleton` and `sync-skeleton` install
  these very files — so `cp /dev/null <hook>` still gets through. The point is that
  switching the guard off should take a deliberate, visible act, not one word. Cursor's
  edit hook is `afterFileEdit`, which fires after the write, so there is no Edit/Write
  guard there at all.
- **Interpreters.** Arguments passed to a program as a list are not shell text (`python3 -c 'subprocess.run(["git","reset","--hard"])'`, `perl -e 'system(...)'`, `node -e …`).
- **Its own files — closed in v1.72.0.** This used to read: the hook checks Bash commands only, so overwriting it from Bash was an ordinary file write and the Edit / Write tools never passed through a Bash hook. Both halves are now guarded (see the BL-011 entry above for what is still open: `cp` and Cursor's `afterFileEdit`).
- **Its own failure.** If the hook times out or cannot start, Claude Code lets the command run, unless the hook's settings entry sets `"onFailure": "block"` (Claude Code v2.1.295+). The interactive template does not set it (BL-012); `settings.headless.json` does, because there is no classifier behind that one. If only `pre-bash-commands.py` fails, the hook falls back to blocking every destructive word.
  - One cause of "cannot start" is closed as of **v1.69.1**. A tool runs its hook command from the session's **current folder**, and every config the skeleton had shipped named the hook by a bare relative path, so from a subfolder — or from the `.memory/` worktree — the shell simply could not find it. Exit 127 is not a blocking status, so the command ran unchecked, silently. Upstream MCU-Watchlist measured 479 of 3,584 replayed commands skipped this way. Every hook command now walks up from the session's folder to the project root using shell builtins only, `cd`s there, and hands over to a dispatcher (`.claude/hooks/run`). Resolving the *path* alone is not enough and was the first attempt here: a hook that is found but runs in the wrong folder reads the wrong repository — `stop-verify` reports a dirty `.memory/` worktree as "uncommitted project files", and `[ -d ".memory" ]` is false from any subfolder, so the memory check silently passes. No `git` (it answers the wrong repository inside a submodule or vendored clone, and nothing at all when it refuses the directory over `safe.directory`), no `CLAUDE_PROJECT_DIR` (only Claude Code sets it, and a stale inherited value would silently point at another project), and no subprocesses in the walk itself, so finding the root costs nothing per command. **If the dispatcher is not found, the interactive entries say so on stderr and allow** (`settings.headless.json` is the exception and denies — nothing is behind it). A guard that cannot run must not brick the session: denying there also denies the `cd` that would get back to the project, leaving no way out but editing the config or restarting — reproduced during v1.69.1 from nothing more than a scratch directory that happened to contain an `.agents/` folder. The hook enforces when it can run and says loudly when it cannot; what stops a broken install reaching you is `scripts/validate.py` check 13, which refuses a config naming any file `setup-skeleton` does not install. "Allow" is encoded per tool — exit 0 for Claude Code, Codex and Windsurf, `{"decision":"allow"}` for Gemini, `{"permission":"allow"}` for Cursor — because a bare exit 0 is a hook error, not an allow, under the last two. Covered by `core/claude-hooks/hook-path-resolution.test.sh`: every config's command from six folders including a nested repository, plus a stale `CLAUDE_PROJECT_DIR`, stdin passthrough, the dispatcher's own missing-hook branch, and both not-found shapes (a project whose dispatcher was never installed, and a folder that is not a project), each read in that tool's own contract. Whether `setup-skeleton` actually installs the dispatcher it points at is a separate guarantee no suite can give — `scripts/validate.py` check 13 owns it.

**Asks instead of blocking (v1.68.0) — remote branch deletes that lose nothing.**
`git push <remote> --delete <branch>…` (or `-d`) returns Claude Code's own
approval prompt (`permissionDecision: "ask"`) instead of a block when every
named branch's tip, as the remote has it now (`git ls-remote`), is already in
the remote's default branch. You click approve; an agent cannot answer that
prompt, so the guard holds and the `!` workaround is no longer needed for
routine cleanup. Still **blocked**: unmerged or squash-merged branches, the
default branch / `main` / `master` / `ai-memory`, the `:branch` refspec form,
anything in the same command that could make the merged check run in a
different repo than the delete (`git -C`, `cd` / `pushd` / `popd`, `GIT_DIR`,
`GIT_WORK_TREE`, `GIT_CONFIG*`, a path-qualified git), a delete nested in
another command, extra push flags, and any failure to reach the remote. A
remote with a `pushurl` is checked against the URL the push goes to. The ask is decided only after every block
rule has run, so a delete chained with a blocked command is still blocked.
**Claude Code only:** in the other tools a merged delete is blocked, because
none has a verified approval prompt and an output they don't understand could
be read as "allow".

> **Where this is reachable (v1.71.0).** The ask needs a tool with an approval
> prompt, and only Claude Code has a verified one — the other four tools' wrappers
> set `AGENTSKEL_NO_ASK=1` and block instead. Since v1.70.0 Claude Code does not
> wire the hook by default, so the ask is reachable only in a project that
> re-wires it: deliberately, or through `.claude/settings.headless.json`. That
> file sets `AGENTSKEL_NO_ASK=1` too, because a headless run has nobody to answer
> a prompt. So in the shipped configuration this path blocks everywhere; it asks
> only where a human re-wired the hook into an interactive Claude Code session.

Verified by `core/claude-hooks/pre-bash-safety.test.sh` (rules; run it against
an installed copy with `bash pre-bash-safety.test.sh <path>`) and
`pre-bash-safety-tools.test.sh` (each tool's wrapper and output contract), on
bash 5.2 and macOS bash 3.2, in CI. The suites assert both halves: destructive
commands are blocked, and everyday commands (`git branch -d`, `git checkout
main`, `git status`, `rm` of a hyphenated file) still run.

### What still pauses

Even in Autopilot, these keep the agent honest:

1. **Anything the safety hook blocks** (list above) — *in the tools that wire it.* Under Claude Code (v1.70.0+) the hook is not wired, so this is instead whatever auto mode's classifier blocks or asks about.
2. **Out-of-project paths.** Writes outside the repo root (parent dirs, `/tmp`, system dirs) aren't in `Edit(**)`/`Write(**)` scope — harness prompts.
3. **Dependency upgrades.** Behavioral rule — the agent asks before running `pip install`, `npm install`, `bundle update`, etc.
4. **Sacred behaviors.** Behavioral rule — the agent never modifies `.memory/SACRED.md`-listed behavior without explicit human approval.
5. **Significant changes** (per v1.65.0 gate) — see above.
6. **Plan approval + concerns** — see above.

### Toggling

- **Persistent only:** edit `.memory/CONFIG.md` `Autopilot Mode` field to `on` or `off`.
- **No one-shot prefix.** Autopilot is a sustained working style.
- **Toggling the flag does NOT reload the harness.** The `permissions.allow` allowlist is always active whenever this settings.json is loaded. The flag is a **posture indicator** — reminds you what mode you're in, surfaces the session-start banner, informs behavioral rule application. Whether the harness prompts you is determined by settings.json at session start, not by the flag at runtime.

If you flip the flag from `off` to `on` mid-session and want the harness prompts to actually change, restart your tool.

### Session-start banner

When Autopilot Mode is `on`, `session-start` surfaces a one-line banner at the start of every session:

```
Autopilot Mode is ON. Harness auto-approves safe operations (reads, project writes, non-destructive git). Destructive ops, out-of-project paths, dependency upgrades, sacred behaviors, and significant changes still pause. See docs/AUTONOMY-MODES.md.
```

### Cross-tool coverage

- **Claude Code:** allowlist + auto mode's classifier. The hook is installed but not wired (v1.70.0); re-wire it for headless/`claude -p` runs, which have no classifier.
- **Gemini CLI / Antigravity:** the same hook script contract is honored (Gemini format at `core/gemini-hooks/`); allowlist not applicable.
- **Cursor, Windsurf:** hooks work (per v1.62.x fixes); safety hook installs to their respective hook dirs. Allowlist syntax varies per tool.
- **Copilot:** no hooks. Autopilot Mode relies on behavioral rules alone — agent self-refuses destructive patterns per the core-behavior rule bullet.

### Composition with Claude Code's built-in auto mode

Claude Code shipped its own **Auto Mode** starting in v2.1.183 (June 19, 2026), extended in v2.1.193 / v2.1.195 / v2.1.207. It provides overlapping-but-not-identical protection to agentskel's Autopilot Mode. Both can be on simultaneously — they compose as defense in depth.

**Comparison:**

| Property | agentskel Autopilot Mode + `pre-bash-safety.sh` | Claude Code Auto Mode |
|---|---|---|
| **Enforcement mechanism** | Static `permissions.allow` allowlist + a PreToolUse hook that reads each command the way the shell splits it (regexes as a floor) and returns exit 2 | Runtime classifier that routes shell/PowerShell through decision layer + hardcoded block list for known-destructive commands (`git reset --hard`, `git checkout -- .`, `terraform destroy`, etc.) |
| **Scope** | Cross-tool — works for Claude Code, Gemini, Cursor, Windsurf, Codex (behavioral for Copilot) | Claude Code only |
| **What it blocks** | The list above: force push, `reset --hard`, checkout / switch / restore / clean / stash discards, force branch delete, destructive plumbing and aliases, `rm -rf`, `find -delete`, `gh` deletes and `gh api` writes | Destructive git, terraform, pulumi, cdk commands + broader classifier judgments on shell input |
| **How to toggle** | `.memory/CONFIG.md` `Autopilot Mode` field (posture); allowlist + hook always active when installed | Claude Code `/config` toggle or `claude auto-mode reset`; `autoMode.classifyAllShell` setting routes all Bash |
| **Signals when blocked** | stderr message from hook naming the matched pattern + exit 2 | Denial reason in transcript, denial toast, `/permissions` recent denials list |
| **Configurability** | Edit the hook (`pre-bash-commands.py` rules, plus the regex floor in `pre-bash-safety.sh`) and add test cases | Managed via Claude Code settings; classifier not user-modifiable |

**How they compose:**

- **Permission rules resolve first — before the classifier.** Auto mode sets aside only allow rules broad enough to grant arbitrary code execution (`Bash(*)`, `Bash(python*)`); "narrow rules like `Bash(npm test)` stay in effect". So an allow rule is not a hint to the classifier, it is an answer instead of one. That is why v1.70.0 narrowed the broad patterns: `Bash(git push *)` was resolving a force push before the classifier could see it.
- **Under Claude Code (v1.70.0+) there is no second layer.** `pre-bash-safety.sh` is not wired, so a command either matches a narrow allow rule and runs, or goes to the classifier. The trade-off is deliberate: the classifier *asks* where the hook *refused*, so a human can approve what the hook would not.
- **Under the other tools the hook is the only layer**, since they have no classifier. A project on several tools runs with Claude Code deferring and the rest enforcing. That is intended, not drift.

**When to disable one:**

- If you're **Claude-only**: nothing to do — not wiring the hook is the shipped default from v1.70.0. The one case worth acting on is a **headless** deployment (`claude -p`, the Agent SDK, CI), which gets no classifier: from v1.71.0 `.claude/settings.headless.json` is the supported re-wire — point that run's `--settings` at it, or merge its `hooks` and `env` into a settings file that **nothing interactive loads**. Not `.claude/settings.json`: a CI job running inside the repo loads that file, but so does every interactive session. Do not load it interactively. Recommendation: leave the shipped default alone for interactive work, and re-wire only where there is no classifier to defer to. Historical note (pre-v1.70.0): the advice here used to be to keep the hook for one extra layer of specific pattern coverage.
- If you're **cross-tool** (Gemini/Cursor/Windsurf too): keep our hook — Claude Code Auto Mode won't cover those tools.
- If you want to **loosen** protection (e.g., allow `git branch -D` for a specific task): temporarily disable Autopilot Mode + use Claude Code's `--dangerously-skip-permissions` for that command only. Do not remove patterns from the hook globally.

**When agentskel's coverage is broader:**

- `git worktree remove --force` — not in Claude Code Auto Mode's default block list.
- `git checkout -- <file>` (file discard, not `.` bulk) — Claude Code covers `.` variant; our hook covers both.

**When Claude Code's coverage is broader:**

- Terraform / Pulumi / CDK destroy — outside our scope (agentskel doesn't ship infra tooling patterns).
- Runtime classifier judgments on novel shell input — our hook only catches known regex patterns.

**Denial-message parity:** Claude Code's denial reasons appear in `/permissions recent denials` (v2.1.193+). Our hook writes to stderr but doesn't feed that list. Users switching between the two systems will see denials in different places — that's expected.

### Recovering from a false-positive block

If the safety hook blocks a command you genuinely want to run:
1. Read the stderr message — it names which pattern was matched.
2. Rewrite the command in a safer form (e.g. `git branch -d` instead of `-D`, `git checkout main` instead of `git checkout -- <file>`).
3. If the destructive form is genuinely needed, run it manually outside the agent session.

The hook is deliberately strict — false-positives on legitimate destructive intent are the correct trade-off. The alternative (blindly allowing) is unsafe.

---

## Composing the two modes

The two modes are **orthogonal** — they address different friction axes:
- **Direct-Commit Mode** = end-of-workflow ceremony (branch + PR)
- **Autopilot Mode** = mid-workflow harness prompts

Combined use case: **trivial-but-multi-step work**, e.g. "bump 5 dependencies across N projects."

- Direct-Commit Mode skips the PR ceremony for each.
- Autopilot Mode auto-approves the routine `git add / commit / push` prompts along the way.
- Together: user approves the overall plan once, agent executes all 5 bumps + commits directly + reports — no per-step prompts, no per-commit PR.

The combination remains bounded by the same substantive gates — any significant change (e.g. a dependency bump that requires source changes) still pauses regardless of mode, and any destructive command is blocked by the safety hook regardless of mode.

---

## History

- **v1.64.0** — introduced "Fast Execution Mode" (renamed below).
- **v1.65.1** — renamed Fast Execution Mode → Direct-Commit Mode for clarity ("fast" was ambiguous).
- **v1.66.0** — introduced Autopilot Mode + consolidated both modes into this document.
- **v1.66.1** — wired both modes into workflow procedures. v1.66.0 shipped the modes as documented rules with no procedural enforcement: workflow steps unconditionally created branches (broke Direct-Commit) and unconditionally prompted for tool calls (broke Autopilot). Fixed by: (a) git-flow skill now checks the Direct-Commit flag at Branch Creation + Opening a PR and skips those sections when active + qualifying; (b) settings.json ships expanded `permissions.allow` covering safe writes + git ops plus `pre-bash-safety.sh` hook that blocks destructive patterns regardless of allowlist. Also narrowed Autopilot Mode's rule scope — v1.66.0 wording implied it bypassed workflow approval gates (plan/decisions/concerns); it does not. Autopilot is strictly about harness prompt friction for safe operations.
