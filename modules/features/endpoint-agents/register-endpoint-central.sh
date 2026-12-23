#!/usr/bin/env bash
set -euo pipefail
umask 077
base=$1
settings=/etc/manageengine/uems_agent/uemsagentsettings.json

# Preserve identity and agent-managed upgrades. Retry interrupted registration
# even when the previous attempt already wrote settings.
if [[ -x $base/bin/dcservice && -s $settings && ! -e $base/.registering ]]; then
  exit 0
fi
install -d -m 0700 "$base"
touch "$base/.registering"
cp -r "$2/." "$base/"
chmod -R u+w,go= "$base"
mkdir -p "$base"/{logs,data/certificates,conf,updates,lib}
for name in ServerInfo DupServerInfo; do
  install -m 0600 "$CREDENTIALS_DIRECTORY/serverinfo.json" "$base/conf/$name.json"
done

# Let NixOS start dcservice after registration, without recursive start jobs.
rc=0
SYSTEMD_OFFLINE=1 "$base/bin/dcregister" install "$base" UEMS || rc=$?
case "$rc" in
  0|61|63|100|101) ;; # Installed, possibly awaiting approval or connectivity.
  *) exit "$rc" ;;
esac
test -s "$settings"
rm "$base/.registering"
