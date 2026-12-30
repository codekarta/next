#!/bin/sh
# Installs the pinned Blood toolchains and, on Debian/Ubuntu, the Linux build dependencies.
# Usage: sh packaging/setup-build.sh
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)

die() { echo "setup-build: $*" >&2; exit 1; }
sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}
fetch() { # url sha dest
  curl -fsSL --retry 3 --connect-timeout 20 -o "$3" "$1"
  [ "$(sha256 "$3")" = "$2" ] || die "checksum mismatch for $1"
}

case "$(uname -sm)" in
  "Darwin arm64")
    platform=macos-arm64
    sha25=d480f13c805a11a829297fd5dcc9cb0cef71fbcbbacae87725dd3edaabdbe566
    sha26=d057a989731a975d68da322a5cee546b72dff5a0553ae9a7df0bf3cdbe2bf028 ;;
  "Linux x86_64")
    platform=linux-x86_64
    sha25=0c5e90877eda2a174500dbe02f37b35b0c5e771a7e60919b3eb42cb517fd7e84
    sha26=48d8559540831112ae35d5699db990eec5176566eee8e3ac29505fd34e62c1e6
    wgpu=x86_64
    wgpusha=95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a ;;
  "Linux aarch64")
    platform=linux-arm64
    sha25=68a0dd09f4386ee8a39c4120857e015fc94afa1830ca98341bb7a0fb294b2249
    sha26=5dfb7513c951b806aa32caf6c2bfedefd07e509571634624f5f27062ad219870
    wgpu=aarch64
    wgpusha=015fcdf1dbae82e614a783cc38017e5399ae0927a889fe9b69c9b664bc61b47a ;;
  *) die "no Blood toolchain for $(uname -sm)" ;;
esac

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

if [ "$(uname -s)" = Linux ]; then
  sudo=
  [ "$(id -u)" = 0 ] || sudo=sudo
  $sudo env DEBIAN_FRONTEND=noninteractive apt-get update -qq
  $sudo env DEBIAN_FRONTEND=noninteractive apt-get install -yqq --no-install-recommends \
    ca-certificates cmake make g++ curl git zsh unzip xz-utils binutils patchelf dpkg-dev \
    clang-20 lld-20 libclang-rt-20-dev libc6-dev \
    libwayland-dev libfreetype-dev libharfbuzz-dev libfontconfig-dev \
    libxkbcommon-dev libxcb1-dev libxcb-randr0-dev \
    mesa-vulkan-drivers libvulkan1 fonts-dejavu-core fontconfig nsis rpm >/dev/null
  mkdir -p "$root/.blood/cc"
  ln -sf /usr/bin/clang-20 "$root/.blood/cc/clang"
  ln -sf /usr/bin/clang-20 "$root/.blood/cc/cc"
  ln -sf /usr/bin/ld.lld-20 "$root/.blood/cc/ld.lld"
  ln -sf /usr/bin/lld-20 "$root/.blood/cc/lld"

  tag=v29.0.1.1
  dest=$root/.blood/wgpu
  if [ ! -f "$dest/lib/libwgpu_native.so" ]; then
    fetch "https://github.com/gfx-rs/wgpu-native/releases/download/$tag/wgpu-linux-$wgpu-release.zip" "$wgpusha" "$tmp/wgpu.zip"
    rm -rf "$dest"
    mkdir -p "$dest"
    unzip -q "$tmp/wgpu.zip" -d "$dest"
    for lic in LICENSE.MIT LICENSE.APACHE; do
      curl -fsSL --retry 3 --connect-timeout 20 -o "$dest/$lic" "https://raw.githubusercontent.com/gfx-rs/wgpu-native/$tag/$lic"
    done
  fi
fi

install_blood() { # version sha
  dir=$HOME/.blood/toolchains/v$1
  [ -x "$dir/blood" ] && return 0
  fetch "https://github.com/anomalyco/blood/releases/download/v$1/blood-$1-$platform.tar.gz" "$2" "$tmp/blood.tgz"
  rm -rf "$tmp/x"
  mkdir -p "$tmp/x" "$HOME/.blood/toolchains"
  tar -xzf "$tmp/blood.tgz" -C "$tmp/x"
  bin=$(find "$tmp/x" -maxdepth 3 -type f -name blood | head -n 1)
  [ -n "$bin" ] || die "blood missing from the $1 archive"
  rm -rf "$dir"
  mv "$(dirname "$bin")" "$dir"
}
install_blood 0.0.25 "$sha25"
install_blood 0.0.26 "$sha26"
if [ ! -e "$HOME/.blood/bin/blood" ]; then
  mkdir -p "$HOME/.blood/bin"
  ln -sfn toolchains/v0.0.26 "$HOME/.blood/default"
  ln -sf ../default/blood "$HOME/.blood/bin/blood"
  ln -sf ../default/blood-dev "$HOME/.blood/bin/blood-dev"
fi
