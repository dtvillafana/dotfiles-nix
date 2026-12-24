"""Run the host's endpoint agents from the first capcu login until the last logout."""

import json
import select
import subprocess
import sys

from systemd import login


TARGET = "capcu-agents.target"


def logged_in() -> bool:
    sessions = subprocess.check_output(["loginctl", "list-sessions", "--json=short"])
    for session in json.loads(sessions):
        if session["user"] != "capcu" or not session["class"].startswith("user"):
            continue
        # A session can disappear or enter the closing state during enumeration.
        state = subprocess.run(
            ["loginctl", "show-session", session["session"], "-p", "State", "--value"],
            capture_output=True,
            text=True,
        )
        if state.returncode == 0 and state.stdout.strip() in {"active", "online"}:
            return True
    return False


def monitor_sessions() -> None:
    # Subscribe before checking, including when a rebuild happens mid-session.
    with login.Monitor("session") as monitor:
        poll = select.poll()
        poll.register(monitor, monitor.get_events())
        # A stop on an inactive target still cancels PartOf jobs queued by a
        # NixOS switch. Start from the target's state, not a synthetic logout.
        state = subprocess.check_output(
            ["systemctl", "show", "--property=ActiveState", "--value", TARGET],
            text=True,
        ).strip()
        previous = state in {"active", "activating"}
        while True:
            current = logged_in()
            if current != previous:
                action = "start" if current else "stop"
                subprocess.run(
                    ["systemctl", "--no-block", action, TARGET],
                    check=True,
                )
                previous = current
            poll.poll()
            monitor.flush()


if __name__ == "__main__":
    if "--check" in sys.argv:
        sys.exit(0 if logged_in() else 1)
    monitor_sessions()
