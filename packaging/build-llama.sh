#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if [ -x .blood/bin/next-llama-server ] && [ -f .blood/LICENSE-llama ] && [ -d .blood/llama-licenses ]; then
  echo "Reusing the built llama-server"
  exit 0
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fsSL --retry 3 https://codeload.github.com/ggml-org/llama.cpp/tar.gz/refs/tags/b8157 -o "$work/src.tgz"
# Checked without bhash so this can run while the Blood tools build.
if command -v sha256sum >/dev/null 2>&1; then digest=$(sha256sum "$work/src.tgz")
else digest=$(shasum -a 256 "$work/src.tgz"); fi
[ "${digest%% *}" = 8c2f4a63a8f229027d972cea28196e79b7023edfc810aaec55292386bd7005dc ] || exit 1
tar -xf "$work/src.tgz" -C "$work"
src=$work/llama.cpp-b8157
cmake -S "$src" -B "$work/build" -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DGGML_OPENMP=OFF \
  -DGGML_METAL_EMBED_LIBRARY=ON -DLLAMA_OPENSSL=OFF -DLLAMA_CURL=OFF \
  -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_SERVER=ON -DLLAMA_BUILD_WEBUI=OFF
jobs=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)
cmake --build "$work/build" --target llama-server -j "$jobs"
mkdir -p .blood/bin
cp "$src/LICENSE" .blood/LICENSE-llama
mkdir -p .blood/llama-licenses
cp "$src"/licenses/LICENSE* .blood/llama-licenses/
cp "$work/build/bin/llama-server" .blood/bin/next-llama-server
