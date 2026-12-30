#!/bin/sh
# Tests scripts/release against a local git remote, a fake `gh` and a fake local build.
set -eu

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; cat "$tmp/out" >&2 2>/dev/null || :; exit 1; }
eq() { [ "$1" = "$2" ] || fail "$3: got '$1', want '$2'"; }
has() { grep -qF -- "$1" "$2" || fail "missing '$1' in ${2##*/}"; }

mkdir "$tmp/bin" "$tmp/state"
printf '#!/bin/sh\necho "Darwin arm64"\n' > "$tmp/bin/uname"
printf '#!/bin/sh\n' > "$tmp/bin/caffeinate"
cat > "$tmp/bin/gh" <<'EOF'
#!/bin/sh
S=$STATE
arg() { want=$1; shift; while [ $# -gt 1 ]; do [ "$1" != "$want" ] || { echo "$2"; return; }; shift; done; }
tip() { git --git-dir="$ORIGIN" rev-parse "$1"; }
case "$1 $2" in
  "auth status") [ ! -f "$S/signed-out" ] ;;
  "repo view") echo o/r ;;
  "release view") [ -f "$S/rel-$3" ] && echo false ;;
  "run cancel") echo "cancel $3" >> "$S/log"; rm -f "$S"/runs-* ;;
  "pr list") cat "$S/open" 2>/dev/null || : ;;
  "pr create")
    n=$(( $(cat "$S/n" 2>/dev/null || echo 0) + 1 ))
    echo "$n" > "$S/n"; echo "$n" > "$S/open"; rm -f "$S/merged"
    arg --title "$@" > "$S/title"; cp "$(arg --body-file "$@")" "$S/body"
    echo "create $n" >> "$S/log"; echo "https://github.com/o/r/pull/$n" ;;
  "pr edit")
    arg --title "$@" > "$S/title"; cp "$(arg --body-file "$@")" "$S/body"
    echo "edit $3" >> "$S/log" ;;
  "pr view")
    case $7 in
      title) cat "$S/title" ;;
      headRefOid) tip main ;;
      state) echo OPEN ;;
      mergeCommit) cat "$S/merged" ;;
      *) exit 2 ;;
    esac ;;
  "pr merge")
    [ "$(arg --match-head-commit "$@")" = "$(tip main)" ] || exit 1
    if [ -f "$S/blocked" ]; then rm "$S/blocked"; echo blocked; exit 1; fi
    g="git --git-dir=$ORIGIN"
    m=$($g commit-tree "$(tip 'main^{tree}')" -p "$(tip release)" -p "$(tip main)" -m merge)
    $g update-ref refs/heads/release "$m"
    echo "$m" > "$S/merged"; rm "$S/open"
    echo "100 push queued none" > "$S/runs-$m" ;;
  api\ */pulls\?*)
    m=$(cat "$S/merged" 2>/dev/null) || exit 0
    case $6 in *"$m"*) cat "$S/n" ;; esac ;;
  api\ */pulls/*) case $4 in .body*) cat "$S/body" ;; *) cat "$S/title" ;; esac ;;
  api\ */check-runs*) echo success ;;
  api\ */workflows/*)
    sha=${2#*head_sha=}; cat "$S/runs-${sha%%&*}" 2>/dev/null || : ;;
  api\ */runs/*/jobs*)
    case $4 in \[*) cat "$S/busy" 2>/dev/null || echo 0 ;; *) echo "  publish: success" ;; esac ;;
  api\ */runs/*)
    id=${2##*/}
    if grep -qx "cancel $id" "$S/log"; then echo "completed cancelled"; exit 0; fi
    if [ -f "$S/run-fails" ]; then
      sed -i.bak "s/^$id .*/$id workflow_dispatch completed failure/" "$S"/runs-*
      rm "$S"/runs-*.bak; echo "completed failure"
    else
      v=$(sh .github/release.sh plan "$(cat "$S/merged")")
      git --git-dir="$ORIGIN" tag "v$v" "$(cat "$S/merged")"
      : > "$S/rel-v$v"; rm -f "$S"/runs-*
      echo "followed $id" >> "$S/log"; echo "completed success"
    fi ;;
  *) echo "unexpected gh $*" >&2; exit 2 ;;
