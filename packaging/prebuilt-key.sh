#!/bin/sh
# Prints the CI cache key for the prebuilt tools that packaging/build.sh saves.
# Usage: sh packaging/prebuilt-key.sh <runner>
set -eu
runner=${1:?usage: prebuilt-key.sh <runner>}
cd "$(dirname "$0")/.."
sum=$(cat packaging/setup-build.sh packaging/build.sh packaging/build-llama.sh scripts/build-tools | git hash-object --stdin)
echo "prebuilt-$runner-$sum"
