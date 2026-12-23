#!/usr/bin/env bash
set -euo pipefail
umask 027
base=/opt/CrowdStrike
install -d -m 0750 "$base"

# The Falcon update policy can select an older build. Seed only once.
if [[ ! -x $base/falcond || ! -x $base/falconctl ]]; then
  cp -r --remove-destination "$1/." "$base/"
  chmod -R u+w,o-rwx "$base"
fi

if ! "$base/falconctl" -g --cid >/dev/null 2>&1; then
  # falconctl echoes an invalid CID to stderr.
  if ! "$base/falconctl" -s --cid="$(<"$CREDENTIALS_DIRECTORY/cid")" >/dev/null 2>&1; then
    echo "Failed to configure the Falcon customer ID" >&2
    exit 1
  fi
fi
"$base/falconctl" -g --cid >/dev/null 2>&1
