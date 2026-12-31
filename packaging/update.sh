#!/bin/sh
# Checks for and installs newer Next releases. Installed as `update` beside `next`.
#   update check              report whether a newer release exists
#   update install            download and install the newer release
#   update auto               background check; installs when no password is needed
#   update mode [on|notify|off]
set -eu
umask 022
unset CDPATH
PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
export PATH

REPO=https://github.com/codekarta/next
BASE=${NEXT_DOWNLOAD_BASE:-$REPO/releases/download}
LATEST=${NEXT_LATEST_BASE:-$REPO/releases/latest/download}
NAME=next-terminal
DAY=86400
RETRY=3600

root=$(cd "$(dirname "$0")" && pwd -P)
state=${XDG_CACHE_HOME:-$HOME/.cache}/$NAME/update
conf=${XDG_CONFIG_HOME:-$HOME/.config}/$NAME
lock=$state/lock
tmp=
mnt=
stage=
locked=0
auto=0
offer=

say() { printf '%s\n' "$*"; }
die() { printf 'next update: %s\n' "$*" >&2; exit 1; }
has() { command -v "$1" >/dev/null 2>&1; }

# curl leaves out the quarantine flag that browsers add on macOS.
fetch() { # url dest [curl options]
  url=$1 out=$2
  shift 2
  proto='=https'
  [ -z "${NEXT_DOWNLOAD_BASE:-}${NEXT_LATEST_BASE:-}" ] || proto='=https,file'
  curl -q -fL --proto "$proto" --proto-redir '=https' --connect-timeout 20 \
    --speed-limit 1024 --speed-time 60 "$@" -o "$out" "$url"
}

sha256() {
  if has sha256sum; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

valid() {
  case $1 in *[!0-9.]*|'') return 1 ;; esac
  printf '%s\n' "$1" | grep -Eq '^[0-9]{1,9}\.[0-9]{1,9}\.[0-9]{1,9}$' && return 0
  return 1
}

newer() { # true when $1 is a later version than $2
  awk -v a="$1" -v b="$2" 'BEGIN {
    split(a, x, "."); split(b, y, ".")
    for (i = 1; i <= 3; i++) if (x[i] + 0 != y[i] + 0) exit !(x[i] + 0 > y[i] + 0)
    exit 1
  }'
}

save() { printf '%s\n' "$2" > "$state/$1.$$" && mv -f "$state/$1.$$" "$state/$1"; }
schedule() { save next-check $(( $(date +%s) + $1 )); }

mode() {
  m=$(cat "$conf/auto-update" 2>/dev/null || true)
  case $m in notify|off) echo "$m" ;; *) echo on ;; esac
}

set_mode() {
  if [ $# -gt 0 ]; then
    case $1 in
      on|notify|off) ;;
      *) say "Usage: next --auto-update [on|notify|off]" >&2; exit 2 ;;
    esac
    mkdir -p "$conf"
    echo "$1" > "$conf/auto-update"
    rm -f "$state/next-check" "$state/shown"
  fi
  case $(mode) in
    on) say "Automatic updates are on. Next checks once a day and installs updates that need no password." ;;
    notify) say "Next checks for updates once a day and tells you when one is available." ;;
    off) say "Automatic updates are off. Run 'next --check-update' to check yourself." ;;
  esac
}

unmount() {
  [ -n "$mnt" ] || return 0
  hdiutil detach -quiet "$mnt" 2>/dev/null || hdiutil detach -quiet -force "$mnt" 2>/dev/null || true
  mnt=
}

cleanup() {
  [ -z "$offer" ] || save available "$offer" || true
  unmount
  if [ -n "$stage" ] && [ -d "$stage" ]; then
    # Never throw away the only working copy.
    if [ -d "$stage/old" ] && [ ! -e "$target" ]; then mv "$stage/old" "$target" || true; fi
    if [ -e "$target" ]; then rm -rf "$stage" || true; fi
  fi
  [ -z "$tmp" ] || rm -rf "$tmp"
  [ "$locked" = 0 ] || rm -rf "$lock"
}

