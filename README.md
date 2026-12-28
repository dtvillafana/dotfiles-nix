# nixos-configs

These are David's nixos configs

# Fresh installation

Use the bootstrap variant of the matching host configuration for the first switch. It contains the
normal system and home configuration, but omits SOPS secrets and features that require them.

```bash
sudo nixos-rebuild switch \
  --flake "github:dtvillafana/dotfiles-nix#nodenameBootstrap" \
  --extra-experimental-features "nix-command flakes"
```

Available bootstrap configurations are `rogdesktopBootstrap`, `capcuDellBootstrap`,
`thinkpadBootstrap`, `hpenvynixBootstrap`, `cap765Bootstrap`, `hp-xeonBootstrap`, and
`fractalBootstrap`.

Set the profile user's password if needed, then install the existing recipient SSH private key at
`/home/USERNAME/.ssh/id_ed25519`. The key must be owned by that user and have mode `0600`. A newly
generated key cannot decrypt the existing secrets until the secrets are re-encrypted for it.

Switch to the normal configuration after the required keys are installed:

```bash
sudo nixos-rebuild switch --flake "github:dtvillafana/dotfiles-nix#nodename"
```

For a local checkout, use `path:/home/vir/git-repos/dotfiles-nix` instead of the GitHub flake URL.

## Updating Nix pins

The repo's sources are declared in [`.tack/pins.toml`](.tack/pins.toml) and locked in
`.tack/pins.lock.json`. From the repo root, run `tack look --exclude=vendor-packages`
to preview updates, `tack update` to update the pin set, or `tack update <pin> ...`
to update selected pins. Before the first rebuild, use `nix run .#tack -- update <pin> ...` if Tack
isn't on your path. Static downloads are frozen so routine updates skip them.
To replace one, update its URL and run `tack update <pin> --accept`.
OpenComputerUse follows the newest stable release tag during routine updates.

The `nrf`, `nrc`, and `nrfc` aliases run Tack before rebuilding. If the build
fails, they ask `determinate-nixd fix hashes` to apply unambiguous corrections
from that build to `modules/hm-features/agent-deck.nix`. They retry once if
the file changed. Commit any updated `vendorHash` with the Tack lock file.

For a changed source patch, run `tack update <source-pin>` and commit the updated
lock and generated `.tack/diffs/` files with the patch. Nix builds those patched
sources on demand. Patches against packages inherited from nixpkgs are tracked
as local path pins and still apply in the package build.

# Additional setup

## Hyprland desktop

All Linux desktop users (`vir`, `capcu`, and `guest`) use Hyprland with UWSM.
See [the migration guide](modules/hm-features/hyprland/README.md) for building
each node, the Wayland replacements, VNC ports, and required hardware tests.
Nix-on-Droid remains terminal-only.

## Blender MCP (vir)

The configuration installs MCP for Blender and its matching add-on, and registers
the `blender` MCP server in OpenCode. The server connects to `localhost:9876`;
telemetry is disabled. No `uvx` or upstream setup script is needed.

After switching the configuration:

1. Open Blender, go to **Edit → Preferences → Add-ons**, search for **MCP for Blender**,
   and enable it. Save Preferences if automatic saving is disabled.
2. In the 3D viewport, press **N** and open the **MCP for Blender** tab. If the server
   is not already running, click **Start MCP Server**.
3. Restart OpenCode and use `/mcps` to check the `blender` connection. Ask OpenCode
   to inspect the current Blender scene as an end-to-end check.

Keep the add-on bound to localhost: its socket can execute Python inside Blender
and has no authentication. Save your scene before asking an agent to modify it.
This setup targets stock Blender; only one Blender instance should listen on port
9876 at a time. Enable optional asset integrations and their credentials in Blender
only when needed.

## Proton Mail MCP (vir)

The `protonMail` Home Manager feature installs `protonmail-bridge-mcp` and registers
`protonmail_bridge` plus the Proton Mail skill globally in OpenCode. It uses the
vendored server from NDRL-notes; that checkout is not needed at runtime.

Before first use, initialize the standard Unix `pass` CLI (not Proton Pass) with
an existing GPG key that has an encryption-capable secret key:

```sh
gpg --list-secret-keys --keyid-format LONG
pass init <GPG-key-fingerprint>
```

