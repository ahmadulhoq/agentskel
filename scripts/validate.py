#!/usr/bin/env python3
"""
agentskel static validator.

Runs deterministic checks against the skeleton repo state. Exits 0 when
every check passes, 1 when any check fails. Intended for pre-push and CI.

Checks:
  1.  frontmatter shape    — every skill/workflow has valid YAML frontmatter
                             with `description:` (and `name:` for SKILL.md)
  2.  description length   — descriptions do not exceed 1024 characters
                             (multi-line YAML folded scalars are supported)
  3.  version consistency  — VERSION matches README, MASTER_PLAN, manifests
  4.  claude stub parity   — .claude/skills/ stubs match sources
  5.  gemini stub parity   — .gemini/skills/ stubs match sources
  6.  cursor rule parity   — .cursor/rules/*.mdc match sources
  7.  windsurf parity      — .windsurf/workflows/*.md match sources
  8.  copilot parity       — .github/prompts/*.prompt.md match sources
  9.  AGENTS.md catalog    — skills/workflows tables match sources
  10. inline rules propag. — v1.64.0 git-discipline rule fingerprints appear
                             in all 5 inline-rule templates + installed copies
  11. changelog presence   — CHANGELOG.md has a section for the current VERSION
  12. unreleased changes   — no skeleton file changed since VERSION last moved (incl. uncommitted; a branch carrying its own bump passes)
  13. hook install cover.  — every file a shipped hook config references is copied by BOTH setup-skeleton copies, the three paths inside each hook command
                             agree, and agentskel's own .claude/hooks mirrors the template
  14. .agents/ parity      — every .agents/ file is byte-identical to its core/ or roles/ source

Usage:
  scripts/validate.py            # run all checks; exit 1 on any failure
  scripts/validate.py -v         # verbose (print every pass)
"""

from __future__ import annotations

import glob
import json
import re
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent

FRONTMATTER_RE = re.compile(r"^---\s*\n(.*?)\n---\s*\n", re.DOTALL)
NAME_LINE_RE = re.compile(r"^name:\s*(.*)$", re.MULTILINE)

MAX_DESC_CHARS = 1024  # agentskills.io spec hard limit

PASS = "\033[32mPASS\033[0m"
FAIL = "\033[31mFAIL\033[0m"


class Result:
    __slots__ = ("name", "passed", "failed", "errors")

    def __init__(self, name: str):
        self.name = name
        self.passed = 0
        self.failed = 0
        self.errors: list[str] = []

    def ok(self) -> None:
        self.passed += 1

    def bad(self, msg: str) -> None:
        self.failed += 1
        self.errors.append(msg)


def _read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _extract_description(frontmatter_block: str) -> str | None:
    """Extract the logical description value from a YAML frontmatter block.

    Handles single-line values and multi-line folded/block scalars (> and |).
    Returns the value normalized to a single string with newlines collapsed to
    spaces, or None if the field is missing or empty.
    """
    m = re.search(r"^description:[ \t]*(.*)", frontmatter_block, re.MULTILINE)
    if not m:
        return None
    first = m.group(1).rstrip()
    if first in (">", "|", ">-", "|-", ">+", "|+", ""):
        # Multi-line scalar — collect indented continuation lines
        rest = frontmatter_block[m.end():]
        content = []
        for line in rest.split("\n"):
            if line and line[:1] in (" ", "\t"):
                content.append(line.strip())
            else:
                break
        joined = " ".join(content).strip()
        return joined if joined else None
    stripped = first.strip()
    return stripped if stripped else None


def _skill_workflow_files() -> list[Path]:
    patterns = [
        "core/skills/*/SKILL.md",
        "roles/dev/skills/*/SKILL.md",
        "roles/dev/workflows/*.md",
        ".agents/skills/*/SKILL.md",
        ".agents/workflows/*.md",
    ]
    out: list[Path] = []
    for pat in patterns:
        out.extend(Path(p) for p in sorted(glob.glob(str(REPO / pat))))
    return out


def check_frontmatter() -> Result:
    r = Result("frontmatter shape")
    for path in _skill_workflow_files():
        text = _read(path)
        m = FRONTMATTER_RE.match(text)
        if not m:
            r.bad(f"{path.relative_to(REPO)}: missing or malformed YAML frontmatter")
            continue
        block = m.group(1)
        desc = _extract_description(block)
        if not desc:
            r.bad(f"{path.relative_to(REPO)}: frontmatter has no non-empty `description:`")
            continue
        if path.name == "SKILL.md":
            name_m = NAME_LINE_RE.search(block)
            if not name_m or not name_m.group(1).strip():
                r.bad(f"{path.relative_to(REPO)}: SKILL.md frontmatter has no non-empty `name:`")
                continue
        r.ok()
    return r


def check_description_length() -> Result:
    r = Result(f"description length (≤{MAX_DESC_CHARS} chars)")
    for path in _skill_workflow_files():
        text = _read(path)
        m = FRONTMATTER_RE.match(text)
        if not m:
            continue  # frontmatter check will catch this
        desc = _extract_description(m.group(1))
        if desc is None:
            continue  # frontmatter check will catch this
        if len(desc) > MAX_DESC_CHARS:
            r.bad(
                f"{path.relative_to(REPO)}: description is {len(desc)} chars, "
                f"exceeds {MAX_DESC_CHARS}-char limit"
            )
            continue
        r.ok()
    return r


