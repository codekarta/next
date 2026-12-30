#!/bin/sh
# Tests .github/release.sh against a local git remote and a fake `gh`.
set -eu

script=$(cd "$(dirname "$0")" && pwd)/release.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
unset GITHUB_STEP_SUMMARY

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
eq() { [ "$1" = "$2" ] || fail "$3: got '$1', want '$2'"; }
run() { sh "$script" "$@"; }

for t in 'major: new engine' 'Minor: add panes' '  PATCH:fix crash' 'patch: fix: crash'; do
  run check "$t" >/dev/null || fail "rejected '$t'"
done
for t in '' 'add panes' 'major' 'major:' 'minor:   ' 'fix: crash' 'a major: thing' 'major minor: x' '[major] x'; do
  if run check "$t" >/dev/null 2>&1; then fail "accepted '$t'"; fi
done

eq "$(run next major 1.2.3)" 2.0.0 major
eq "$(run next minor 1.2.3)" 1.3.0 minor
eq "$(run next patch 1.2.9)" 1.2.10 patch
for v in '' 1.2 01.2.3 1.2.3-rc1 v1.2.3; do
  if run next patch "$v" >/dev/null 2>&1; then fail "accepted version '$v'"; fi
done

mkdir "$tmp/bin" "$tmp/state"
cat > "$tmp/bin/gh" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "api repos/o/r/pulls?"*)
    [ -n "$(cat "$STATE/pr")" ] || exit 0
    case $6 in *"$(cat "$STATE/sha")"*) cat "$STATE/pr" ;; esac ;;
  api\ repos/o/r/pulls/*)
    case $4 in .body*) cat "$STATE/body" 2>/dev/null || : ;; *) cat "$STATE/title" ;; esac ;;
  "release view") [ -f "$STATE/rel-$3" ] ;;
  "release create")
    [ ! -f "$STATE/break" ] || exit 1
    git ls-remote --exit-code --tags origin "refs/tags/$3" >/dev/null || exit 1
    tag=$3
    while [ $# -gt 0 ]; do
      if [ "$1" = --notes-file ]; then cp "$2" "$STATE/rel-$tag"; shift 2; break; fi
      shift
    done
    printf '%s\n' "$@" > "$STATE/assets-$tag" ;;
  *) echo "unexpected gh $*" >&2; exit 2 ;;
esac
EOF
chmod +x "$tmp/bin/gh"
PATH=$tmp/bin:$PATH
STATE=$tmp/state
GITHUB_REPOSITORY=o/r
RELEASE_LOOKUP_TRIES=2
RELEASE_LOOKUP_DELAY=0
GIT_CONFIG_GLOBAL=/dev/null
GIT_CONFIG_NOSYSTEM=1
GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export PATH STATE GITHUB_REPOSITORY RELEASE_LOOKUP_TRIES RELEASE_LOOKUP_DELAY GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM \
  GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL

git init -q --bare "$tmp/origin.git"
git init -q "$tmp/work"
cd "$tmp/work"
git remote add origin "$tmp/origin.git"
printf 'Package {\n    name: "terminal"\n    version: "0.1.0"\n}\n' > package.blood

n=0
merge() {
  n=$((n + 1))
  git commit -q --allow-empty -m "merge $n"
  sha=$(git rev-parse HEAD)
  printf '%s\n' "$n" > "$STATE/pr"
  printf '%s\n' "$sha" > "$STATE/sha"
  printf '%s\n' "$1" > "$STATE/title"
}
tags() { git ls-remote --tags --refs origin | sed 's|.*refs/tags/||' | tr '\n' ' '; }

eq "$(run preview minor)" 0.2.0 'preview before any tag'

merge 'minor: add $(touch pwned) panes'
run publish "$sha" >/dev/null
eq "$(tags)" 'v0.2.0 ' 'first release'
eq "$(head -n 1 "$STATE/rel-v0.2.0")" 'add $(touch pwned) panes' notes
[ ! -e pwned ] || fail 'title was executed'

run publish "$sha" >/dev/null
eq "$(tags)" 'v0.2.0 ' 'rerun'

merge 'no type'
if run publish "$sha" >/dev/null 2>&1; then fail 'published without a type'; fi
: > "$STATE/pr"
if run publish "$sha" >/dev/null 2>&1; then fail 'published without a pull request'; fi
eq "$(tags)" 'v0.2.0 ' 'rejected merges'

# Annotated and unrelated tags, and numeric ordering.
git tag -a v0.10.0 -m manual
git tag v9.0.0-rc1
git tag vendor
git push -q origin --tags
merge 'patch: fix'
touch "$STATE/break"
if run publish "$sha" >/dev/null 2>&1; then fail 'expected release failure'; fi
rm "$STATE/break"
run publish "$sha" >/dev/null
[ -f "$STATE/rel-v0.10.1" ] || fail 'retry did not reuse the tag'
[ ! -f "$STATE/rel-v0.10.2" ] || fail 'retry bumped twice'

eq "$(run preview major)" 1.0.0 preview
merge 'Major: rewrite'
eq "$(run plan "$sha")" 1.0.0 plan
printf 'intro\r\n<!-- release-notes -->\r\n- one\r\n- two\r\n<!-- /release-notes -->\r\nend\r\n' > "$STATE/body"
mkdir "$tmp/dist"
if run publish "$sha" "$tmp/dist" >/dev/null 2>&1; then fail 'published without files'; fi
touch "$tmp/dist/app.dmg"
if EXPECTED_VERSION=2.0.0 run publish "$sha" "$tmp/dist" >/dev/null 2>&1; then fail 'published a stale build'; fi
EXPECTED_VERSION=1.0.0 run publish "$sha" "$tmp/dist" >/dev/null
eq "$(cat "$STATE/assets-v1.0.0")" "$tmp/dist/app.dmg" assets
[ -f "$STATE/rel-v1.0.0" ] || fail 'major release missing'
eq "$(cat "$STATE/rel-v1.0.0")" "$(printf '%s' '- one' && printf '\n- two\n\nmajor release from #4.')" 'notes from the body'

# Local macOS builds.
local_mac() { sh "$(dirname "$script")/local-mac.sh" "$@"; }
cat > "$tmp/bin/gh" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "release view") [ -d "$STATE/draft" ] && echo true ;;
  "release download") cp "$STATE/draft/$7" "$9/" ;;
  "release delete") rm -r "$STATE/draft" ;;
  api\ */workflows/*) printf '30\n20\n10\n' ;;
  api\ */runs/10/*|api\ */runs/30/*) echo 1 ;;
  api\ */runs/20/*) echo 0 ;;
  *) echo "unexpected gh $*" >&2; exit 2 ;;
esac
EOF
dmg=next-terminal-1.0.0-macos-arm64.dmg
if local_mac fetch "$sha" 1.0.0 "$tmp/l0" 2>/dev/null; then fail 'fetched a missing build'; fi
mkdir "$STATE/draft"
echo image > "$STATE/draft/$dmg"
echo "0000  $dmg" > "$STATE/draft/$dmg.sha256"
if local_mac fetch "$sha" 1.0.0 "$tmp/l1" 2>/dev/null; then fail 'accepted a bad checksum'; fi
(cd "$STATE/draft" && { sha256sum "$dmg" 2>/dev/null || shasum -a 256 "$dmg"; } > "$dmg.sha256")
local_mac fetch "$sha" 1.0.0 "$tmp/l2"
eq "$(ls "$tmp/l2")" "$dmg" 'local build files'
eq "$(GITHUB_RUN_ID=30 local_mac linux-run "$sha")" 10 'reused Linux run'
local_mac clean "$sha"
[ ! -d "$STATE/draft" ] || fail 'draft left behind'

echo 'release tests passed'
