# Hyprland desktop (all Linux nodes and users)

`vir`, `capcu`, and `guest` now use Hyprland 0.55.4 from the existing flake
lock, with UWSM, XWayland for legacy applications, PipeWire, the Hyprland
screencast portal, and GTK file-picker portals. This applies wherever those
users exist on rogdesktop, capcuDell, thinkpad, hpenvynix, and cap765, including
bootstrap configurations. Nix-on-Droid stays terminal-only: Android does not
provide a NixOS graphical/login session.

## Replacements

| Previous component | Replacement |
| --- | --- |
| i3 / guest Plasma | Hyprland with the existing Super shortcuts and named workspaces |
| i3status / i3bar | Waybar, including workspace, audio, network, and tray modules |
| x0vncserver | WayVNC with screen capture, keyboard, mouse, and clipboard support |
| xdotool password typing | wtype; keepmenu also uses its wtype backend |
| xdotool mouse mode | ydotool and its system input-simulation service |
| scrot / xclip screenshot and OCR | grim / slurp / Tesseract / wl-clipboard |
| feh wallpaper | swaybg, using `~/pictures/wallpaper.jpg` |
| xss-lock / i3lock | hypridle / hyprlock, including explicit lock and pre-suspend lock |
| autorandr / ARandR | Hyprland hotplug monitor rules / wdisplays |
| X11 display guessing for xdg-open | Current UWSM activation environment for detached shells |

Hokum replaces Dunst for notifications; NetworkManager's tray applet
and the installed GUI applications are retained. XWayland remains enabled
because some applications still require X11; it is not an Xorg desktop session.
The old i3, startx, autorandr, and Plasma session definitions are removed.

## Configuration ownership

- `programs.fuzzel` in `modules/hm-features/launcher.nix` owns the launcher
  theme. Super+D searches applications and PATH executables with fzf-style
  matching; Super+Shift+D selects a PATH executable or enters a shell command.
  Fuzzel also handles credential, system-action, process, and keepmenu
  selections without Wofi's GTK redraw/layout behavior. App launches use
  `$XDG_CACHE_HOME/fuzzel-apps`; shell commands use a separate
  `$XDG_CACHE_HOME/fuzzel-commands` cache (normally `~/.cache/fuzzel-commands`).
  Each Fuzzel shortcut has its own frequency cache: gopass and work credentials
  use separate `fuzzel-credentials-<field>` and `fuzzel-work-credentials-<field>`
  files for password, username, and OTP. Keepmenu, process lists, system actions,
  and confirmations use distinct `fuzzel-<menu>` files in the same cache directory.
  Credential caches contain labels and counts,
  not passwords; newly created menu caches are private to the user. Ranking
  uses launch counts, not recency-weighted frecency. Credential menus accept
  only existing entries, and confirmations initially select Cancel. Keepmenu's
  password-entry prompts bypass caching and retain password masking.
- NixOS `programs.hyprland` installs Hyprland and configures UWSM, XWayland,
  and system portals in `modules/features/hyprland-desktop.nix`.
- Home Manager `wayland.windowManager.hyprland` generates `hyprland.lua` from
  `modules/hm-features/hyprland/_settings.nix`: desktop settings, workspace
  bindings, window rules, static shortcuts, and resize/bar/workspace submaps.
  The underscore keeps this
  private Home Manager module out of the flake's recursive imports.
- `config.lua` is appended through Home Manager's `extraConfig` option (the
  pinned release-26.05 module does not provide `extraLuaFiles`).
  It retains custom group/focus/reorder callbacks, the mouse submap, and
   startup hooks for the tray applet and wallpaper. Hokum notifications run as a
   graphical-session user service, with updates managed through Nix. It still
   loads the existing `monitors.lua` and per-user `user.lua` overrides.
