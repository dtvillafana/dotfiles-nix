"""Pair local Grok Bot with vir's private Agent Deck connector on rogdesktop."""

import argparse
import html
import ipaddress
import json
import os
import signal
import socket
import socketserver
import subprocess as sp
import sys
import tempfile
import threading
import time
from collections.abc import Iterator
from contextlib import contextmanager
from dataclasses import dataclass
from pathlib import Path

DECK = ["agent-deck", "-p", "default", "connect", "grok-bot"]
TAILSCALE = [
    "tailscale",
    "--socket=/home/vir/.local/state/deck-tailnet/pilot/node.sock",
]
CALLBACK = "https://www.cursor.com/agents/mcp/oauth/callback"


def output(command: list[str]) -> str:
    return sp.check_output(command, text=True, timeout=20, stdin=sp.DEVNULL).strip()


@contextmanager
def connection(directory: Path) -> Iterator[list[str]]:
    if socket.gethostname().split(".")[0] == "rogdesktop":
        yield []
        return

    # Share authentication across the TLS streams and status checks.
    ssh = ["ssh", "-S", str(directory / "ssh"), "-o", "ConnectTimeout=10"]
    host = "vir@rogdesktop"
    sp.run(
        [
            *ssh,
            "-fNTM",
            "-o",
            "ControlPersist=no",
            "-o",
            "ClearAllForwardings=yes",
            host,
        ],
        check=True,
    )
    try:
        yield [*ssh, "-T", "-o", "BatchMode=yes", host]
    finally:
        sp.run([*ssh, "-O", "exit", host], stderr=sp.DEVNULL)


@contextmanager
def tunnel(ssh: list[str]) -> Iterator[int]:
    # Keep TLS end-to-end. Only the pilot daemon knows how to reach its tailnet.
    address = ipaddress.IPv4Address(output([*ssh, *TAILSCALE, "ip", "-4"]))
    command = [*ssh, *TAILSCALE, "nc", str(address), "443"]

    class Relay(socketserver.BaseRequestHandler):
        def handle(self) -> None:
            sp.run(command, stdin=self.request, stdout=self.request)

    with socketserver.ThreadingTCPServer(("127.0.0.1", 0), Relay) as server:
        server.daemon_threads = True
        thread = threading.Thread(target=server.serve_forever)
        thread.start()
        try:
            yield server.server_address[1]
        finally:
            server.shutdown()
            thread.join()


@dataclass(frozen=True)
class Pilot:
    host: str
    port: int
    deck: tuple[str, ...]

    @property
    def url(self) -> str:
        return f"https://{self.host}/mcp"

    def status(self) -> str:
        status = output([*self.deck, "status"])
        if not status.startswith(f"{self.url} profile=default: "):
            raise RuntimeError("Unexpected Agent Deck endpoint or profile.")
        return status

    def request(self, path: str, *args: str) -> dict:
        response = output(
            [
                "curl",
                "-q",
                "-fsS",
                "--max-time",
                "15",
                "--noproxy",
                "*",
                "--connect-to",
                f"{self.host}:443:127.0.0.1:{self.port}",
                *args,
                f"https://{self.host}/{path}",
            ]
        )
        return json.loads(response)

    def register(self) -> str:
        payload = json.dumps(
            {"redirect_uris": [CALLBACK], "token_endpoint_auth_method": "none"}
        )
        registration = self.request("register", "--json", payload)
        client = registration.get("client_id")
        if not client or registration.get("redirect_uris") != [CALLBACK]:
            raise RuntimeError("Unexpected OAuth client registration.")
        return client


def instructions(url: str, client: str | None) -> str:
    setup = "<p>In Grok Bot, reconnect your existing Agent Deck connector.</p>"
    if client:
        setup = f"""
        <p>In Grok Bot, choose Connect apps → Add a custom connector → Remote HTTPS.
        Leave Client secret and HTTP headers blank, then select Add plugin.</p>
        <label>Name<input readonly value="deck-pilot-{time.strftime("%m%d-%H%M")}"></label>
        <label>Server URL<input readonly value="{url}"></label>
        <label>Public Client ID<input readonly value="{html.escape(client)}"></label>"""
    return f"""<!doctype html><meta charset="utf-8"><title>Pair Agent Deck</title>
    <style>body{{max-width:40rem;margin:8vh auto;font:18px/1.5 system-ui}}
    input{{display:block;width:100%;padding:.5rem;margin-bottom:1rem;font:16px monospace}}</style>
    <h1>Pair Grok Bot with rogdesktop</h1>{setup}
    <p>Choose Authorize. Copy the complete new authorization link into
    <strong>this window's address bar</strong>. Keep the terminal open.</p>
    <p>Only enter the private terminal code on <strong>{url.removesuffix("/mcp")}/authorize</strong>.
    Check the default profile, permissions and <code>{CALLBACK}</code> callback.
    Approve once and wait for confirmation in the terminal.</p>"""


