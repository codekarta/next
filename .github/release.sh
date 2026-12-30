#!/bin/sh
# Release versioning for merges into the `release` branch.
#
#   release.sh check <title>          validate "<major|minor|patch>: <description>"
#   release.sh next <kind> <version>  print the bumped version
#   release.sh preview <kind>         print the version a new <kind> release would get
#   release.sh plan <sha>             print the version the merge at <sha> will get
#   release.sh publish <sha> [dir]    tag and release the merge at <sha>, attaching files in dir
set -eu
LC_ALL=C
export LC_ALL

BRANCH=release

die() {
  printf '::error::%s\n' "$*" >&2
  exit 1
}

trim() {
  s=$1
  s=${s#"${s%%[![:space:]]*}"}
  s=${s%"${s##*[![:space:]]}"}
  printf '%s' "$s"
}

# Sets KIND and DESCRIPTION from a pull request title.
parse_title() {
  title=$(trim "$1")
  usage='Start the pull request title with "major:", "minor:" or "patch:" followed by a description, for example "minor: add split panes".'
  case $title in
    *:*) ;;
    *) die "$usage" ;;
  esac
  KIND=$(printf '%s' "${title%%:*}" | tr '[:upper:]' '[:lower:]')
  case $KIND in
    major|minor|patch) ;;
    *) die "$usage" ;;
  esac
  DESCRIPTION=$(trim "${title#*:}")
  [ -n "$DESCRIPTION" ] || die "Add a description after \"$KIND:\" in the pull request title."
}

valid_version() {
  n='(0|[1-9][0-9]{0,8})'
  [ "$(printf '%s\n' "$1" | wc -l)" -eq 1 ] && printf '%s\n' "$1" | grep -Eq "^$n\\.$n\\.$n\$"
}

next_version() {
  valid_version "$2" || die "Invalid version \"$2\"; expected MAJOR.MINOR.PATCH."
  major=${2%%.*}
  rest=${2#*.}
  minor=${rest%%.*}
  patch=${rest#*.}
  case $1 in
    major) printf '%s.0.0\n' $((major + 1)) ;;
    minor) printf '%s.%s.0\n' "$major" $((minor + 1)) ;;
    patch) printf '%s.%s.%s\n' "$major" "$minor" $((patch + 1)) ;;
    *) die "Unknown release type \"$1\"." ;;
  esac
}

base_version() {
  v=$(sed -n 's/^[[:space:]]*version:[[:space:]]*"\([^"]*\)".*/\1/p' package.blood | head -n 1)
  valid_version "$v" || die "No valid version found in package.blood."
  printf '%s\n' "$v"
}

