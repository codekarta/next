#!/bin/sh
# Builds every binary a release ships. Run packaging/setup-build.sh first.
# Usage: sh packaging/build.sh <version>
#        sh packaging/build.sh --prebuilt-only
#
# The pinned Blood tools and llama-server are reused from .blood/prebuilt when
# present and saved back there, so CI can cache that folder between runs.
set -eu
version=${1:?usage: build.sh <version> | --prebuilt-only}
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
PATH=$HOME/.blood/bin:$PATH
NEXT_VERSION=$version
export PATH NEXT_VERSION

if [ "$(uname -s)" = Linux ]; then
  PATH=$root/.blood/cc:$PATH
  # The window needs wgpu-native, which is bundled beside the binary.
  cat > .blood/cc/wgpu-clang <<EOF
#!/bin/sh
exec /usr/bin/clang-20 -Wno-unused-command-line-argument -DUI_LINUX_HAS_WGPU=1 -I"$root/.blood/wgpu/include" -L"$root/.blood/wgpu/lib" "\$@"
EOF
  chmod +x .blood/cc/wgpu-clang
else
  MACOSX_DEPLOYMENT_TARGET=15.0
  export MACOSX_DEPLOYMENT_TARGET
fi

mkdir -p .blood/bin
rm -f .blood/bin/next
prebuilt=.blood/prebuilt
if [ -d "$prebuilt/bin" ]; then
  echo "Reusing prebuilt tools from $prebuilt"
  cp -R "$prebuilt/." .blood/
fi

# llama.cpp does not depend on the Blood tools, so build both at once.
sh packaging/build-llama.sh > .blood/llama.log 2>&1 &
llama=$!
stop_tree() {
  for child in $(pgrep -P "$1" 2>/dev/null || true); do stop_tree "$child"; done
  kill "$1" 2>/dev/null || true
}
trap '[ -z "$llama" ] || stop_tree "$llama"' EXIT

if [ "$version" = --prebuilt-only ]; then
  NEXT_SKIP_WINDOW=1
  export NEXT_SKIP_WINDOW
fi
if [ -x .blood/cc/wgpu-clang ]; then
  BLOOD_CC=$root/.blood/cc/wgpu-clang ./scripts/build-tools
else
  ./scripts/build-tools
fi

status=0
wait "$llama" || status=$?
llama=
if [ "$status" != 0 ]; then
  cat .blood/llama.log >&2
  echo "Building llama-server failed" >&2
  exit "$status"
fi
tail -n 1 .blood/llama.log

if [ ! -d "$prebuilt/bin" ]; then
  rm -rf "$prebuilt"
  mkdir -p "$prebuilt/bin"
  for f in .blood/bin/*; do
    case ${f##*/} in
      next|next-llama|patch-*|files|view|cats|git-icon|*.so) ;;
      *) cp "$f" "$prebuilt/bin/" ;;
    esac
  done
  cp -R .blood/LICENSE-llama .blood/llama-licenses "$prebuilt/"
fi
[ "$version" != --prebuilt-only ] || exit 0

./scripts/fetch-office2pdf
[ -x view/vendor/office2pdf/office2pdf ] || { echo "office2pdf is missing" >&2; exit 1; }
./scripts/fetch-blood-browser || echo "Could not fetch blood-browser; HTML files will open as text." >&2
blood build -o .blood/names
(cd files && blood build -o ../.blood/bin/files)
(cd view && blood build view.main -o ../.blood/bin/view \
  && blood build view.cats.main -o ../.blood/bin/cats \
  && blood build view.icon.main -o ../.blood/bin/git-icon)

if [ "$(uname -s)" = Linux ]; then
  cp .blood/wgpu/lib/libwgpu_native.so .blood/bin/
  patchelf --set-rpath '$ORIGIN' .blood/bin/next
  ldd .blood/bin/next > .blood/ldd.txt
  cat .blood/ldd.txt
  if grep 'not found' .blood/ldd.txt; then exit 1; fi
  for lib in libwgpu_native libwayland-client libxcb libharfbuzz; do
    grep -q "$lib" .blood/ldd.txt || { echo "next was built without $lib" >&2; exit 1; }
  done
fi