def approve(page: Path, pilot: Pilot, previous: str) -> None:
    command = [
        "brave",
        f"--user-data-dir={page.parent / 'browser'}",
        "--no-first-run",
        "--no-default-browser-check",
        "--disable-background-mode",
        f"--host-resolver-rules=MAP {pilot.host}:443 127.0.0.1:{pilot.port}",
        page.as_uri(),
    ]
    # A spent approval can leave the old grant intact until token exchange.
    previous = previous.removesuffix("; approval pending")
    deadline = time.monotonic() + 600
    exchanged_by = None
    with sp.Popen(command, stdout=sp.DEVNULL, stderr=sp.DEVNULL) as browser:
        try:
            while True:
                status = pilot.status()
                if "approval pending" not in status:
                    if status != previous and ": paired (" in status:
                        print(status)
                        return
                    if exchanged_by is None:
                        exchanged_by = time.monotonic() + 65
                        print("Waiting for Grok Bot to finish the token exchange…")
                    elif time.monotonic() >= exchanged_by:
                        raise RuntimeError(
                            "No new grant. Check Grok Bot's localhost:8787 callback."
                        )
                if exchanged_by is None and time.monotonic() >= deadline:
                    raise RuntimeError(
                        "Approval timed out. Run grok-pair again for a fresh code."
                    )
                if browser.poll() is not None:
                    raise RuntimeError("Brave closed before pairing was confirmed.")
                time.sleep(3)
        finally:
            if browser.poll() is None:
                browser.terminate()
                try:
                    browser.wait(timeout=5)
                except sp.TimeoutExpired:
                    browser.kill()


def pair(pilot: Pilot, previous: str, new: bool, directory: Path) -> None:
    if not (
        sys.stdin.isatty()
        and sys.stdout.isatty()
        and (os.getenv("DISPLAY") or os.getenv("WAYLAND_DISPLAY"))
    ):
        raise RuntimeError("Run in a private terminal on the desktop running Grok Bot.")
    listeners = output(["ss", "-Hltnp", "sport = :8787"])
    if any("grok" not in line.lower() for line in listeners.splitlines()):
        raise RuntimeError("Another app owns port 8787. Free it and restart Grok Bot.")
    if "pending" in previous or ": paired (" in previous:
        action = (
            "Register a new connector" if new else "Reconnect the existing connector"
        )
        if input(f"{action} and replace any pending code? [y/N] ").lower() != "y":
            return

    # Pair clears pending registrations. Register only after issuing the code.
    code = output([*pilot.deck, "pair"]).splitlines()[-1]
    client = pilot.register() if new else None
    page = directory / "setup.html"
    page.write_text(instructions(pilot.url, client))
    print(
        f"Private approval code (10 minutes, only at https://{pilot.host}/authorize):\n{code}",
        flush=True,
    )
    approve(page, pilot, previous)


def main() -> None:
    parser = argparse.ArgumentParser(prog="grok-pair", description=__doc__)
    options = parser.add_mutually_exclusive_group()
    options.add_argument(
        "--check", action="store_true", help="check connectivity without pairing"
    )
    options.add_argument(
        "--new",
        action="store_true",
        help="register a new connector instead of reconnecting",
    )
    host = sys.argv[1]
    args = parser.parse_args(sys.argv[2:])
    with tempfile.TemporaryDirectory(dir=os.getenv("XDG_RUNTIME_DIR")) as tmp:
        directory = Path(tmp)
        with connection(directory) as ssh, tunnel(ssh) as port:
            pilot = Pilot(host, port, (*ssh, *DECK))
            previous = pilot.status()
            print(previous)
            metadata = pilot.request(".well-known/oauth-protected-resource/mcp")
            if metadata.get("resource") != pilot.url:
                raise RuntimeError("Unexpected OAuth resource.")
            print("Private HTTPS endpoint verified.")
            if not args.check:
                pair(pilot, previous, args.new or ": unpaired" in previous, directory)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    try:
        main()
    except (KeyboardInterrupt, EOFError):
        sys.exit("Pairing cancelled.")
    except (OSError, ValueError, RuntimeError, sp.SubprocessError) as error:
        sys.exit(f"grok-pair: {error}")