def check_version_consistency() -> Result:
    r = Result("version consistency")
    version_path = REPO / "VERSION"
    if not version_path.exists():
        r.bad("VERSION file missing")
        return r
    canon = _read(version_path).strip()
    if not re.match(r"^\d+\.\d+\.\d+$", canon):
        r.bad(f"VERSION '{canon}' is not semver X.Y.Z")
        return r

    # (rel path, regex, required). .memory/ files live on an orphan branch and
    # are not present in a plain `main` checkout (e.g. in CI). Skip missing
    # optional files — they're validated in local dev where .memory/ is mounted.
    # Plugin/extension manifests track agentskel's version so users see the
    # right value in their tool's plugin list.
    checks = [
        ("README.md", r"\*\*v(\d+\.\d+\.\d+)\*\* — see", True),
        ("MASTER_PLAN.md", r"Corresponds to: agentskel v(\d+\.\d+\.\d+)", True),
        (".memory/CONFIG.md", r"Skeleton Version\s*\|\s*(\d+\.\d+\.\d+)", False),
        ("gemini-extension.json", r'"version":\s*"(\d+\.\d+\.\d+)"', True),
        (".claude-plugin/plugin.json", r'"version":\s*"(\d+\.\d+\.\d+)"', True),
    ]
    for rel, pat, required in checks:
        path = REPO / rel
        if not path.exists():
            if required:
                r.bad(f"{rel}: required file missing")
            continue  # optional missing file: no pass, no fail
        m = re.search(pat, _read(path))
        if not m:
            r.bad(f"{rel}: version marker not found (pattern {pat!r})")
            continue
        if m.group(1) != canon:
            r.bad(f"{rel}: version {m.group(1)} != VERSION {canon}")
            continue
        r.ok()
    return r


def _is_first_party_skill(name: str) -> bool:
    """A skill is first-party (under agentskel's parity contract) if it has a
    source in core/skills/ or roles/dev/skills/. Skills present only in
    .agents/skills/ (e.g. externally-installed packs like android/skills)
    are third-party and skipped by parity checks."""
    return (REPO / "core/skills" / name / "SKILL.md").exists() or (
        REPO / "roles/dev/skills" / name / "SKILL.md"
    ).exists()


def _is_first_party_workflow(name: str) -> bool:
    """A workflow is first-party if it has a source in roles/dev/workflows/."""
    return (REPO / "roles/dev/workflows" / f"{name}.md").exists()


def _stub_parity_for(label: str, stubs_dir: Path, tool_name: str) -> Result:
    """Verify <tool>/skills/<name>/SKILL.md mirrors current .agents/ sources.

    Same parity contract used for both .claude/skills/ and .gemini/skills/.
    Both tools follow the agentskills.io directory layout."""
    r = Result(f"{label} parity")
    skills_dir = REPO / ".agents/skills"
    workflows_dir = REPO / ".agents/workflows"

    if not stubs_dir.exists():
        r.bad(f"{stubs_dir.relative_to(REPO)}/ directory missing")
        return r

    # Build two sets:
    #   - `expected`: first-party skills/workflows under parity contract
    #   - `agents_present`: every name with a SKILL.md / workflow.md in .agents/
    #     (used to distinguish "third-party present" from "orphan stub")
    # Third-party skills (e.g. android/skills) live in .agents/ but have no
    # source in core/ or roles/. Skip parity for them, but their stubs are
    # legitimate — don't flag as orphan.
    expected: dict[str, tuple[Path, str, str]] = {}
    agents_present: set[str] = set()

    for p in sorted(glob.glob(str(skills_dir / "*/SKILL.md"))):
        path = Path(p)
        name = path.parent.name
        agents_present.add(name)
        if not _is_first_party_skill(name):
            continue
        fm = FRONTMATTER_RE.match(_read(path))
        if not fm:
            continue
        desc = _extract_description(fm.group(1))
        if not desc:
            continue
        expected[name] = (path, desc, "skill")

    for p in sorted(glob.glob(str(workflows_dir / "*.md"))):
        path = Path(p)
        name = path.stem
        agents_present.add(name)
        if not _is_first_party_workflow(name):
            continue
        fm = FRONTMATTER_RE.match(_read(path))
        if not fm:
            continue
        desc = _extract_description(fm.group(1))
        if not desc:
            continue
        expected[name] = (path, desc, "workflow")

    # Flag legacy flat-format stubs. Both tools silently ignore `<name>.md`
    # (flat files) — only the directory layout `<name>/SKILL.md` is discovered.
    rel_stubs = stubs_dir.relative_to(REPO)
    for stub in sorted(glob.glob(str(stubs_dir / "*.md"))):
        r.bad(
            f"{rel_stubs}/{Path(stub).name}: flat-file layout — {tool_name} "
            f"requires directory layout `{rel_stubs}/<name>/SKILL.md`. "
            f"Migrate via sync-skeleton Step 4c."
        )

    # Check each stub (directory layout: <tool>/skills/<name>/SKILL.md)
    stub_names: set[str] = set()
    for stub in sorted(glob.glob(str(stubs_dir / "*/SKILL.md"))):
        stub_path = Path(stub)
        name = stub_path.parent.name
        stub_names.add(name)

        if name not in expected:
            if name in agents_present:
                # Third-party skill — has source in .agents/ but not in
                # core/ or roles/. Skip parity check.
                continue
            r.bad(f"{rel_stubs}/{name}/SKILL.md: orphan (no source in .agents/)")
            continue

        source_path, exp_desc, kind = expected[name]
        stub_text = _read(stub_path)
        stub_fm = FRONTMATTER_RE.match(stub_text)
        stub_desc = _extract_description(stub_fm.group(1)) if stub_fm else None
        if not stub_desc:
            r.bad(f"{rel_stubs}/{name}/SKILL.md: stub has no `description:`")
            continue
        if stub_desc != exp_desc:
            r.bad(f"{rel_stubs}/{name}/SKILL.md: description drift from source")
            continue

        # Check reference path presence
        rel_source = str(source_path.relative_to(REPO))
        if rel_source not in stub_text:
            r.bad(f"{rel_stubs}/{name}/SKILL.md: missing reference to {rel_source}")
            continue
        r.ok()

    # Missing stubs (only flag for first-party — third-party stub generation
    # is the responsibility of the external pack's installer)
    missing = sorted(set(expected) - stub_names)
    for name in missing:
        r.bad(f"{rel_stubs}/{name}/SKILL.md: missing (source {expected[name][0].relative_to(REPO)} has no stub)")

    return r