Skip `pass init` if your default password store is already initialized. GPG's
pinentry must be usable in your session; the background service cannot answer
terminal prompts. Bridge prefers an initialized, usable `pass` store for new
vaults.

`cap765`, `fractal`, `hp-xeon`, `rogdesktop`, and `thinkpad` use the seeded
[Bridge fork](https://github.com/dtvillafana/proton-bridge/tree/master).
Sops-nix installs `secrets/proton-bridge-seed.json` as
`/run/secrets/proton-bridge-seed` (owned by `vir`, mode `0400`). Bridge and the
MCP read that same file to derive the local IMAP/SMTP password. The encrypted
file contains the Proton account's primary email as `bridge_username` and a
32-byte random `bridge_password_seed` encoded as 64 hex characters.

Sign in to Proton once on each host in `protonmail-bridge --cli`, then exit the
CLI. No separate MCP credential setup is needed on hosts using the seed.
On the next mail request, the MCP starts `protonmail-bridge.service` if Bridge
is not already listening.

To rotate the password, replace `bridge_password_seed` using
`sops edit secrets/proton-bridge-seed.json` and switch the updated configuration
on each host. Restart `protonmail-bridge.service` if it is already running.
The MCP reads the new seed on its next request; Bridge reads it at startup.

`hpenvynix` keeps local credentials until its `vir` age recipient is enrolled.
For local credentials, run `info` in the Bridge CLI and use
`protonmail-bridge-mcp --configure` in another terminal with the CLI still open.

Bridge restores its Proton account from its own vault using `pass` and GPG;
the MCP's saved credentials authenticate only to local IMAP and SMTP. The
`protonMail` feature installs `pass` and includes it on the Bridge service's
`PATH`, rather than providing GNOME Keyring D-Bus services.
Existing Bridge vaults remember their keyring backend: installing `pass` alone
does not migrate a GNOME Keyring vault. Keep the old keyring available until you
have migrated using Bridge's keychain settings, or backed up the existing Bridge
state and signed in with a fresh vault using `pass`. To reopen the CLI after
the service has started, run `systemctl --user stop protonmail-bridge` before
starting `protonmail-bridge --cli`. Service logs are available with
`journalctl --user -u protonmail-bridge`.

Use `/mcps` to verify the connection. Attachments are confined to the active
project, or `NDRL_BOARD_ROOT` when explicitly set. Sending still requires approval
of the exact recipients, subject, and body. A project-local server with the same
name overrides the global entry; remove that entry to use the packaged version.

## Pair Grok Bot with Agent Deck

Open Grok Bot on any `vir` desktop and run `grok-pair` in a private terminal
on **that same machine**. Other hosts need SSH access to `vir@rogdesktop`.
`grok-pair --check` verifies the private HTTPS endpoint and reports the
`default` profile's pairing status without issuing a code.

1. For an active pairing, choose **Reconnect** in Grok Bot. For a first pairing
   or `grok-pair --new`, add a **Remote HTTPS** connector using the URL and
   public client ID in the temporary Brave window. Leave the client secret blank.
2. Copy the complete OAuth link from Grok Bot into that window's address bar.
   Verify `https://deck-pilot.tailcf24ad.ts.net/authorize`, the `default`
   profile, the requested permissions and the `www.cursor.com` callback.
   Enter the ten-minute terminal code only on that page. Approve once.
3. Wait for the terminal to confirm a new grant. The helper closes its temporary
   browser and tunnel automatically. Running `pair` again invalidates the
   pending code and clears unpaired client registrations.

The connector stays on `rogdesktop`. The local browser routes just the pilot
hostname through its private Tailscale node, keeping `localhost:8787` on the
Grok Bot desktop for the final callback. On `rogdesktop`, Hermes WebUI uses
`http://127.0.0.1:8788` to leave that port available.

## Buddy GitHub watcher

`rogdesktop` runs the Buddy watcher for `vir` via Home Manager. The feature
registers or updates the loopback watcher, merges its GitHub sender routes,
and starts a headless Agent Deck engine and a Cloudflare Quick Tunnel.
SOPS installs the webhook signing secret and repo-scoped worker PAT at
runtime; neither plaintext value is part of a Nix build.

The machine still needs the `master` conductor configured and running,
`opencode2` authenticated, a checkout at `~/git-repos/i-got-a-buddy-web`, and
`gh` authenticated as a repo administrator to update and inspect deliveries
for existing hook `715126227`. Those logins, the hook itself, and the GitHub
label are not created by activation. Agent Deck's database, worktrees and
per-issue dispatch claims are writable state; back them up if migrating.
The tunnel is temporary and updates only that hook's URL and signing
configuration when it reconnects. Headscale is unchanged.

On the first switch from the manual setup, run
`systemctl --user disable --now github-watcher-tunnel agent-deck-watcher-engine`
as `vir` just before rebuilding. Home Manager backs up the two unmanaged
unit files, the dispatcher and the conductor policy to `.hm-bak` files;
check for existing backups with those names before switching. After the
switch, check both units and run
`~/.local/libexec/agent-deck/buddy-issues.py --dry-run`.
Nix's Git flake only sees tracked files: add the new module, helpers and
encrypted secrets to Git before rebuilding, or explicitly use `path:.#rogdesktop`.

If GitHub invalidates the worker token or you rotate the webhook secret,
update `secrets/buddy-watcher.json` through SOPS and rebuild. Restart
`agent-deck-watcher-engine` and then `github-watcher-tunnel` if needed.

## Endpoint agents (capcu)

On `capcuDell` and `cap765`, `capcu-agent-session.service` starts
`capcu-agents.target` at the first `capcu` login and stops it after the last
`capcu` logout. SSH logins count, and locking the desktop keeps a session open.
The agents run as root across the host, including concurrent `vir` sessions.
Bootstrap configurations omit the agents, timers and enrollment secrets.

| Agent | Service | Agent-managed installation |
| --- | --- | --- |
| Rapid7 Insight Agent | `ir_agent` | `/opt/rapid7/ir_agent` |
| CrowdStrike Falcon Sensor | `falcon-sensor` | `/opt/CrowdStrike` |
| ManageEngine Endpoint Central | `dcservice` | `/usr/local/manageengine/uems_agent` |

System rebuilds do not fetch the private `vendor-packages` pin.
`capcu-agent-packages.service` fetches it as `capcu` at login when the pinned
installers are missing. First-time provisioning needs access to CapCU Gitea.
To update the pin, run `tack update vendor-packages` as `capcu` on the work network.
The two `capcu` SSH keys are the SOPS recipients for `secrets/rapid7.json` and
`secrets/endpoint-agents.json`. Falcon uses the CID on first setup. Endpoint
Central registers with the supplied server information before `dcservice`
starts. Its hourly upgrade checks and two-hourly log uploads run only during
`capcu` sessions. Rebuilds preserve each agent's local identity and updates.

After switching, check `systemctl status capcu-agent-session capcu-agents.target
ir_agent falcon-sensor dcservice`. For installer fetch or build issues, check
`journalctl -b -u capcu-agent-packages`; after restoring work network access, retry
with `sudo systemctl restart capcu-agents.target` while logged in as `capcu`.
For registration issues, check
`journalctl -b -u endpoint-central-register -u dcservice`.

## Headscale

Normal NixOS hosts connect to `https://ts.dvilla.me` automatically (the connection is
shared by all users). `capcuDell` uses `--shields-up` to block incoming connections
from tailnet peers. The tunnel UDP port is open, exit-node client
routing is enabled, and failed enrollment/settings attempts retry automatically.
`secrets/secrets.json` must contain a valid, reusable `headscale_preauth_key`, and
each host must have a user SSH key that can decrypt that file. When adding a new
recipient to `.sops.yaml`, run `sops updatekeys secrets/secrets.json` to update the
encrypted file too. Bootstrap configurations do not connect automatically.

After switching, check `tailscale status` and
`systemctl status tailscaled-autoconnect`. `hpenvynix` still needs its user public
key enrolled as a SOPS recipient before automatic enrollment can work with its own key.
On Nix-on-Droid, use the native Android Tailscale app with `https://ts.dvilla.me`
as its alternate coordination server; the NixOS systemd service does not apply there.

`headscale-toggle` switches between mesh-only mode and using
`nixos-headscale-linode` as the exit node with Headscale-managed DNS.
Mesh-only mode uses the normal default route and DNS, except that hostnames and
`git.dvilla.me` and `*.pages.dvilla.me` still resolve through Headscale and connect over the tailnet.
Tailnet devices remain accessible in both modes. The command requires sudo access
and brings Tailscale up if it is disconnected, explicitly using `https://ts.dvilla.me`.
After a reboot or configuration switch, it defaults to mesh-only mode.
Check `tailscaled-autoconnect.service` if Headscale is not connected.
The toggle reads the configured exit-node preference, not peer reachability.
It applies both settings with one `tailscale up` using the host's configured flags.
If this takes many seconds, check
`journalctl -u tailscaled` for daemon/control-server errors. A configuration
switch can reapply the mesh-only defaults through `tailscaled-set.service`.

## Nix-on-Droid

Install [Nix-on-Droid](https://github.com/nix-community/nix-on-droid) on an aarch64 Android
device, then switch to the flake configuration:

```bash
nix-on-droid switch --flake "github:dtvillafana/dotfiles-nix#default"
```

The `default` output is under `nixOnDroidConfigurations`; use
`path:/path/to/dotfiles-nix#default` for a local checkout. It includes the shared Git and tmux Home
Manager modules.

## SSH access between NixOS hosts

`modules/home/ssh.nix` lists the users' generated SSH public keys by host and
username. Every NixOS host (including bootstrap configurations) authorizes all listed
keys for its existing `vir` and `capcu` accounts; root and guest are unchanged.
SSH clients offer `~/.ssh/id_ed25519` as well as the existing SOPS-managed key.
Private keys stay on their originating machines.

To enroll another key, copy that user's `~/.ssh/id_ed25519.pub` into the registry
and rebuild every destination host. The registry currently includes `vir` and `capcu`
on `rogdesktop`, `capcu` on `capcuDell`, and `vir` on `hp-xeon` and `thinkpad`.
The keys for `capcu` on `thinkpad`, `vir` and `capcu` on `hpenvynix`, and `capcu`
on `cap765` still need to be added.
Do not overwrite existing private keys: they may also be needed to decrypt SOPS secrets.

## Secrets

`~/.config/sops/age/keys.txt` may be populated from gopass for interactive SOPS use. NixOS secret
activation uses `/home/USERNAME/.ssh/id_ed25519`.

```bash
gopass clone vps:~/git-repos/pass
```

GnuPG uses terminal pinentry in SSH sessions with a TTY. Local shells and
desktop apps use the system's configured pinentry. For a one-off SSH command
that needs a prompt, allocate a terminal with `ssh -t HOST COMMAND`.

After switching configurations, open a fresh shell and run
`gpgconf --reload gpg-agent` if the agent is already running. A
`pinentry-program` override in `~/.gnupg/gpg-agent.conf` takes precedence over
the system configuration.

The `capcu` profile treats encrypted gopass entries as binary in Git diffs.
On activation it removes gopass's default decrypt-on-diff hook from the
existing root store, so Git history and diffs don't open pinentry. Use
`gopass show <entry>` or `gopass history --password <entry>` to intentionally
decrypt current or historical values.

To inspect a plaintext diff without restoring the hook, run this in a
foreground shell where it is safe to display both versions of the secret:

```bash
gopass git -- --no-pager -c 'diff.gpg.textconv=gpg --no-tty --decrypt' \
  diff HEAD^ HEAD -- path/to/entry.gpg
```

# First time setup notes

1. First-time setup may require setting the profile user's password from the root account with `passwd`.
2. You may have to connect to predefined SSH hosts to add them to `known_hosts`.

## Attach to remote Agent Deck sessions

Run Agent Deck on the machine where you copy the screenshot, not inside an SSH
shell. Register the SSH host once, then attach to the existing session:

```sh
agent-deck remote add work capcu@capcuDell
agent-deck remote attach work <session-title-or-id>
```

Home Manager merges its settings into a writable Agent Deck config on each
activation. Nix wins for keys it defines; other keys, including remotes added
with `remote add`, are preserved. Agent Deck's saved sessions are not touched.
If `remote add` reports a read-only Nix store path, apply the updated Home
Manager configuration on the client first.
If SSH cannot find the remote binary on its default `PATH`, pass
`--agent-deck-path /etc/profiles/per-user/capcu/bin/agent-deck` to `remote add`.

The current Agent Deck build doesn't forward clipboard images to OpenCode 2.
To attach an image, copy it to the server with `scp`, then paste its absolute
server path by itself into OpenCode.
