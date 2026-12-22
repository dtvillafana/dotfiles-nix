#!@python313@/bin/python3
"""PreToolUse hook: surface another repository's agent instructions.

Claude Code only loads CLAUDE.md from the project directory, its ancestors and
its subdirectories. When a tool call touches a git repository outside that
tree, this hook returns that repository's AGENTS.md / CLAUDE.md files once per
session and repository. Bash calls, which are mostly reads, run normally and
get the files as additional context. A first call from a file-editing tool is
denied instead, so the files are read before the edit; retrying is allowed.
"""

from __future__ import annotations

import json
import os
import re
import shlex
import sys
from collections.abc import Iterable
from dataclasses import dataclass
from pathlib import Path
from typing import Any

INSTRUCTION_NAMES = ("AGENTS.md", "CLAUDE.md")
PATH_KEYS = ("file_path", "notebook_path", "path")
IGNORED_PREFIXES = ("/nix/", "/proc/", "/sys/", "/dev/", "/run/", "/tmp/", "/etc/")
MAX_FILE_CHARS = 12_000
# Claude Code replaces longer additionalContext with a short preview.
MAX_CONTEXT_CHARS = 10_000
STATE_ROOT = (
    Path(os.environ.get("XDG_RUNTIME_DIR") or Path.home() / ".cache")
    / "claude-foreign-repo-instructions"
)


@dataclass(frozen=True)
class ForeignRepo:
    root: Path
    instructions: tuple[Path, ...]


def git_root(path: Path) -> Path | None:
    return next(
        (
            candidate
            for candidate in (path, *path.parents)
            if (candidate / ".git").exists()
        ),
        None,
    )


def nearest_existing(path: Path) -> Path | None:
    return next(
        (candidate for candidate in (path, *path.parents) if candidate.exists()), None
    )


def bash_paths(command: str) -> list[Path]:
    try:
        tokens = shlex.split(command, comments=True)
    except ValueError:
        tokens = command.split()
    home = str(Path.home())
    candidates = (
        re.sub(r"^\$(HOME|\{HOME\})", home, token.split("=", 1)[-1]).rstrip(";&|)")
        for token in tokens
    )
    return [
        Path(candidate).expanduser()
        for candidate in candidates
        if candidate.startswith(("/", "~/"))
    ]


def target_paths(tool_name: str, tool_input: dict[str, Any]) -> list[Path]:
    if tool_name == "Bash":
        return bash_paths(str(tool_input.get("command") or ""))
    return [
        Path(str(value)).expanduser()
        for key in PATH_KEYS
        if (value := tool_input.get(key))
    ]


def instruction_files(root: Path, target: Path) -> tuple[Path, ...]:
    directory = target if target.is_dir() else target.parent
    parts = directory.relative_to(root).parts
    folders = [root.joinpath(*parts[:depth]) for depth in range(len(parts) + 1)]
    return tuple(
        folder / name
        for folder in folders
        for name in INSTRUCTION_NAMES
        if (folder / name).is_file()
    )


def foreign_repos(paths: Iterable[Path], project_dir: Path) -> list[ForeignRepo]:
    repos: dict[Path, ForeignRepo] = {}
    for raw in paths:
        if str(raw).startswith(IGNORED_PREFIXES):
            continue
        existing = nearest_existing(raw.resolve())
        root = git_root(existing) if existing else None
        if root is None or project_dir == root or root in project_dir.parents:
            continue
        files = instruction_files(root, existing)
        if files and root not in repos:
            repos[root] = ForeignRepo(root, files)
    return list(repos.values())


def state_file(session_id: str) -> Path:
    safe = re.sub(r"[^A-Za-z0-9_.-]", "_", session_id or "unknown")
    return STATE_ROOT / safe


def already_shown(session_id: str) -> set[str]:
    try:
        return set(state_file(session_id).read_text().splitlines())
    except OSError:
        return set()


def remember(session_id: str, roots: Iterable[Path]) -> None:
    path = state_file(session_id)
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    with path.open("a") as handle:
        handle.writelines(f"{root}\n" for root in roots)


def render(repos: list[ForeignRepo], *, blocked: bool) -> str:
    def body(file: Path) -> str:
        text = file.read_text(errors="replace")
        return (
            text
            if len(text) <= MAX_FILE_CHARS
            else text[:MAX_FILE_CHARS] + "\n[truncated; read the full file]"
        )

    sections = [
        f"=== {file} ===\n{body(file)}" for repo in repos for file in repo.instructions
    ]
    roots = ", ".join(str(repo.root) for repo in repos)
    next_step = "then retry the call" if blocked else "for any further work there"
    return (
        f"This call touches a repository outside the session's project ({roots}). "
        "Its agent instructions were not loaded automatically. Read them below and "
        "follow them (e.g. pull before editing, commit and push after), "
        f"{next_step}.\n\n" + "\n\n".join(sections)
    )


def render_context(repos: list[ForeignRepo]) -> str:
    message = render(repos, blocked=False)
    if len(message) <= MAX_CONTEXT_CHARS:
        return message
    files = "\n".join(str(file) for repo in repos for file in repo.instructions)
    return (
        "This call touches a repository outside the session's project. Its agent "
        "instructions were not loaded automatically and are too long to include. "
        f"Read these files and follow them before any further work there:\n{files}"
    )


def main() -> None:
    try:
        data = json.load(sys.stdin)
    except json.JSONDecodeError:
        return
    tool_input = data.get("tool_input") or {}
    if not isinstance(tool_input, dict):
        return
    tool_name = str(data.get("tool_name") or "")
    cwd = Path(data.get("cwd") or os.getcwd())
    project_dir = Path(os.environ.get("CLAUDE_PROJECT_DIR") or cwd).resolve()
    session_id = str(data.get("session_id") or "")
    shown = already_shown(session_id)
    repos = [
        repo
        for repo in foreign_repos(target_paths(tool_name, tool_input), project_dir)
        if str(repo.root) not in shown
    ]
    if not repos:
        return
    remember(session_id, (repo.root for repo in repos))
    blocked = tool_name != "Bash"
    outcome = (
        {
            "permissionDecision": "deny",
            "permissionDecisionReason": render(repos, blocked=True),
        }
        if blocked
        else {"additionalContext": render_context(repos)}
    )
    json.dump(
        {"hookSpecificOutput": {"hookEventName": "PreToolUse", **outcome}},
        sys.stdout,
    )


if __name__ == "__main__":
    main()
