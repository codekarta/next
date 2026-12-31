#!/bin/sh
# Builds the macOS installer on this Mac and hands it to the release workflow,
# for when GitHub has no macOS runner available.
# Usage: sh packaging/local-mac.sh [--yes]
set -eu

yes=0
case ${1:-} in
  --yes|-y) yes=1 ;;
  '') ;;
  *) echo "usage: sh packaging/local-mac.sh [--yes]" >&2; exit 2 ;;
esac

die() { echo "local-mac: $*" >&2; exit 1; }
say() { echo "== $*"; }

[ "$(uname -sm)" = "Darwin arm64" ] || die "run this on an Apple Silicon Mac"
command -v gh >/dev/null 2>&1 || die "install the GitHub CLI first: brew install gh"
gh auth status >/dev/null 2>&1 || die "sign in to GitHub first: gh auth login"

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
GITHUB_REPOSITORY=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
export GITHUB_REPOSITORY
repo=$GITHUB_REPOSITORY

head_of_release() { git ls-remote origin refs/heads/release | cut -f1; }
git fetch -q origin refs/heads/release
sha=$(git rev-parse FETCH_HEAD)
git cat-file -e "$sha:.github/local-mac.sh" 2>/dev/null \
  || die "the release branch does not support local builds yet. Merge this change into release first."

version=$(sh .github/release.sh plan "$sha")
dmg=next-terminal-$version-macos-arm64.dmg
draft=local-mac-$sha

runs() {
  gh api "repos/$repo/actions/workflows/release.yml/runs?head_sha=$sha&branch=release&per_page=20" \
    --jq '.workflow_runs[] | select((.event == "push" or .event == "workflow_dispatch") and .status != "completed") | .id'
}

# Stops if GitHub is about to publish, or already has.
check_open() {
  [ "$(head_of_release)" = "$sha" ] || die "the release branch moved. Run this again."
  if gh release view "v$version" --repo "$repo" >/dev/null 2>&1; then
    die "v$version is already released"
  fi
  active=$(runs)
  for run in $active; do
    busy=$(gh api "repos/$repo/actions/runs/$run/jobs?per_page=100" \
      --jq '[.jobs[] | select(((.name | endswith("build-macos")) and .conclusion == "success") or (.name == "publish" and .status != "queued" and .conclusion != "skipped"))] | length')
    [ "$busy" = 0 ] || die "GitHub already built the macOS installer. See https://github.com/$repo/actions/runs/$run"
  done
}
check_open

echo "This builds Next $version for macOS from commit $(git rev-parse --short "$sha"),"
echo "stops the waiting GitHub run, and publishes the release with your build."
if [ "$yes" = 0 ]; then
  printf 'Continue? [y/N] '
  read -r answer || answer=
  case $answer in y|Y|yes) ;; *) echo "Cancelled."; exit 1 ;; esac
fi

build_and_upload() {
# Build from a clean copy so local edits and stray files are never shipped.
base=${XDG_CACHE_HOME:-$HOME/.cache}/next-release
src=$base/src
out=$base/dist
mkdir -p "$base"
[ -d "$src/.git" ] || git init -q "$src"
git -C "$src" fetch -q "$root" "$sha" 2>/dev/null || git -C "$src" fetch -q "$(git remote get-url origin)" refs/heads/release
git -C "$src" -c advice.detachedHead=false checkout -q --force --detach "$sha"
git -C "$src" clean -qfdx -e /.blood/ -e /view/vendor/pdfium/ -e /view/vendor/office2pdf/ -e /view/vendor/blood-browser/

key=$(sh "$src/packaging/prebuilt-key.sh" local-mac)
if [ "$(cat "$src/.blood/prebuilt.key" 2>/dev/null)" != "$key" ]; then
  rm -rf "$src/.blood/prebuilt" "$src/.blood/LICENSE-llama" "$src/.blood/llama-licenses"
fi
rm -rf "$src/.blood/bin" "$out"
mkdir -p "$src/.blood/bin" "$out"

# Borrow the pinned tools this checkout already built when their source matches.
pin() { grep -o '[0-9a-f]\{40\}' "$1/scripts/build-tools" | head -n 1; }
if [ ! -d "$src/.blood/prebuilt/bin" ] && [ -n "$(pin "$src")" ] && [ "$(pin "$src")" = "$(pin "$root")" ]; then
  for tool in $(sed -n 's/^for app in \(.*\); do$/\1/p' "$src/scripts/build-tools"); do
    if [ "$tool" != bterm ] && [ -x "$root/.blood/bin/$tool" ]; then cp "$root/.blood/bin/$tool" "$src/.blood/bin/"; fi
  done
  if cmp -s "$root/packaging/build-llama.sh" "$src/packaging/build-llama.sh" \
      && [ -x "$root/.blood/bin/next-llama-server" ] && [ -f "$root/.blood/LICENSE-llama" ] && [ -d "$root/.blood/llama-licenses" ]; then
    cp "$root/.blood/bin/next-llama-server" "$src/.blood/bin/"
    cp -R "$root/.blood/LICENSE-llama" "$root/.blood/llama-licenses" "$src/.blood/"
  fi
fi

# Start from unpatched Blood source, as CI does.
if [ -d "$src/.blood/source/.git" ]; then
  if [ "$(git -C "$src/.blood/source" rev-parse HEAD)" = "$(pin "$src")" ]; then
    git -C "$src/.blood/source" reset -q --hard
    git -C "$src/.blood/source" clean -qfd
  else
    rm -rf "$src/.blood/source"
  fi
fi

say "Building $version in $src"
cd "$src"
sh packaging/setup-build.sh
sh packaging/build.sh "$version"
echo "$key" > .blood/prebuilt.key
say "Running tests"
sh packaging/test.sh
.blood/bin/next --demo --screenshot "$base/demo.png"
say "Packaging"
sh packaging/package.sh "$version" "$out"
(cd "$out" && shasum -a 256 "$dmg" > "$dmg.sha256")
cd "$root"

check_open
say "Uploading $dmg"
gh release delete "$draft" --repo "$repo" --yes >/dev/null 2>&1 || true
gh release create "$draft" "$out/$dmg" "$out/$dmg.sha256" --repo "$repo" --draft --target "$sha" \
  --title "Local macOS build for $version" --notes "Temporary upload from packaging/local-mac.sh."
}

# An earlier attempt may have uploaded the installer and then stopped.
# The release workflow checks the checksum before using it.
uploaded=$(gh release view "$draft" --repo "$repo" --json isDraft,assets \
  --jq 'select(.isDraft) | .assets[].name' 2>/dev/null || true)
if printf '%s\n' "$uploaded" | grep -qxF "$dmg" && printf '%s\n' "$uploaded" | grep -qxF "$dmg.sha256"; then
  say "Reusing the $dmg uploaded earlier"
else
  build_and_upload
fi

check_open
for run in $active; do
  say "Stopping GitHub run $run"
  gh run cancel "$run" --repo "$repo" || true
  i=0
  while [ "$(gh run view "$run" --repo "$repo" --json status --jq .status)" != completed ]; do
    i=$((i + 1))
    [ "$i" != 12 ] || gh run cancel "$run" --repo "$repo" --force || true
    [ "$i" -lt 60 ] || die "run $run did not stop"
    sleep 5
  done
done

say "Starting the release"
gh workflow run release.yml --repo "$repo" --ref release -f "sha=$sha"
echo "Follow it at https://github.com/$repo/actions/workflows/release.yml"
