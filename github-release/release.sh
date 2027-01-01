#!/usr/bin/env bash
# Publishes a version with its files. Reads VERSION, IS_PRERELEASE, FILES, GITHUB_SHA, and GH_TOKEN and GH_REPO for gh.
set -euo pipefail

: "${VERSION:?}" "${IS_PRERELEASE:?}" "${FILES:?}" "${GITHUB_SHA:?}" "${GH_REPO:?}"
refuse() { echo "::error::$1"; exit 1; }

[[ $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] || refuse "'$VERSION' is not a version."
case "$IS_PRERELEASE" in
  true) kind=--prerelease ;;
  false) kind=--latest ;;
  *) refuse "is_prerelease is '$IS_PRERELEASE' and not true or false." ;;
esac

files=()
while IFS= read -r pattern; do
  [ -n "$pattern" ] || continue
  mapfile -t found < <(compgen -G "$pattern" || true)
  [ ${#found[@]} -gt 0 ] || refuse "No file matches '$pattern'."
  files+=("${found[@]}")
done <<< "$FILES"

# gh would silently use a tag that is already there, also on another commit.
tags=$(gh api "repos/$GH_REPO/git/matching-refs/tags/v$VERSION" --jq '.[].ref')
if grep -qxF "refs/tags/v$VERSION" <<< "$tags"; then refuse "The tag v$VERSION is already there."; fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for file in "${files[@]}"; do
  (cd "$(dirname "$file")" && sha256sum -- "$(basename "$file")")
done > "$work/SHA256SUMS"
cat "$work/SHA256SUMS"
gh release create "v$VERSION" "$kind" --target "$GITHUB_SHA" --title "$VERSION" --generate-notes "${files[@]}" "$work/SHA256SUMS"
