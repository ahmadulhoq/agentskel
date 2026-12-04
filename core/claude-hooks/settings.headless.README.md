# settings.headless.json — the re-wire for sessions with no classifier

Claude Code's auto mode reviews each tool call with a classifier, and from
v2.1.283 it is the built-in starting permission mode for **interactive**
terminal and VS Code sessions. It is **off by default** for `claude -p` and the
Agent SDK — where PreToolUse hooks still run. Since v1.70.0 the skeleton does
not wire `pre-bash-safety.sh` under Claude Code, so without this file a
headless run has *neither* guard.

This file wires it back, and nothing else.

## How to load it

Point the headless run's `--settings` at it, or merge its `hooks` and `env`
into a settings file that **nothing interactive loads**.

**Not `.claude/settings.json`.** A CI job running inside the repo loads that
file — but so does every interactive session, and putting the blocklist back in
front of the classifier is exactly what v1.70.0 removed.

**Only for runs inside an agentskel project.** This config is deliberately
fail-closed: if it cannot find the hooks it denies. Merged into a user-level or
bot-level settings file used for *all* headless runs, it denies every Bash call
in any checkout without `.claude/hooks/run` — including the `cd` that would
recover. Scope it to this project.

## Why it fails closed when the interactive config does not

Warn-and-allow exists so a guard that cannot run cannot brick an interactive
session: denying there also denies the `cd` that gets back to the project, and
there is no way out from inside. A `claude -p` run has no session to rescue,
nobody reading stderr, and nothing behind it — so a silent allow here is the
failure this file was added to prevent.

That is why the command sets `AGENTSKEL_FAIL_CLOSED=1` before handing over: the
dispatcher is shared with four other tools and allows when a hook file is
missing, which would otherwise be a fail-open with the dispatcher itself
present. The variable is set in the command, not in `env`, because it has to
be certain.

## `env: AGENTSKEL_NO_ASK=1`

A merged-remote-branch delete normally returns the tool's own approval prompt
instead of blocking. A headless run has nobody to answer it, so this turns the
ask back into a block — the same reason the other four tools' wrappers set it.

**Set it in the CI environment as well.** Whether a `--settings` file's `env`
reaches the hook subprocess is *not* verified; the environment variable is the
certain path. Consequence of the block: a scripted merged-branch cleanup cannot
be completed by the agent at all — a human runs it.

## `onFailure: block`

A hook that times out or cannot start otherwise lets the command run, and here
there is no classifier to catch it (BL-012, applied to the one entry where it
costs nothing interactively since nothing interactive loads this file).
Requires Claude Code v2.1.295+; older versions ignore the key.