esac
EOF
chmod +x "$tmp/bin/"*
PATH=$tmp/bin:$PATH STATE=$tmp/state ORIGIN=$tmp/origin.git
GITHUB_REPOSITORY=o/r RELEASE_POLL_DELAY=0 RELEASE_LOOKUP_DELAY=0
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export PATH STATE ORIGIN GITHUB_REPOSITORY RELEASE_POLL_DELAY RELEASE_LOOKUP_DELAY GIT_CONFIG_GLOBAL \
  GIT_CONFIG_NOSYSTEM GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL

git init -q --bare "$ORIGIN"
git init -q "$tmp/work"
cd "$tmp/work"
git checkout -q -b main
git remote add origin "$ORIGIN"
mkdir scripts .github packaging
cp "$here/scripts/release" scripts/
cp "$here/.github/release.sh" .github/
cat > packaging/local-mac.sh <<'EOF'
#!/bin/sh
[ "$1" = --yes ] || exit 1
echo build >> "$STATE/log"
[ ! -f "$STATE/build-fails" ] || exit 1
if [ -f "$STATE/raced" ]; then echo 1 > "$STATE/busy"; exit 1; fi
m=$(cat "$STATE/merged")
n=$(( $(cat "$STATE/r" 2>/dev/null || echo 200) + 1 )); echo "$n" > "$STATE/r"
{ echo "$n workflow_dispatch queued none"; sed 's/queued none/completed cancelled/' "$STATE/runs-$m"; } > "$STATE/x"
mv "$STATE/x" "$STATE/runs-$m"
EOF
printf 'Package {\n    version: "0.1.0"\n}\n' > package.blood
git add . && git commit -q -m first
git push -q origin main main:release

commit() { echo "$1" >> file; git add file; git commit -q -m "$1"; }
ok() { sh scripts/release "$@" < /dev/null > "$tmp/out" 2>&1 || fail "release $* failed"; }
no() { if sh scripts/release "$@" < /dev/null > "$tmp/out" 2>&1; then fail "release $* should fail"; fi; }

no --yes
has 'nothing new' "$tmp/out"

commit 'Add help'
git push -q origin main
touch stray; no --yes; has 'commit or remove' "$tmp/out"; rm stray
touch "$STATE/signed-out"; no --yes; has 'gh auth login' "$tmp/out"; rm "$STATE/signed-out"
no two words; has 'quotes' "$tmp/out"
no; has 'Cancelled' "$tmp/out"
[ ! -f "$STATE/log" ] || fail 'acted without confirmation'

touch "$STATE/blocked"
echo y | sh scripts/release > "$tmp/out" 2>&1 || fail 'confirmed release failed'
eq "$(cat "$STATE/title")" 'patch: Add help' title
has 'releases/tag/v0.1.1' "$tmp/out"
has 'followed 201' "$STATE/log"

ok --yes
has 'Nothing to release' "$tmp/out"

# Unpushed commits, a failed build, then a failed run, then success.
commit 'One'; commit 'Two'
touch "$STATE/build-fails"
no minor --yes
has 'resume' "$tmp/out"
eq "$(git rev-parse HEAD)" "$(git --git-dir="$ORIGIN" rev-parse main)" pushed
eq "$(cat "$STATE/title")" 'minor: Two and 1 more change' 'combined title'
has '<!-- release-notes -->' "$STATE/body"
rm "$STATE/build-fails"
touch "$STATE/run-fails"
no --yes
has 'Resuming' "$tmp/out"
has "'failure'" "$tmp/out"
rm "$STATE/run-fails"
ok --yes
has 'followed 203' "$STATE/log"
has 'v0.2.0' "$tmp/out"
eq "$(grep -c create "$STATE/log")" 2 'resuming opened no pull request'

# An open pull request keeps its title unless told otherwise.
commit 'Three'
git push -q origin main
gh pr create --title 'major: Kept' --body-file /dev/null >/dev/null
no; has 'Next 1.0.0' "$tmp/out"
touch "$STATE/raced"
ok patch 'Custom notes' --yes
eq "$(cat "$STATE/title")" 'patch: Custom notes' 'edited title'
has 'GitHub already built' "$tmp/out"
has 'followed 100' "$STATE/log"
has 'v0.2.1' "$tmp/out"

# A fix committed after a failed build replaces the unfinished release.
rm "$STATE/raced" "$STATE/busy"
commit 'Four'
touch "$STATE/build-fails"
no --yes
rm "$STATE/build-fails"
commit 'Fix four'
ok --yes
has 'cancel 100' "$STATE/log"
has '- Four' "$STATE/body"
has 'v0.2.2' "$tmp/out"

echo 'release command tests passed'