- Hokum is built using its upstream flake, pinned in `.tack/pins.lock.json`. Run
  `tack update hokum` to select the latest upstream revision, then
  rebuild. Ordinary rebuilds keep the locked revision.
  Home Manager seeds a writable `~/.config/hokum/config.kdl` once (with update
  checks disabled). Hokum owns subsequent settings and DND changes; rebuilds
  preserve them and migrate any previous Nix-store symlink to a writable copy.
  An Agent Deck app rule is seeded if absent, enabling its notification sound
  without enabling sounds for other apps. Agent Deck's desktop alerts are enabled
  on Hokum desktops; the pinned Agent Deck fork includes idle/completed turns alongside
  input/permission prompts and errors. Repeated polls of the same state are silent.
  The `agent-deck-notify` user service monitors transitions during the desktop session.
  Hokum's DND and per-app settings still apply.
- `programs.waybar`, `services.hypridle`, `programs.hyprlock`, and
  `services.hyprpolkitagent` own their settings and services. UWSM owns
  `graphical-session.target`; Home Manager's separate Hyprland session target
  is disabled. Waybar and Hypridle are no longer spawned from Lua.
- `hyprwhichkey-src` pins the [Hyprwhichkey fork](https://github.com/dtvillafana/hyprwhichkey/tree/held-modifier-filter).
  `packages/hyprwhichkey.nix` bundles the overlay with AGS 2, and Home Manager
  installs `examples/hyprwhichkey-held.lua` from the same commit. The user
  service follows the graphical session. JetBrains Mono Nerd
  Font and Symbols Nerd Font are installed systemwide by the common NixOS module.

After switching this migration, log out and back in so the old compositor-started
Waybar/Hypridle processes are replaced cleanly by their systemd services.

## Build before switching

Use a path flake URL so newly created files are included without staging your
other changes. First build the configuration **on each matching node**:

```sh
sudo nixos-rebuild build --flake "path:$PWD#capcuDell"
```

Replace `capcuDell` with `rogdesktop`, `thinkpad`, `hpenvynix`, or `cap765`.
Append `Bootstrap` when building without secrets. These builds evaluate the
complete system and Home Manager configurations; the local syntax checks alone
do not prove that every host builds or that its graphics hardware works.

Save your work and switch from a TTY or SSH, not a running desktop terminal:

```sh
sudo nixos-rebuild switch --flake "path:$PWD#capcuDell"
```

The Dell uses a Wayland SDDM greeter and defaults to **Hyprland (UWSM)**.
Other hosts keep their existing TTY login workflow; log out and back in to pick
up ydotool group membership, then run:

```sh
uwsm start hyprland-uwsm.desktop
```

Do not start Hyprland inside an old X11 session. There is no configured i3
fallback now; retain the previous NixOS generation for rollback. Do not roll
out unattended to all nodes before testing one locally.

## VNC

WayVNC starts with each user's graphical session and stops with it. It captures
all outputs, disables client-driven display resizing, and binds only to
IPv4/IPv6 loopback (`127.0.0.1` and `::1`), matching the old Dell listener.
No firewall ports are opened. Ports are:

| Session | Port |
| --- | --- |
| capcu on capcuDell | 5901 |
| capcu on other nodes | 5900 |
| vir | 5902 |
| guest | 5903 |
| Dell SDDM login screen | 5901 |

The Dell greeter runs a minimal Hyprland compositor and its own WayVNC process.
On login, that compositor exits and capcu's WayVNC service takes over the same
port. **The VNC connection will drop; reconnect after login or logout.** This
handoff needs testing on the actual Dell before depending on remote-only access.
SDDM can keep the greeter alive for about five seconds after starting the user
session. The user server retries indefinitely, including after a clean exit;
systemd startup rate limiting is disabled so port contention or monitor hotplug
cannot permanently prevent it from returning.
Logging into a different user means connecting to that user's port instead.
Other nodes require a running user session; WayVNC does not itself create a
session or provide a login screen. Inactive VT sessions may stop rendering.

Example SSH tunnel for the Dell, then connect your viewer to `localhost:5901`:

```sh
ssh -N -L 5901:127.0.0.1:5901 capcu@capcuDell
```

Like the old configuration, VNC has no separate password: SSH is the remote
authentication/encryption boundary. **Local users can also connect to these
loopback listeners.** Do not change the bind address to a public interface
without configuring VNC authentication and encryption.

### Dell cursor and dragging fixes

The Dell enables `wayvnc.renderCursor` for capcu and the greeter. The cursor is
embedded in screen frames, avoiding Hyprland's failing cursor-image capture.
Its host-local WayVNC patch suppresses separate cursor capture in overlay mode
so Remmina does not receive a second, potentially black-square cursor. Keep
Remmina's **Show local cursor** disabled (the saved Dell profile already does).

The Dell also backports Hyprland commit
`259866f60ce497859aebf7fc0c475655a6787a9d`: absolute pointer motion must send a
`wl_pointer.frame` event for applications to process movement during dragging.
Remove that patch once the pinned compositor includes the upstream fix.
Rebuilding alone does not replace a running compositor: save work, log out,
and log back in to activate the input fix. Reconnect VNC after the handoff.

The live cursor workaround applied on 2026-11-02 uses a runtime-only user unit
drop-in. After deploying the declarative configuration, remove that override
on the Dell (or reboot, which clears it automatically):

```sh
rm -f "$XDG_RUNTIME_DIR/systemd/user/wayvnc.service.d/90-vnc-cursor-fix.conf"
systemctl --user daemon-reload
systemctl --user restart wayvnc
```

### Dell reboot acceptance gate

Tailscale is temporarily disabled **only on capcuDell**, because the office
firewall blocks Headscale. Its DNS helper is also disabled. Use LAN SSH
(`capcudell.capcu.org`, currently `172.20.1.222`) for the tunnel and recovery,
not a tailnet address. Remove the host's `services.tailscale.enable` override
and rebuild to restore it. The other hosts are unchanged.

Do not count a successful build as a successful remote-access test. Build on
the Dell first, retain its previous generation, and keep an independent LAN
SSH shell and local/onsite access available for the first switch/reboot.
Switching may stop the old desktop and disconnect VNC; save work first.

After reboot, **before anyone logs in locally**:

1. Open the existing SSH/VNC client profile using the LAN hostname and port
   5901. Verify the SDDM login screen renders and accepts keyboard/mouse input.
2. Log in remotely as capcu, wait for the greeter to exit, and reconnect to
   the same port. Verify all expected monitors (including the portrait output),
   mouse movement/clicks, Ctrl/Super shortcuts, and clipboard in both directions.
3. Lock and unlock remotely. Log out, reconnect, and verify SDDM returns;
   log in again. Repeat with the usual dock/monitor arrangement.
4. Check `systemctl --user status wayvnc`,
   `journalctl --user -b -u wayvnc`, and
   `journalctl -b -u display-manager`. A listening port alone does not prove
   working frame capture or input.

If this fails, recover through the independent SSH shell or a local TTY:

```sh
sudo nixos-rebuild switch --rollback
sudo reboot
```

Alternatively select the previous generation in the boot menu. Do not garbage
collect that generation until the complete reboot/login/logout test passes.
Unlike the old single X11 server, the Wayland greeter/user handoff disconnects
the viewer; seamless login/logout continuity is not promised.

## Single window forwarding

Waypipe forwards one Wayland application into the local Hyprland session. It is
not a cropped VNC view: the remote process connects to waypipe, not to the
Dell compositor, so the Dell does not need an unlocked local desktop. The
Hyprland home module installs `waypipe` for capcu, vir, and guest. Rebuild and
switch both the client and the remote host first. SSH remains the
authentication and encryption boundary. From a local Wayland session:

```sh
waypipe ssh capcu@capcuDell firefox
```

Use `capcu@capcudell.capcu.org` if `capcuDell` does not resolve. Electron and
Chromium apps need the same Ozone flag as the local session:

```sh
waypipe ssh capcu@capcuDell env NIXOS_OZONE_WL=1 code
```

If a window stays black or waypipe fails while opening a GPU buffer, retry with
`waypipe --no-gpu ssh ...`. The Dell's NVIDIA and DisplayLink outputs do not
reliably export dmabufs to another machine.

## Applications and screen sharing

- Browsers and Electron apps receive `NIXOS_OZONE_WL=1` through UWSM. Legacy
  applications can still run through XWayland; do not globally force all GTK/Qt
  programs to Wayland.
- In OBS, replace Xcomposite sources with **Screen Capture (PipeWire)** and
  select a browser window, not a monitor, for individual-window capture.
  The browser rule enables `render_unfocused` for hidden workspaces. Record a
  short workspace-switching test: applications can still throttle themselves,
  and NVIDIA/portal issues can affect capture. This rule uses extra GPU/power.
- Teams and browser meetings should select screens/windows through the portal.
  Test microphone, camera, audio, and sharing before a meeting.
- Webex is retained, but its native client's Wayland screen-sharing support
  depends on the vendor build. If sharing fails, use a supported browser client;
  XWayland alone cannot capture the complete Wayland desktop.
- Hex starts in the graphical session for vir, capcu, and guest, with its own
  settings window and Waybar tray icon. `modules/features/hex.nix` exports
  `homeModules.hex`, selected explicitly by each user profile, including
  bootstrap configurations. Its upstream Home Manager module owns the user
  service; its flake input follows our nixpkgs for graphics-driver compatibility.
  Hex alone uses a current Rust compiler from the pinned rust-overlay input,
  since its dependencies require a newer compiler than our system nixpkgs.
  Update with `tack update hex rust-overlay`, then rebuild.
- Hyprland forwards Left Alt and Right Alt to Hex through the GlobalShortcuts
  portal; Alt+Escape cancels. Choose Hold, Toggle, or double-tap behavior in
  Hex's settings; the shortcut key recorded there does not replace these
  compositor bindings. Release modifiers before text is pasted, since held Alt
  can interfere with Wayland paste. No input-group membership is needed.
- After switching, open `hex` and complete setup, or run `hex model install`
  to download the selected local model. Models and writable settings live under
  `~/.local/share/hex/`, outside the Nix store. No model downloads run during
  activation. The old Voxtype settings and models are left untouched, but its
  daemon and separate tray are no longer installed or started.
  PipeWire prerequisites come from desktop-services; select the Meteor as the
  default microphone on rogdesktop. Test recording and paste in your target app.
  Diagnose startup with `systemctl --user status hex` and
  `journalctl --user -u hex.service`. Hex needs a working Vulkan driver for its
  window, even when transcription uses the CPU.
- Super+Shift+G opens capcu's keepmenu database when secrets are enabled.
  Test username/password/Tab auto-typing into both native and XWayland apps.
  KeePassXC's own X11 auto-type is not made Wayland-compatible by this change;
  use keepmenu for auto-typing.

## Monitors and hardware

`modules/hm-features/monitors.nix` contains the translated rogdesktop, ThinkPad,
and Dell office positions/modes, including the portrait HDMI monitor. Unknown
outputs remain enabled at their preferred modes instead of being disabled by
an old XRandR profile. Hyprland applies rules again on hotplug.

**Verify connector names with `hyprctl monitors all`.** Dock/MST/DisplayLink
names can differ from X11; the translated Dell `DP-2`/`DP-1-7` assumptions may
need adjustment. Use wdisplays for interactive arrangement, then update the
Nix-generated Lua rules to persist it; reloading the configuration restores
those rules. The ThinkPad's fixed internal-screen position also applies when
undocked.

The Dell retains DisplayLink/evdi and NVIDIA modesetting. Its X11 reverse-PRIME
setup is replaced with NVIDIA render offload; Hyprland manages DRM outputs.
DisplayLink support and multi-GPU output routing are hardware/driver-dependent,
not guaranteed by config validation. Test the dock, unplug/replug, suspend,
and resume locally. `nvidia-offload` remains available for individual apps.

## Shortcuts and diagnostics

Super remains the main modifier. Workspace names, directional focus/movement,
resize/system/bar/workspace/mouse modes, gopass typing, audio, brightness, and
screenshot/OCR shortcuts carry over. Notable differences:

- Super+F1 or Waybar's keyboard icon toggles Hyprwhichkey's binding overlay.
  Holding either Super key alone for one second also shows it; another key event
  cancels the pending hold, and releasing Super hides only hold-opened help.
  Once the overlay appears, hold Shift, Alt, or Ctrl to show only shortcuts
  matching Super and the held modifiers. Either side works. Release the extra
  modifiers to restore the full list while still holding Super.
  Submap hints appear automatically and disappear when the mode exits.
  Native long-press detection shares `input.repeat_delay = 1000`, so normal key
  repeats and repeating shortcuts also begin after one second.
  Bindings have descriptions so upstream can list them.
- Super+B/V preselect the next split right/down.
- Super+W tabs workspace windows, not i3's arbitrary container tree or stacks.
- For capcu, Super+S/A select and type a work password/username through Fuzzel
  and `keepassxc-cli`. Super+Shift+O selects and types a KeePass TOTP;
  Super+O remains gopass OTP. The database is `~/mounts/t/IT/David_Villafana.kdbx`;
  update `workCredential` in `modules/home/capcu.nix` when moving it.
  The master password comes from the private SOPS `keepass_capcu` runtime file
  via stdin. Empty Username fields fall back to the entry's last path component,
  matching the gopass username shortcut. Super+G and Super+Shift+G are unchanged.
  Super+Space cycles windows.
- Super+Shift+H/K moves a tab earlier; Super+Shift+J/L moves it later.
  Shifted arrow keys behave the same; ungrouped windows move normally.
- Super+Shift+C/R reload the configuration, not restart the compositor.
- Super+Shift+E captures all displays and opens the screenshot in Satty.
  Log out is available from the power and session menu (Super+Backspace).
- Super+Ctrl+R (i3 title formatting) has no equivalent and is omitted.
- Super+Shift+T uses noninteractive sudo to stop matching processes across users
  (SIGTERM, like Super+T). It requires sudo permission; failures show a notification.
- Super+P/Shift+P disable/enable devices whose names contain `touchpad`.
- Super+- lowers brightness by 5%; Super+= or Super+Shift+= (Super++) raises it
  by 5%. Holding the shortcut repeats the adjustment.

All three desktop users can access ydotool's input-simulation socket. This
allows input injection, not access to raw physical input events. Gopass secrets
are passed through stdin, not process arguments, to ydotool with slower key events
for all applications, with extra delay for remote-desktop applications, to avoid
virtual-keymap translation and dropped characters. The ydotool typing path assumes
a US keyboard layout. Non-ASCII credentials (including `ñ` and `Ñ`) and control
characters use Ctrl+V instead, with a UTF-8 clipboard selection owned for at most
five seconds. This replaces the current clipboard; clipboard managers may retain
it, and remote sessions need clipboard sharing enabled. There are no idle screen-off timers,
preserving the previous rogdesktop behavior.

After logging in, check:

```sh
hyprctl configerrors
hyprctl monitors all
hyprctl clients
systemctl --user status wayvnc hyprwhichkey hyprpolkitagent hex
systemctl --user status xdg-desktop-portal xdg-desktop-portal-hyprland
journalctl --user -b -u wayvnc
```

On the Dell, also inspect `journalctl -b -u display-manager` if the greeter or its VNC server
fails. Verify lock/unlock, suspend/resume, screenshots/OCR, password typing,
clipboard exchange, and VNC keyboard/mouse before migrating the remaining nodes.