def check_claude_stub_parity() -> Result:
    return _stub_parity_for("claude stub", REPO / ".claude/skills", "Claude Code")


def check_gemini_stub_parity() -> Result:
    return _stub_parity_for("gemini stub", REPO / ".gemini/skills", "Gemini CLI")


def _flat_stub_parity(
    label: str,
    stubs_dir: Path,
    glob_pattern: str,
    name_from_path,
    include_skills: bool,
    include_workflows: bool,
    ignored_names: frozenset = frozenset(),
) -> Result:
    """Parity check for tools using flat-file stubs (one file per stub, not a directory).

    Used for `.cursor/rules/*.mdc`, `.windsurf/workflows/*.md`,
    `.github/prompts/*.prompt.md`.

    Args:
        label: human-readable name for the check.
        stubs_dir: directory holding the stub files.
        glob_pattern: glob inside stubs_dir (e.g. '*.mdc', '*.md', '*.prompt.md').
        name_from_path: callable(Path)->str extracting the canonical stub name.
        include_skills: include `.agents/skills/*` in the expected set.
        include_workflows: include `.agents/workflows/*` in the expected set.
        ignored_names: stub names to skip entirely (e.g. 'agentskel' for Cursor's
            always-on rule that isn't workflow-specific).
    """
    r = Result(label)
    if not stubs_dir.exists():
        r.bad(f"{stubs_dir.relative_to(REPO)}/ directory missing")
        return r

    expected: dict[str, tuple[Path, str]] = {}
    agents_present: set[str] = set()

    if include_skills:
        for p in sorted(glob.glob(str(REPO / ".agents/skills/*/SKILL.md"))):
            path = Path(p)
            name = path.parent.name
            agents_present.add(name)
            if not _is_first_party_skill(name):
                continue
            fm = FRONTMATTER_RE.match(_read(path))
            if not fm:
                continue
            desc = _extract_description(fm.group(1))
            if not desc:
                continue
            expected[name] = (path, desc)

    if include_workflows:
        for p in sorted(glob.glob(str(REPO / ".agents/workflows/*.md"))):
            path = Path(p)
            name = path.stem
            agents_present.add(name)
            if not _is_first_party_workflow(name):
                continue
            fm = FRONTMATTER_RE.match(_read(path))
            if not fm:
                continue
            desc = _extract_description(fm.group(1))
            if not desc:
                continue
            expected[name] = (path, desc)

    rel_stubs = stubs_dir.relative_to(REPO)
    stub_names: set[str] = set()

    for stub in sorted(glob.glob(str(stubs_dir / glob_pattern))):
        stub_path = Path(stub)
        name = name_from_path(stub_path)
        if name in ignored_names:
            continue
        stub_names.add(name)

        if name not in expected:
            if name in agents_present:
                continue  # third-party — out of parity contract
            r.bad(f"{rel_stubs}/{stub_path.name}: orphan (no source in .agents/)")
            continue

        source_path, exp_desc = expected[name]
        stub_text = _read(stub_path)
        # Look for description either in frontmatter or just check presence
        stub_fm = FRONTMATTER_RE.match(stub_text)
        stub_desc = _extract_description(stub_fm.group(1)) if stub_fm else None
        if not stub_desc:
            # Fallback: check if description text appears anywhere in stub
            # (Windsurf workflows have description in body, not frontmatter)
            if exp_desc not in stub_text:
                r.bad(f"{rel_stubs}/{stub_path.name}: missing description")
                continue
        elif stub_desc != exp_desc:
            r.bad(f"{rel_stubs}/{stub_path.name}: description drift from source")
            continue

        rel_source = str(source_path.relative_to(REPO))
        if rel_source not in stub_text:
            r.bad(f"{rel_stubs}/{stub_path.name}: missing reference to {rel_source}")
            continue

        r.ok()

    missing = sorted(set(expected) - stub_names)
    for name in missing:
        r.bad(f"{rel_stubs}: missing stub for {name} (source {expected[name][0].relative_to(REPO)})")

    return r


def check_cursor_rule_parity() -> Result:
    return _flat_stub_parity(
        "cursor rule parity",
        REPO / ".cursor/rules",
        "*.mdc",
        lambda p: p.stem,
        include_skills=True,
        include_workflows=True,
        ignored_names=frozenset({"agentskel"}),  # always-on core rule
    )


def check_windsurf_workflow_parity() -> Result:
    return _flat_stub_parity(
        "windsurf workflow parity",
        REPO / ".windsurf/workflows",
        "*.md",
        lambda p: p.stem,
        include_skills=False,
        include_workflows=True,
    )


def check_copilot_prompt_parity() -> Result:
    return _flat_stub_parity(
        "copilot prompt parity",
        REPO / ".github/prompts",
        "*.prompt.md",
        lambda p: p.name.removesuffix(".prompt.md"),
        include_skills=False,
        include_workflows=True,
    )


