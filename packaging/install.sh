#!/bin/sh
# Installs the latest Next release on macOS or Linux.
#   curl -fsSL <site>/install.sh | sh
#   curl -fsSL <site>/install.sh | sh -s -- --version 1.2.3
#   curl -fsSL <site>/install.sh | sh -s -- --portable     (Linux: install under ~/.local)
set -eu

REPO=https://github.com/codekarta/next
BASE=${NEXT_DOWNLOAD_BASE:-$REPO/releases/download}
NAME=next-terminal

say() { printf '%s\n' "$*"; }
die() { printf 'next install: %s\n' "$*" >&2; exit 1; }
has() { command -v "$1" >/dev/null 2>&1; }

fetch() { curl -fsSL --retry 3 --connect-timeout 20 -o "$2" "$1" || die "could not download $1"; }

sha256() {
  if has sha256sum; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

as_root() {
  if [ "$(id -u)" = 0 ]; then "$@"
  elif has sudo; then sudo "$@"
  else die "root access is needed to run: $*"; fi
}

cleanup() {
  if [ -n "${mnt:-}" ]; then hdiutil detach -quiet "$mnt" 2>/dev/null || hdiutil detach -quiet -force "$mnt" 2>/dev/null || true; fi
  rm -rf "$tmp"
}

download() {
  say "Downloading $1"
  fetch "$BASE/v$version/$1" "$tmp/$1"
  want=$(awk -v f="$1" '$2 == f { print $1 }' "$tmp/SHA256SUMS")
  [ -n "$want" ] || die "$1 is not part of release $version"
  [ "$(sha256 "$tmp/$1")" = "$want" ] || die "checksum mismatch for $1"
}

link_command() { sh "$1/link-next"; }

install_mac() {
  [ "$(uname -m)" = arm64 ] || [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ] || die "Next needs an Apple Silicon Mac"
  major=$(sw_vers -productVersion | cut -d. -f1)
  [ "$major" -ge 15 ] || die "Next needs macOS 15 or later"
  file=$NAME-$version-macos-arm64.dmg
  download "$file"
  dir=${NEXT_APP_DIR:-/Applications}
  if [ -z "${NEXT_APP_DIR:-}" ] && [ ! -w "$dir" ]; then dir=$HOME/Applications; fi
  mkdir -p "$dir" "$tmp/mnt"
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "$tmp/mnt" "$tmp/$file" || die "could not open $file"
  mnt=$tmp/mnt
  rm -rf "$dir/.Next.app.new"
  ditto "$mnt/Next.app" "$dir/.Next.app.new"
  rm -rf "$dir/Next.app"
  mv "$dir/.Next.app.new" "$dir/Next.app"
  link_command "$dir/Next.app/Contents/Resources/next"
  say "Installed Next $version in $dir/Next.app"
}

install_portable() {
  dir=$NAME-$version-linux-$arch
  download "$dir.tar.gz"
  tar -xzf "$tmp/$dir.tar.gz" -C "$tmp"
  dest=${XDG_DATA_HOME:-$HOME/.local/share}/$NAME
  mkdir -p "$(dirname "$dest")"
  rm -rf "$dest.old"
  [ ! -e "$dest" ] || mv "$dest" "$dest.old"
  mv "$tmp/$dir" "$dest"
  rm -rf "$dest.old"
  link_command "$dest"
  say "Installed Next $version in $dest"
  has zsh || say "Install zsh before starting Next."
  missing=$(ldd "$dest/.blood/bin/next" 2>/dev/null | awk '/not found/ { print $1 }' | tr '\n' ' ')
  [ -z "$missing" ] || say "Install these missing libraries before starting Next: $missing"
}

install_linux() {
  case $(uname -m) in
    x86_64) arch=x86_64 debarch=amd64 ;;
    aarch64|arm64) arch=aarch64 debarch=arm64 ;;
    *) die "Linux builds are available for x86-64 and ARM64 only (found $(uname -m))" ;;
  esac
  glibc=$(getconf GNU_LIBC_VERSION 2>/dev/null | awk '{ print $2 }')
  [ -n "$glibc" ] || die "Next needs a glibc-based distribution"
  minor=${glibc#*.}
  minor=${minor%%.*}
  [ "${glibc%%.*}" -gt 2 ] || [ "$minor" -ge 38 ] || die "Next needs glibc 2.38 or later (found $glibc), such as Ubuntu 24.04, Debian 13, Fedora, or RHEL 10"

  if [ "$portable" = 1 ]; then install_portable; return; fi
  # apt reads local packages as an unprivileged user.
  chmod 755 "$tmp"
  if has apt-get; then
    file=${NAME}_${version}_${debarch}.deb
    download "$file"
    chmod 644 "$tmp/$file"
    as_root apt-get update
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y --allow-downgrades "$tmp/$file"
  elif has dnf || has yum; then
    file=$NAME-$version-1.${arch}.rpm
    download "$file"
    pm=yum
    ! has dnf || pm=dnf
    as_root "$pm" install -y "$tmp/$file"
  else
    install_portable
    return
  fi
  say "Installed Next $version"
}

main() {
  version=
  portable=0
  while [ $# -gt 0 ]; do
    case $1 in
      --version) [ $# -ge 2 ] || die "--version needs a value"; version=${2#v}; shift ;;
      --portable) portable=1 ;;
      -h|--help) say "Usage: install.sh [--version X.Y.Z] [--portable]"; exit 0 ;;
      *) die "unknown option $1" ;;
    esac
    shift
  done
  has curl || die "curl is required"
  os=$(uname -s)
  case $os in
    Darwin|Linux) ;;
    *) die "unsupported system $os. On Windows, run install.ps1 in PowerShell." ;;
  esac

  tmp=$(mktemp -d)
  trap cleanup EXIT
  trap 'exit 1' INT TERM
  if [ -n "$version" ]; then
    fetch "$BASE/v$version/SHA256SUMS" "$tmp/SHA256SUMS"
  else
    fetch "${NEXT_LATEST_BASE:-$REPO/releases/latest/download}/SHA256SUMS" "$tmp/SHA256SUMS"
    version=$(sed -n "s/.* $NAME-\([0-9][0-9.]*\)-.*/\1/p" "$tmp/SHA256SUMS" | head -n 1)
  fi
  case $version in
    ''|*[!0-9.]*) die "could not determine the release version" ;;
  esac

  case $os in
    Darwin) install_mac ;;
    Linux) install_linux ;;
  esac
  say "Type 'next' to use Next in this terminal, or open the Next app for its own window."
}

# Everything runs from here so a truncated download does nothing.
main "$@"
