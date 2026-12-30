#!/bin/sh
# Runs as root inside WSL for the Windows installer.
# Usage: wsl-setup.sh install | remove
set -eu
case ${1:-} in
  install)
    if ! command -v apt-get >/dev/null 2>&1; then
      echo "The default WSL distribution must be Ubuntu or Debian." >&2
      exit 10
    fi
    case $(uname -r) in
      *microsoft*|*Microsoft*|*WSL2*) ;;
      *) echo "WSL 2 is required." >&2; exit 11 ;;
    esac
    export DEBIAN_FRONTEND=noninteractive
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    chmod 755 "$tmp"
    cp "$(dirname "$0")/next-terminal.deb" "$tmp/next-terminal.deb"
    chmod 644 "$tmp/next-terminal.deb"
    apt-get update
    apt-get install -y --reinstall "$tmp/next-terminal.deb"
    /usr/bin/next --version
    ;;
  remove)
    DEBIAN_FRONTEND=noninteractive apt-get remove -y next-terminal
    ;;
  *) exit 2 ;;
esac
