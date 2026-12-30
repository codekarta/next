#!/bin/sh
# Builds every binary a release ships. Run packaging/setup-build.sh first.
# Usage: sh packaging/build.sh <version>
set -eu
version=${1:?usage: build.sh <version>}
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
if [ -x .blood/cc/wgpu-clang ]; then
  BLOOD_CC=$root/.blood/cc/wgpu-clang ./scripts/build-tools
else
  ./scripts/build-tools
fi
sh packaging/build-llama.sh
./scripts/fetch-office2pdf
[ -x view/vendor/office2pdf/office2pdf ] || { echo "office2pdf is missing" >&2; exit 1; }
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