# Prints "<version> <commit>" for every vX.Y.Z tag on origin, oldest version first.
remote_versions() {
  refs=$(git ls-remote --tags origin 'refs/tags/v*') || die "Could not list tags on origin."
  printf '%s\n' "$refs" | awk '
    {
      n = "(0|[1-9][0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?[0-9]?)"
      ref = $2
      peeled = sub(/\^\{\}$/, "", ref)
      sub(/^refs\/tags\//, "", ref)
      if (ref !~ ("^v" n "\\." n "\\." n "$")) next
      v = substr(ref, 2)
      # For annotated tags the peeled line names the commit.
      if (peeled || !(v in commit)) commit[v] = $1
    }
    END { for (v in commit) print v, commit[v] }
  ' | sort -t . -k 1,1n -k 2,2n -k 3,3n
}

find_pr() {
  tries=${RELEASE_LOOKUP_TRIES:-6}
  i=0
  while [ "$i" -lt "$tries" ]; do
    [ "$i" -eq 0 ] || sleep "${RELEASE_LOOKUP_DELAY:-5}"
    # This API version is known to include merge_commit_sha.
    pr=$(gh api "repos/$GITHUB_REPOSITORY/pulls?state=closed&base=$BRANCH&sort=updated&direction=desc&per_page=100" \
      -H 'X-GitHub-Api-Version: 2022-11-28' --jq ".[] | select(.merged_at != null and .merge_commit_sha == \"$1\") | .number") \
      || die "Could not list pull requests for $BRANCH."
    if [ -n "$pr" ]; then
      printf '%s\n' "$pr" | head -n 1
      return 0
    fi
    i=$((i + 1))
  done
  die "No merged pull request found for $1 on $BRANCH. Merge through a pull request to create a release."
}

# Sets pr, KIND, DESCRIPTION, existing, current and next for the merge at $1.
resolve() {
  : "${GITHUB_REPOSITORY:?}"
  pr=$(find_pr "$1") || exit 1
  pr_title=$(gh api "repos/$GITHUB_REPOSITORY/pulls/$pr" --jq .title) || die "Could not read pull request #$pr."
  parse_title "$pr_title"
  versions=$(remote_versions) || exit 1
  existing=$(printf '%s\n' "$versions" | awk -v sha="$1" '$2 == sha { v = $1 } END { print v }')
  current=
  if [ -n "$existing" ]; then
    # A rerun after the tag was pushed reuses that tag.
    next=$existing
    return 0
  fi
  current=$(printf '%s\n' "$versions" | awk 'NF { v = $1 } END { print v }')
  if [ -z "$current" ]; then
    current=$(base_version) || exit 1
  fi
  next=$(next_version "$KIND" "$current") || exit 1
}

publish() {
  sha=$1
  assets=${2:-}
  resolve "$sha"
  if [ -n "${EXPECTED_VERSION:-}" ] && [ "$EXPECTED_VERSION" != "$next" ]; then
    die "Built $EXPECTED_VERSION but the next version is now $next. Rerun all jobs."
  fi
  if [ -n "$assets" ]; then
    set -- "$assets"/*
    [ -f "$1" ] || die "No release files in $assets."
  else
    set --
  fi
  tag=v$next
  if [ -n "$existing" ]; then
    printf '%s is already tagged %s\n' "$sha" "$tag"
  else
    # Push the tag with git: creating it through the releases API can be refused
    # when workflow files differ from the default branch.
    git push origin "$sha:refs/tags/$tag"
    printf '%s release from #%s: %s -> %s\n' "$KIND" "$pr" "$current" "$next"
  fi

  if gh release view "$tag" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
    printf 'Release %s already exists\n' "$tag"
    return 0
  fi
  # scripts/release can leave fuller notes between these markers in the pull request body.
  body=$(gh api "repos/$GITHUB_REPOSITORY/pulls/$pr" --jq '.body // ""') || die "Could not read pull request #$pr."
  listed=$(printf '%s\n' "$body" | tr -d '\r' | awk '
    $0 == "<!-- release-notes -->" { on = 1; next }
    $0 == "<!-- /release-notes -->" { exit }
    on { print }')
  notes=$(mktemp)
  trap 'rm -f "$notes"' EXIT
  printf '%s\n\n%s release from #%s.\n' "${listed:-$DESCRIPTION}" "$KIND" "$pr" > "$notes"
  gh release create "$tag" --repo "$GITHUB_REPOSITORY" --verify-tag --title "$tag" --notes-file "$notes" "$@"
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    printf 'Released **%s** (%s) from #%s.\n' "$tag" "$KIND" "$pr" >> "$GITHUB_STEP_SUMMARY"
  fi
}

case ${1:-} in
  check)
    parse_title "${2:-}"
    printf 'Release type: %s\n' "$KIND"
    ;;
  next) next_version "${2:-}" "${3:-}" ;;
  preview)
    versions=$(remote_versions) || exit 1
    current=$(printf '%s\n' "$versions" | awk 'NF { v = $1 } END { print v }')
    [ -n "$current" ] || current=$(base_version) || exit 1
    next_version "${2:-}" "$current"
    ;;
  plan)
    resolve "${2:?commit sha required}"
    printf '%s\n' "$next"
    ;;
  publish) publish "${2:?commit sha required}" "${3:-}" ;;
  *) die "usage: release.sh check <title> | next <kind> <version> | publish <sha>" ;;
esac
