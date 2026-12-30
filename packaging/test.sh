#!/bin/sh
# Runs the project's test suite. Needs the binaries from packaging/build.sh.
# Usage: sh packaging/test.sh
set -eu
cd "$(dirname "$0")/.."
PATH=$HOME/.blood/bin:$PATH
export PATH

step() { echo "== $*"; }

step "release versioning"
{ sh .github/release_test.sh && sh .github/release_command_test.sh; } > .blood/release-test.log 2>&1 \
  || { cat .blood/release-test.log >&2; exit 1; }

for pkg in . patch files view; do
  step "blood check and test in $pkg"
  (cd "$pkg" && blood check && blood test)
done

for t in smoke startup_test background_test update_test; do
  step "tests/$t.zsh"
  zsh "tests/$t.zsh"
done