def check_agents_catalog_parity() -> Result:
    """AGENTS.md Skills/Workflows tables reflect current .agents/ source descriptions.

    The catalog feeds every non-Claude tool (Cursor, Copilot, Windsurf, Codex,
    Gemini) and is regenerated from frontmatter during setup/sync. Same drift
    risk as `.claude/skills/` stubs — this check is the non-Claude equivalent.
    """
    r = Result("AGENTS.md catalog parity")
    agents_md = REPO / "AGENTS.md"
    if not agents_md.exists():
        r.bad("AGENTS.md missing")
        return r

    text = _read(agents_md)

    # Extract Skills section
    sk_m = re.search(r"^## Skills\n(.*?)(?=^## )", text, re.MULTILINE | re.DOTALL)
    wf_m = re.search(r"^## Workflows\n(.*?)(?=^## )", text, re.MULTILINE | re.DOTALL)
    if not sk_m:
        r.bad("AGENTS.md: `## Skills` section not found")
        return r
    if not wf_m:
        r.bad("AGENTS.md: `## Workflows` section not found")
        return r

    row_re = re.compile(r"^\|\s*([^|\s][^|]*?)\s*\|\s*(.*?)\s*\|\s*`([^`]+)`\s*\|\s*$", re.MULTILINE)

    def parse_rows(section_text: str) -> dict[str, tuple[str, str]]:
        # skip header + separator rows
        rows: dict[str, tuple[str, str]] = {}
        for m in row_re.finditer(section_text):
            name = m.group(1).strip()
            if name in ("Skill", "Workflow") or set(name) <= {"-"}:
                continue
            rows[name] = (m.group(2).strip(), m.group(3).strip())
        return rows

    cat_skills = parse_rows(sk_m.group(1))
    cat_workflows = parse_rows(wf_m.group(1))

    def expected_entries(pattern: str, kind: str) -> tuple[dict[str, tuple[str, str]], set[str]]:
        """Returns (first_party_expected, agents_present).

        Third-party skills/workflows (no source in core/ or roles/) are
        excluded from `first_party_expected` but recorded in `agents_present`
        so we can tell "third-party row" from "true orphan row" later."""
        out: dict[str, tuple[str, str]] = {}
        present: set[str] = set()
        for p in sorted(glob.glob(str(REPO / pattern))):
            path = Path(p)
            name = path.parent.name if kind == "skill" else path.stem
            present.add(name)
            is_first_party = (
                _is_first_party_skill(name) if kind == "skill" else _is_first_party_workflow(name)
            )
            if not is_first_party:
                continue
            text = _read(path)
            fm = FRONTMATTER_RE.match(text)
            desc = _extract_description(fm.group(1)) if fm else None
            if not desc:
                continue
            out[name] = (desc, str(path.relative_to(REPO)))
        return out, present

    exp_skills, agents_skills = expected_entries(".agents/skills/*/SKILL.md", "skill")
    exp_workflows, agents_workflows = expected_entries(".agents/workflows/*.md", "workflow")

    def compare(
        label: str,
        expected: dict[str, tuple[str, str]],
        actual: dict[str, tuple[str, str]],
        present: set[str],
    ) -> None:
        for name, (desc, path) in expected.items():
            if name not in actual:
                r.bad(f"AGENTS.md {label}: missing row for `{name}` (source exists at {path})")
                continue
            a_desc, a_path = actual[name]
            if a_desc != desc:
                r.bad(f"AGENTS.md {label} `{name}`: description drift from source")
                continue
            if a_path != path:
                r.bad(f"AGENTS.md {label} `{name}`: path `{a_path}` != source path `{path}`")
                continue
            r.ok()
        # An actual row is orphan only if it's not first-party AND not
        # third-party-present in .agents/. Third-party rows are legitimate.
        for name in sorted(set(actual) - set(expected)):
            if name in present:
                continue  # third-party row — out of parity contract
            r.bad(f"AGENTS.md {label}: orphan row for `{name}` (no source in .agents/)")

    compare("Skills", exp_skills, cat_skills, agents_skills)
    compare("Workflows", exp_workflows, cat_workflows, agents_workflows)
    return r


def check_inline_rules_propagation() -> Result:
    """Behavior rules are inline-duplicated across 5 tool-specific files (Codex
    via AGENTS.md, Gemini via GEMINI.md, Cursor, Windsurf, Copilot). Each has
    a template under core/ that downstream projects scaffold from, plus an
    installed copy at the repo root. When core/rules/core-behavior.md changes,
    all 10 files need updating — and nothing else catches the drift.

    This check enforces that v1.64.0 git-discipline rule fingerprints appear
    in all 10 files. Coarse but reliable: catches "forgot to propagate" without
    requiring exact phrasing parity across condensed vs full forms.

    To add a future rule under this guard, append its unique phrase to
    REQUIRED_PHRASES below.
    """
    r = Result("inline rules propagation")
    REQUIRED_PHRASES = (
        "Direct-Commit Mode",
        "Autopilot Mode",
        "PR URL on its own line",
        "Post-merge cleanup is mandatory",
        "Honor user-specified commit granularity",
        "Never self-approve a safety-hook override",
    )
    targets = [
        "core/AGENTS.md.template",
        "core/GEMINI.md.template",
        "core/cursor-rule.mdc.template",
        "core/windsurf-rule.md.template",
        "core/copilot-instructions.md.template",
        "AGENTS.md",
        "GEMINI.md",
        ".cursor/rules/agentskel.mdc",
        ".windsurf/rules/agentskel.md",
        ".github/copilot-instructions.md",
    ]
    for rel in targets:
        path = REPO / rel
        if not path.exists():
            r.bad(f"{rel}: file missing")
            continue
        text = _read(path)
        missing = [p for p in REQUIRED_PHRASES if p not in text]
        if missing:
            r.bad(f"{rel}: missing rule phrase(s): {', '.join(missing)}")
            continue
        r.ok()
    return r