take_lock() {
  if ! mkdir "$lock" 2>/dev/null; then
    pid=$(cat "$lock/pid" 2>/dev/null || true)
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then return 1; fi
    # A lock without a pid may have been taken a moment ago.
    if [ -z "$pid" ] && [ -z "$(find "$lock" -prune -mmin +1 2>/dev/null)" ]; then return 1; fi
    rm -rf "$lock"
    mkdir "$lock" 2>/dev/null || return 1
  fi
  locked=1
  echo $$ > "$lock/pid"
}

# Sets kind (app, portable, deb, rpm, none), target, inner, and file.
detect() {
  kind=none target=$root inner=. file=
  case $(uname -s) in
    Darwin)
      file=$NAME-$version-macos-arm64.dmg
      case $root in
        *.app/Contents/Resources/next)
          kind=app target=${root%/Contents/Resources/next} inner=Contents/Resources/next ;;
      esac ;;
    Linux)
      case $(uname -m) in
        x86_64) arch=x86_64 debarch=amd64 ;;
        aarch64|arm64) arch=aarch64 debarch=arm64 ;;
        *) return 0 ;;
      esac
      if [ "$root" = "/opt/$NAME" ] && has dpkg && dpkg -S "$root/next" >/dev/null 2>&1; then
        kind=deb file=${NAME}_${version}_${debarch}.deb
      elif [ "$root" = "/opt/$NAME" ] && has rpm && rpm -qf "$root/next" >/dev/null 2>&1; then
        kind=rpm file=$NAME-$version-1.${arch}.rpm
      else
        kind=portable file=$NAME-$version-linux-${arch}.tar.gz
      fi ;;
  esac
}

# Prints why this copy cannot replace itself, or nothing.
blocker() {
  parent=$(dirname "$target")
  case $kind in
    none) echo "This copy of Next cannot update itself. Download the release from $REPO/releases/latest" ;;
    deb|rpm) has sudo || [ "$(id -u)" = 0 ] || echo "Installing the update needs root access. As root, run: $root/next --update" ;;
    app|portable)
      case $target in
        /Volumes/*|*/AppTranslocation/*)
          echo "Move Next to your Applications folder and open it from there to install updates."; return ;;
      esac
      if [ ! -w "$parent" ] || [ ! -w "$target" ]; then
        echo "You do not have permission to replace $target. Reinstall Next with: curl -fsSL $REPO/releases/latest/download/install.sh | sh"
      fi ;;
  esac
}

can_auto() {
  case $kind in app|portable) [ -z "$(blocker)" ] ;; *) return 1 ;; esac
}

latest() {
  fetch "$LATEST/SHA256SUMS" "$tmp/SHA256SUMS" -sS --max-time 30 --max-filesize 1000000 \
    || die "could not check for updates. Check your internet connection and try again."
  version=$(sed -n "s/.* $NAME-\([0-9][0-9.]*\)-.*/\1/p" "$tmp/SHA256SUMS" | head -n 1)
  valid "$version" || die "could not read the latest release version"
}

download() {
  want=$(awk -v f="$file" '$2 == f { print $1 }' "$tmp/SHA256SUMS")
  [ -n "$want" ] || die "$file is not part of release $version"
  say "Downloading $file"
  if [ "$auto" = 0 ] && [ -t 2 ]; then show=--progress-bar; else show=-sS; fi
  fetch "$BASE/v$version/$file" "$tmp/$file" "$show" --retry 3 || die "could not download $file"
  [ "$(sha256 "$tmp/$file")" = "$want" ] || die "checksum mismatch for $file. Nothing was changed."
}

blocked() {
  if [ "$kind" = app ]; then
    die "macOS did not allow Next to replace $target. Allow it under System Settings > Privacy & Security > App Management, or reinstall with: curl -fsSL $REPO/releases/latest/download/install.sh | sh"
  fi
  die "could not replace $target"
}

make_stage() {
  parent=$(dirname "$target")
  # Leftovers of an interrupted update.
  for old in "$parent/.$NAME-update."*; do
    [ -d "$old" ] && [ -O "$old" ] && rm -rf "$old" 2>/dev/null || true
  done
  stage=$(mktemp -d "$parent/.$NAME-update.XXXXXX" 2>/dev/null) || { stage=; blocked; }
}

swap() {
  [ "$(cat "$stage/new/$inner/VERSION" 2>/dev/null)" = "$version" ] || die "the download does not contain Next $version"
  trap '' INT TERM HUP
  mv "$target" "$stage/old" 2>/dev/null || blocked
  mv "$stage/new" "$target" 2>/dev/null || { mv "$stage/old" "$target"; blocked; }
  trap 'exit 1' INT TERM HUP
}

