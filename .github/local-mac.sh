#!/bin/sh
# Hands a locally built macOS installer to the release workflow.
# The installer waits in a draft release named local-mac-<sha>.
#
#   local-mac.sh fetch <sha> <version> <dir>  download and verify the installer
#   local-mac.sh linux-run <sha>              print an earlier run with Linux installers, if any
#   local-mac.sh clean <sha>                  delete the draft
set -eu
repo=${GITHUB_REPOSITORY:?}

die() { printf '::error::%s\n' "$*" >&2; exit 1; }

cmd=${1:-}
sha=${2:-}
printf '%s\n' "$sha" | grep -Eq '^[0-9a-f]{40}$' || die "Invalid commit '$sha'"
draft=local-mac-$sha

case $cmd in
  fetch)
    version=${3:?version}
    dir=${4:?dir}
    dmg=next-terminal-$version-macos-arm64.dmg
    [ "$(gh release view "$draft" --repo "$repo" --json isDraft --jq .isDraft 2>/dev/null)" = true ] \
      || die "No local macOS build found for $sha. Run 'sh packaging/local-mac.sh' on a Mac."
    mkdir -p "$dir"
    sums=$(mktemp -d)
    trap 'rm -rf "$sums"' EXIT
    gh release download "$draft" --repo "$repo" --pattern "$dmg" --dir "$dir" || die "$dmg is missing from $draft"
    gh release download "$draft" --repo "$repo" --pattern "$dmg.sha256" --dir "$sums"
    want=$(cut -d' ' -f1 "$sums/$dmg.sha256")
    if command -v sha256sum >/dev/null 2>&1; then got=$(sha256sum "$dir/$dmg"); else got=$(shasum -a 256 "$dir/$dmg"); fi
    [ -n "$want" ] && [ "$want" = "${got%% *}" ] || die "Checksum mismatch for $dmg"
    ;;
  linux-run)
    runs=$(gh api "repos/$repo/actions/workflows/release.yml/runs?head_sha=$sha&branch=release&per_page=20" \
      --jq '.workflow_runs[] | select(.event == "push" or .event == "workflow_dispatch") | .id')
    for run in $runs; do
      [ "$run" != "${GITHUB_RUN_ID:-}" ] || continue
      found=$(gh api "repos/$repo/actions/runs/$run/artifacts?name=installers-linux" \
        --jq '[.artifacts[] | select(.expired | not)] | length')
      found_arm=$(gh api "repos/$repo/actions/runs/$run/artifacts?name=installers-linux-arm64" \
        --jq '[.artifacts[] | select(.expired | not)] | length')
      if [ "$found" != 0 ] && [ "$found_arm" != 0 ]; then
        echo "$run"
        exit 0
      fi
    done
    ;;
  clean)
    gh release delete "$draft" --repo "$repo" --yes
    ;;
  *) die "usage: local-mac.sh fetch|linux-run|clean <sha> ..." ;;
esac
