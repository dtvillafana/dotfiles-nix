#!/usr/bin/env bash
set -euo pipefail
umask 077
components=$1
base=/opt/rapid7/ir_agent

# Keep newer components installed by the agent's own updater.
install_component() {
  local name=$1 binary=$2 dir=$base/components/$1 version newest
  local sources=("$components/$name"/*.*)
  if [[ ${#sources[@]} != 1 || ! -x ${sources[0]}/$binary ]]; then
    echo "Expected one packaged version of $name containing $binary" >&2
    exit 1
  fi
  version=${sources[0]##*/}
  mkdir -p "$dir/common"
  newest=$({
    echo "$version"
    find "$dir" -mindepth 1 -maxdepth 1 -type d -name '[0-9]*' -printf '%f\n'
  } | sort -V | tail -n 1)
  [[ $newest == "$version" ]] || return 0

  if [[ ! -d $dir/$version ]]; then
    rm -rf "$dir/.new"
    cp -r "${sources[0]}" "$dir/.new"
    chmod -R u+w,go= "$dir/.new"
    mv "$dir/.new" "$dir/$version"
  fi
  if [[ $name == bootstrap ]]; then
    install -m 0500 "$dir/$version/$binary" "$base/ir_agent"
  else
    ln -sfn "$dir/$version/$binary" "$dir/$name"
  fi
}

if [[ -d $components ]]; then
  install_component insight_agent ir_agent
  install_component agent_core rapid7_agent_core
  install_component endpoint_broker rapid7_endpoint_broker
  install_component bootstrap bootstrap
elif [[ ! -x $base/ir_agent ]]; then
  echo "Rapid7 installers are unavailable; see capcu-agent-packages.service" >&2
  exit 1
fi

ssl=$base/components/bootstrap/common/ssl
mkdir -p "$ssl"
install -m 0600 "$CREDENTIALS_DIRECTORY"/{cafile.pem,client.crt,client.key} "$ssl/"

# The agent owns its configuration after first start.
config=$base/components/insight_agent/common/config.json
[[ -e $config ]] || install -m 0600 "$CREDENTIALS_DIRECTORY/config.json" "$config"