install_app() {
  xattr -d com.apple.quarantine "$tmp/$file" 2>/dev/null || true
  mkdir "$tmp/mnt"
  i=0
  until hdiutil attach -quiet -nobrowse -noautoopen -readonly -mountpoint "$tmp/mnt" "$tmp/$file"; do
    i=$((i + 1))
    [ "$i" -lt 3 ] || die "could not open $file"
    sleep 2
  done
  mnt=$tmp/mnt
  make_stage
  ditto --noqtn "$mnt/Next.app" "$stage/new" || die "could not copy Next $version"
  unmount
  xattr -dr com.apple.quarantine "$stage/new" 2>/dev/null || true
  codesign --verify --deep --strict "$stage/new" 2>/dev/null || die "the downloaded app is damaged. Nothing was changed."
  swap
}

install_portable() {
  make_stage
  mkdir "$stage/x"
  tar -xzf "$tmp/$file" -C "$stage/x" || die "could not unpack $file"
  mv "$stage/x/${file%.tar.gz}" "$stage/new" || die "$file has unexpected contents"
  swap
}

as_root() {
  if [ "$(id -u)" = 0 ]; then "$@"
  else sudo "$@"; fi
}

install_package() {
  # apt reads local packages as an unprivileged user.
  chmod 755 "$tmp"
  chmod 644 "$tmp/$file"
  if [ "$kind" = deb ]; then
    as_root apt-get update || say "Could not refresh the package lists. Continuing."
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y "$tmp/$file" || die "could not install $file"
  else
    pm=yum
    ! has dnf || pm=dnf
    as_root "$pm" install -y "$tmp/$file" || die "could not install $file"
  fi
}

install() {
  why=$(blocker)
  [ -z "$why" ] || die "$why"
  download
  case $kind in
    app) install_app ;;
    portable) install_portable ;;
    *) install_package ;;
  esac
  rm -f "$state/available"
}

begin() {
  has curl || die "curl is required"
  tmp=$(mktemp -d)
  trap cleanup EXIT
  trap 'exit 1' INT TERM HUP
  current=$(cat "$root/VERSION")
  valid "$current" || die "could not read the installed version"
}

up_to_date() {
  rm -f "$state/available"
  if [ -n "${TERMINAL_VERSION:-}" ] && [ "$TERMINAL_VERSION" != "$current" ]; then
    say "Next $current is installed. Restart Next to use it."
  else
    say "Next $current is up to date."
  fi
}

run_auto() {
  how=$(mode)
  [ "$how" != off ] || exit 0
  auto=1
  begin
  take_lock || exit 0
  schedule "$RETRY"
  say "$(date): checking for updates to $current"
  latest
  schedule "$DAY"
  if ! newer "$version" "$current"; then rm -f "$state/available"; exit 0; fi
  detect
  rm -f "$state/available"
  if [ "$how" = on ] && can_auto; then
    # If this fails, the prompt offers the manual update instead.
    offer=$version
    install
    offer=
    say "Installed $version"
  else
    save available "$version"
  fi
}

main() {
  cmd=${1:-}
  [ $# -eq 0 ] || shift
  [ "$cmd" = mode ] || [ $# -eq 0 ] || { say "next --check-update and next --update take no arguments" >&2; exit 2; }
  mkdir -p "$state"
  case $cmd in
    mode) [ $# -le 1 ] || set -- bad; set_mode "$@" ;;
    auto) run_auto ;;
    check)
      begin
      latest
      if newer "$version" "$current"; then
        save available "$version"
        save shown "available $version"
        say "Next $version is available (you have $current). Run 'next --update' to install it."
        say "What's new: $REPO/releases/tag/v$version"
      else
        up_to_date
      fi ;;
    install)
      begin
      take_lock || die "an update is already in progress. Try again in a minute."
      latest
      newer "$version" "$current" || { up_to_date; exit 0; }
      detect
      save shown "installed $version"
      install
      schedule "$DAY"
      say "Installed Next $version. Restart Next to use it."
      say "What's new: $REPO/releases/tag/v$version" ;;
    *) exit 2 ;;
  esac
}

main "$@"
exit $?