def check_changelog_has_version() -> Result:
    r = Result("changelog has current version entry")
    version_path = REPO / "VERSION"
    changelog_path = REPO / "CHANGELOG.md"
    if not (version_path.exists() and changelog_path.exists()):
        r.bad("VERSION or CHANGELOG.md missing")
        return r
    canon = _read(version_path).strip()
    text = _read(changelog_path)
    if re.search(rf"^## v{re.escape(canon)}\b", text, re.MULTILINE):
        r.ok()
    else:
        r.bad(f"CHANGELOG.md: no section '## v{canon}' for current VERSION")
    return r


# Directories whose contents are the skeleton itself. A change to any of these
# is a change downstream projects will receive on their next sync, so it must
# ship under a version they can compare against.
RELEASE_TRACKED_PATHS = ("core/", "roles/", "scripts/", ".agents/")


def _git(*args: str) -> str | None:
    """Run a git command in REPO. Returns stdout, or None if git can't answer."""
    try:
        proc = subprocess.run(
            ("git", "-C", str(REPO), *args),
            capture_output=True, text=True, timeout=30,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    return proc.stdout.strip() if proc.returncode == 0 else None


def check_no_unreleased_skeleton_changes() -> Result:
    """Fail when skeleton files moved but VERSION did not.

    The other version checks are self-referential: `version consistency` only
    compares the five markers to each other, and `changelog has current
    version entry` only asserts the CHANGELOG mentions whatever VERSION says.
    Both pass trivially on a repo where someone edited core/ and never bumped
    anything — which is how PR #56 shipped a hook fix as an unversioned change
    that downstream projects had no way to detect. This check is the one that
    notices.
    """
    r = Result("no unreleased skeleton changes")

    if not (REPO / ".git").exists() or _git("rev-parse", "--git-dir") is None:
        r.ok()  # not a git checkout (tarball, vendored copy) — nothing to compare
        return r

    # A shallow clone cannot see the commit that last touched VERSION, and the
    # diff would come back empty — a false pass. Say so instead.
    if _git("rev-parse", "--is-shallow-repository") == "true":
        r.bad("shallow clone: cannot verify. CI needs actions/checkout fetch-depth: 0")
        return r

    current = _read(REPO / "VERSION").strip() if (REPO / "VERSION").exists() else ""

    # On a branch ahead of the default branch (a feature/release branch, a PR's
    # CI merge commit, unpushed direct commits): judge only the branch's own
    # changes, against where it left the default branch.
    #   - Branch carries its own VERSION bump -> every skeleton change on it
    #     belongs to that release (check 11 still requires the CHANGELOG
    #     entry), so review fixes after the bump commit need no second bump.
    #   - No bump -> any skeleton change since the merge-base is unreleased.
    # Comparing against the merge-base, not the branch's own history, matters:
    # merging main into the branch would otherwise look like a bump on the
    # branch's first-parent line and hide earlier unbumped edits (PR #60 review).
    head = _git("rev-parse", "HEAD")
    for ref in ("origin/main", "origin/HEAD", "main"):
        base = _git("merge-base", "HEAD", ref)
        if not base:
            continue
        if base == head:
            break  # on the default branch itself: handled below
        base_version = _git("show", f"{base}:VERSION")
        if base_version is not None and base_version.strip() != current:
            r.ok()
            return r
        changed = _git("diff", "--name-only", base, "--", *RELEASE_TRACKED_PATHS)
        if changed is None:
            r.bad(f"could not diff {base[:8]} against the working tree")
            return r
        files = [f for f in changed.split("\n") if f]
        if not files:
            r.ok()
            return r
        shown = ", ".join(files[:5]) + (f" (+{len(files) - 5} more)" if len(files) > 5 else "")
        r.bad(
            f"{len(files)} skeleton file(s) changed on this branch since it left {ref} "
            f"({base[:8]}) with VERSION still {current}: {shown}. "
            "Bump VERSION and add a CHANGELOG entry."
        )
        return r

    # On the default branch: the last bump along its own line (first parent). For a merged
    # release PR that is the merge commit, which brings every commit of the PR
    # in at once. Full history would find the bump commit inside the merged
    # branch and flag that PR's later review commits as unreleased (v1.68.1:
    # main went red right after merging v1.68.0). `-m` makes git diff a merge
    # against its first parent so it is not simplified away.
    last_bump = _git("log", "--first-parent", "-m", "-1", "--format=%H", "--", "VERSION")
    if not last_bump:
        r.ok()  # no VERSION history (fresh repo) — nothing to compare against
        return r

    # Diff against the working tree, not HEAD: uncommitted skeleton edits are
    # unreleased too (pre-v1.68.0 compared commits only and passed locally on
    # a dirty tree that CI then failed).
    changed = _git("diff", "--name-only", last_bump, "--", *RELEASE_TRACKED_PATHS)
    if changed is None:
        r.bad(f"could not diff {last_bump[:8]}..HEAD")
        return r

    files = [f for f in changed.split("\n") if f]
    if not files:
        r.ok()
        return r

    version = current or "?"
    # A bump already made in the working tree (not yet committed) covers the
    # changes alongside it; check 11 still requires its CHANGELOG entry.
    bumped_from = _git("show", f"{last_bump}:VERSION")
    if bumped_from is not None and bumped_from.strip() != version:
        r.ok()
        return r
    shown = ", ".join(files[:5]) + (f" (+{len(files) - 5} more)" if len(files) > 5 else "")
    r.bad(
        f"{len(files)} skeleton file(s) changed since VERSION last moved to {version} "
        f"in {last_bump[:8]}: {shown}. Bump VERSION and add a CHANGELOG entry."
    )
    return r


# Which setup-skeleton section is responsible for installing each tool's hooks.
# The header text is matched verbatim, so renaming a section fails this check
# loudly rather than silently skipping the tool it covers.
HOOK_INSTALL_SECTIONS = {
    ".claude": "**Claude Code**",
    ".gemini": "**Gemini CLI / Antigravity**",
    ".cursor": "**Cursor**",
    ".windsurf": "**Windsurf**",
    ".codex": "**Codex**",
}
# A hook command names its tool's hook folder in three places that must agree:
# the `-x` test the walk-up loop runs, the message it prints when nothing is
# found, and the `exec` that finally hands over. Nothing else checks them, and
# a mismatch is invisible to every suite (they build a fake project containing
# EVERY tool's folder, so an exec naming the wrong tool still resolves there).
HOOK_TEST_RE = re.compile(r'\[ ! -x "\$d/(\.[a-z]+)/hooks/run" \]')
HOOK_EXEC_RE = re.compile(r"exec (\.[a-z]+)/hooks/run ([\w.-]+)")
# The not-found message names BOTH the hook and the folder. It is the third
# copy of information the exec clause already carries, so it is the one most
# likely to drift -- and the first version of this regex matched 0 of the 29
# shipped commands, which made "the three paths agree" a claim about two.
HOOK_MSG_RE = re.compile(r"agentskel: ([\w.-]+) did not run - no (\.[a-z]+)/hooks/run")

# The setup-skeleton section headers, in both copies. `(if `x` in Supported
# Tools)` is the shape every tool section uses, including Copilot, which owns
# no hooks but does end the section before it.
HOOK_SECTION_HDR_RE = re.compile(
    r"^\*\*[^*\n]+\*\*\s*\(if `[a-z]+` in Supported Tools\):", re.M)


def _hook_commands(path: Path) -> list[str]:
    """Every distinct `command` string anywhere in a hook config."""
    out: list[str] = []

    def walk(node: object) -> None:
        if isinstance(node, dict):
            cmd = node.get("command")
            if isinstance(cmd, str) and cmd not in out:
                out.append(cmd)
            for value in node.values():
                walk(value)
        elif isinstance(node, list):
            for value in node:
                walk(value)

    walk(json.loads(_read(path)))
    return out


def check_hook_install_coverage() -> Result:
    """
    A hook config names files that something else has to put on disk. When the
    two drift, nothing fails: the config is valid JSON, the suites invoke hooks
    by paths they build themselves, and the gap only shows up on a fresh
    install, as a tool that blocks every command or a guard that never runs.

    This has now bitten twice. Pre-v1.68.0 the settings template wired
    `pre-bash-safety.sh` and setup never copied it. In v1.69.1 every template
    was rewired to `.<tool>/hooks/run` and only the Claude and Gemini sections
    were taught to copy it, so a fresh Cursor, Windsurf or Codex install had
    every hook entry walk to `/` and exit 2 — every shell command and every
    edit blocked, with `stop-verify` silently dead.

    So: for each shipped config, take the files its commands reference and
    require the matching setup-skeleton section to copy them. The dispatcher
    additionally has to be made executable by name, because the `*.sh` globs
    never match it and the finder's `-x` test treats a non-executable
    dispatcher exactly like a missing one.
    """
    r = Result("hook install coverage")

    # BOTH copies. Agents execute `.agents/workflows/`; `roles/dev/workflows/`
    # is the source. Checking only one lets the other lose an install step with
    # CI green -- verified by deleting the Codex dispatcher copy from .agents/
    # alone, which this check previously passed.
    docs = {
        rel: _read(REPO / rel)
        for rel in ("roles/dev/workflows/setup-skeleton.md",
                    ".agents/workflows/setup-skeleton.md")
        if (REPO / rel).exists()
    }
    if len(docs) != 2:
        r.bad("setup-skeleton.md missing from roles/dev/workflows/ or .agents/workflows/")
        return r

    def sections_of(doc: str) -> dict[str, str]:
        """Slice the doc into per-tool sections by header position."""
        starts = [m.start() for m in HOOK_SECTION_HDR_RE.finditer(doc)]
        out: dict[str, str] = {}
        if not starts:
            return out
        # The last tool section ends at the next top-level break, not at EOF --
        # otherwise it swallows every later line in the file and any stray
        # `Copy ... .codex/hooks/x` below would satisfy it.
        tail = len(doc)
        for mark in ("\n## ", "\n---\n"):
            i = doc.find(mark, starts[-1])
            if i != -1:
                tail = min(tail, i)
        bounds = starts + [tail]
        for i, begin in enumerate(starts):
            chunk = doc[begin:bounds[i + 1]]
            for dot, header in HOOK_INSTALL_SECTIONS.items():
                if chunk.startswith(header):
                    out[dot] = chunk
        return out

    configs = sorted(
        glob.glob(str(REPO / "core/*-hooks/settings*.json"))
        + glob.glob(str(REPO / "core/*-hooks/hooks.json"))
    )
    if not configs:
        r.bad("no core/*-hooks/*.json configs found -- the glob or the layout changed")
        return r

    for cfg in configs:
        path = Path(cfg)
        rel = path.relative_to(REPO)
        expect_dot = "." + path.parent.name[: -len("-hooks")]
        referenced: set[str] = set()

        for cmd in _hook_commands(path):
            t, e, m = (HOOK_TEST_RE.search(cmd), HOOK_EXEC_RE.search(cmd),
                       HOOK_MSG_RE.search(cmd))
            if not (t and e):
                r.bad(f"{rel}: a hook command has no walk-up test or no exec clause: {cmd[:60]!r}")
                continue
            hook = e.group(2)
            if not m:
                r.bad(
                    f"{rel}: hook '{hook}' has no not-found message naming the hook "
                    f"and folder -- a hook that cannot run must say which one it was"
                )
                continue
            dots = {t.group(1), e.group(1), m.group(2)}
            if dots != {expect_dot}:
                r.bad(
                    f"{rel}: hook '{hook}' names {sorted(dots)} but this config "
                    f"installs into {expect_dot}/hooks/ -- the walk-up test, the "
                    f"message and the exec must agree, or it resolves to another "
                    f"tool's dispatcher"
                )
            elif m.group(1) != hook:
                r.bad(
                    f"{rel}: the not-found message says '{m.group(1)}' but the entry "
                    f"execs '{hook}' -- the message would name the wrong hook"
                )
            else:
                r.ok()
            referenced.add("run")
            referenced.add(hook)

        if not referenced:
            continue

        for doc_rel, doc in docs.items():
            section = sections_of(doc).get(expect_dot)
            if section is None:
                r.bad(f"{doc_rel}: no section for {expect_dot}/hooks/, which {rel} requires")
                continue
            lines = section.splitlines()
            # Only COPY instructions count. A chmod line names the same paths, so
            # counting it would let the copy be deleted while this check stayed
            # green -- which is exactly the failure being guarded against. Keyed
            # on the copy arrow / the word Copy, not on the absence of "chmod":
            # the Claude and Gemini copy steps say "and `chmod +x` the
            # dispatcher" in the same breath.
            copy_lines = [ln for ln in lines if "\u2192" in ln or "Copy" in ln]
            for name in sorted(referenced):
                dest = f"{expect_dot}/hooks/{name}"
                token = re.compile(r"(?:^|[`/\s])" + re.escape(name) + r"(?:$|[`\s,)])")
                if any(dest in ln or (f"{expect_dot}/hooks" in ln and token.search(ln))
                       for ln in copy_lines):
                    r.ok()
                else:
                    r.bad(
                        f"{doc_rel}: {rel} references {dest}, but the "
                        f"{HOOK_INSTALL_SECTIONS[expect_dot]} section never copies it "
                        f"-- a fresh install would not have it"
                    )
            if any("chmod" in ln and f"{expect_dot}/hooks/run" in ln for ln in lines):
                r.ok()
            else:
                r.bad(
                    f"{doc_rel}: the {HOOK_INSTALL_SECTIONS[expect_dot]} section never "
                    f"chmods {expect_dot}/hooks/run by name (the `*.sh` glob does not "
                    f"match it, and the finder's -x test makes a non-executable "
                    f"dispatcher a missing one)"
                )

    # The headless re-wire (v1.71.0) is the one config loaded by sessions that
    # get no classifier, so nothing is behind it. It must exist and it must
    # actually wire the blocklist -- an empty or drifted copy would leave a
    # headless run with neither guard, which is what it was added to prevent.
    headless = REPO / "core/claude-hooks/settings.headless.json"
    if not headless.exists():
        r.bad("core/claude-hooks/settings.headless.json is missing -- headless sessions "
              "(claude -p, the Agent SDK) get no classifier and would have no guard at all")
    else:
        # Not _hook_commands: that walks the whole document, so an entry moved
        # to PostToolUse or given an Edit matcher would still satisfy it while
        # never running before a shell command. Read the exact position.
        doc = json.loads(_read(headless))
        wired = [
            h for entry in doc.get("hooks", {}).get("PreToolUse", [])
            if entry.get("matcher") == "Bash"
            for h in entry.get("hooks", [])
            if (m := HOOK_EXEC_RE.search(h.get("command", ""))) and m.group(2) == "pre-bash-safety.sh"
        ]
        if not wired:
            r.bad("core/claude-hooks/settings.headless.json does not wire pre-bash-safety.sh "
                  "under PreToolUse with matcher Bash; that is the only thing it exists to do")
        elif any("exit 0" in h["command"] for h in wired):
            r.bad("core/claude-hooks/settings.headless.json allows when the dispatcher is not "
                  "found. This config is for sessions with no classifier behind it, and nobody "
                  "reads stderr in a headless run: every not-found path must deny (exit 2)")
        elif any(h.get("onFailure") != "block" for h in wired):
            r.bad("core/claude-hooks/settings.headless.json does not set onFailure=block; a hook "
                  "that times out or cannot start would let the command run, and here there is "
                  "no classifier to catch it")
        else:
            r.ok()
        # Nothing else requires the file itself to be installed: check 13's
        # `referenced` set only ever holds hook script names from exec clauses.
        # Per-section COPY line, not a substring of the whole document. A
        # mention anywhere -- in another tool's section, or in a bullet nested
        # under a conditional step the agent may never reach -- is not an
        # install. The first version of this check was that substring, and it
        # passed while the only copy instruction sat inside step 7's
        # "if settings.json does not exist" branch.
        for doc_rel, doc in docs.items():
            section = sections_of(doc).get(".claude")
            lines = [ln for ln in (section or "").splitlines()
                     if ("\u2192" in ln or "Copy" in ln or "copy" in ln)
                     and "settings.headless.json" in ln]
            if not lines:
                r.bad(f"{doc_rel}: the Claude section has no copy instruction for "
                      f"settings.headless.json, so a fresh install would have no re-wire "
                      f"for headless sessions")
            elif not any("lways" in ln or "both" in ln for ln in lines):
                r.bad(f"{doc_rel}: settings.headless.json is copied only conditionally; it "
                      f"must be installed on every Claude install, whichever settings.json "
                      f"branch applied")
            else:
                r.ok()
        own_headless = REPO / ".claude/settings.headless.json"
        if not own_headless.exists():
            r.bad(".claude/settings.headless.json is missing (template exists)")
        elif _read(own_headless) != _read(headless):
            r.bad(".claude/settings.headless.json has drifted from its template")
        else:
            r.ok()

    # agentskel runs its own skeleton. If the installed copies drift from the
    # templates, CI stays green while this repo's sessions run different hooks.
    own = REPO / ".claude/settings.json"
    tpl = REPO / "core/claude-hooks/settings.json"
    need: set[str] = set()
    if own.exists():
        if _read(own) != _read(tpl):
            r.bad(".claude/settings.json has drifted from core/claude-hooks/settings.json")
        else:
            r.ok()
        # Absence is the drift that matters -- it is literally the bug being
        # fixed -- so every file this repo's own config names must BE there.
        need.add("run")
        # Installed even though nothing wires them. v1.70.0 unwired
        # pre-bash-safety.sh under Claude Code while promising, in five places,
        # that the file stays installed so re-enabling is one entry -- and
        # headless sessions, which get no classifier, depend on exactly that.
        # Dropping it from the config dropped it from `need`, and the drift
        # loop below skips absent files, so it could have vanished silently.
        unwired = {"pre-bash-safety.sh", "pre-bash-commands.py", "pre-bash-heredocs.py"}
        need.update(unwired)
        for cmd in _hook_commands(own):
            e = HOOK_EXEC_RE.search(cmd)
            if e:
                need.add(e.group(2))
        for name in sorted(need):
            src, mirror = tpl.parent / name, REPO / ".claude/hooks" / name
            if not src.exists():
                r.bad(f"core/claude-hooks/{name} is missing, but .claude/settings.json runs it")
            elif not mirror.exists():
                why = ("nothing wires it, but it must stay installed: re-enabling is one entry, "
                       "and a headless session gets no classifier to defer to"
                       if name in unwired else ".claude/settings.json runs it")
                r.bad(f".claude/hooks/{name} is missing - {why}")
            elif _read(mirror) != _read(src):
                r.bad(f".claude/hooks/{name} has drifted from core/claude-hooks/{name}")
            else:
                r.ok()
    # Anything else installed alongside them must match too (the helpers).
    # `need` is already covered above, including its absence; re-checking it
    # here would report the same drift twice.
    for src in sorted(glob.glob(str(REPO / "core/claude-hooks/*"))):
        src_path = Path(src)
        if src_path.name.endswith(".test.sh") or src_path.name in need:
            continue
        mirror = REPO / ".claude/hooks" / src_path.name
        if not mirror.exists():
            continue
        if _read(mirror) != _read(src_path):
            r.bad(f".claude/hooks/{src_path.name} has drifted from core/claude-hooks/{src_path.name}")
        else:
            r.ok()
    return r


# Where each .agents/ tree is copied from. `.agents/` is what agents actually
# read; core/ and roles/ are the sources a contributor edits. The rule that the
# two stay identical lived only in a checklist until v1.69.1 -- so a change to
# a source that missed its .agents/ copy shipped green, which is how the
# setup-skeleton dispatcher gap reached a release.
AGENTS_MIRRORS = (
    (".agents/workflows", "*.md", ("roles/dev/workflows",)),
    (".agents/rules", "*.md", ("core/rules",)),
    (".agents/standards", "*.md", ("roles/dev/standards",)),
    (".agents/skills", "*/SKILL.md", ("core/skills", "roles/dev/skills")),
)


def check_agents_mirror_parity() -> Result:
    """Every .agents/ file must be byte-identical to its core/ or roles/ source.

    Files with no source are third-party (an external skill pack, a
    project-specific rule) and are skipped -- but a file that HAS a source and
    differs from it is drift, and the copy agents execute is the one that wins.
    """
    r = Result(".agents/ mirror parity")
    for subdir, pattern, roots in AGENTS_MIRRORS:
        for found in sorted(glob.glob(str(REPO / subdir / pattern))):
            path = Path(found)
            rel = path.relative_to(REPO / subdir)
            src = None
            for root in roots:
                cand = REPO / root / rel
                if cand.exists():
                    src = cand
                    break
            if src is None:
                continue  # third-party: no source to mirror
            if _read(path) != _read(src):
                r.bad(
                    f"{path.relative_to(REPO)} differs from {src.relative_to(REPO)} -- "
                    f"agents read the .agents/ copy, so the two must be identical"
                )
            else:
                r.ok()
    if r.passed == 0 and r.failed == 0:
        r.bad("no .agents/ files matched any mirror pattern -- the layout changed")
    return r


CHECKS = [
    check_frontmatter,
    check_description_length,
    check_version_consistency,
    check_claude_stub_parity,
    check_gemini_stub_parity,
    check_cursor_rule_parity,
    check_windsurf_workflow_parity,
    check_copilot_prompt_parity,
    check_agents_catalog_parity,
    check_inline_rules_propagation,
    check_changelog_has_version,
    check_no_unreleased_skeleton_changes,
    check_hook_install_coverage,
    check_agents_mirror_parity,
]


def main(argv: list[str]) -> int:
    verbose = "-v" in argv or "--verbose" in argv

    print(f"agentskel validator — repo: {REPO}\n")
    results = [fn() for fn in CHECKS]
    total_pass = sum(r.passed for r in results)
    total_fail = sum(r.failed for r in results)

    for r in results:
        status = PASS if r.failed == 0 else FAIL
        print(f"  [{status}] {r.name}: {r.passed} ok, {r.failed} fail")
        for err in r.errors:
            print(f"           - {err}")
        if verbose and r.failed == 0 and r.passed:
            print(f"           ({r.passed} items checked)")

    print(f"\nTotal: {total_pass} ok, {total_fail} fail")
    return 0 if total_fail == 0 else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
