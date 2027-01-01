#!/usr/bin/env bash
# Decides whether a run publishes, and computes its version. The README has the rules.
# Reads PROFILE, RELEASE_ON, EVENT, REF and, for pushes, COMMIT_MSG. Appends publish, is_prerelease and version to $GITHUB_OUTPUT.
set -euo pipefail

: "${PROFILE:?}" "${RELEASE_ON:?}" "${EVENT:?}" "${REF:?}" "${GITHUB_OUTPUT:?}"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
gitversion_version=7.0.2
publish=false is_prerelease=false version=

refuse() { echo "::error::$1"; exit 1; }

# Run by hand on master: one step from the last release, however many merges there were since. Anywhere else it is a preview.
by_hand() {
  local last merges major minor patch
  last=$(git tag --merged HEAD | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -1 || true)
  merges=$(git log --first-parent --merges --format=%s "${last:+$last..}HEAD")
  if [ "$EVENT:$REF" = workflow_dispatch:refs/heads/master ]; then
    [ -n "$merges" ] || refuse "Nothing was merged since ${last:-the start}."
    publish=true
  else
    is_prerelease=true
  fi
  if [ -z "$last" ]; then
    version=0.1.0
  else
    IFS=. read -r major minor patch <<< "${last#v}"
    if grep -qE "^Merge (pull request #[0-9]+ from [^ /]+/|branch ')feat(ure)?/" <<< "$merges"; then
      version=$major.$((minor + 1)).0
    else
      version=$major.$minor.$((patch + 1))
    fi
  fi
  [ "$publish" = true ] || version+=-preview.g$(git rev-parse --short HEAD)
}

by_merge() {
  case "$EVENT:$REF" in
    push:refs/heads/master)
      if grep -qE "^Merge (pull request #[0-9]+ from [^ /]+/|branch ')chore/" <<< "${COMMIT_MSG:-}"; then
        echo "A chore/* merge is not a release."
        return
      fi
      ;;
    workflow_dispatch:refs/heads/master) refuse "A stable release is cut by a merge, not by hand on master." ;;
    workflow_dispatch:refs/heads/*)
      if git tag --points-at HEAD | grep -qE '^v[0-9]'; then refuse "This commit is already released."; fi
      # A hotfix is released from its own branch.
      [[ $PROFILE = gitflow && $REF = refs/heads/hotfix/* ]] || is_prerelease=true
      ;;
    *)
      echo "$EVENT on $REF publishes nothing."
      return
      ;;
  esac
  publish=true
  version=$(calculate "${REF#refs/heads/}")
}

# The rules go by the name of the branch, so the commit has to be on a local one, beside the long-lived ones.
calculate() {
  local branch=$1 other variable=SemVer
  # A hotfix branch has a label, but what it releases is stable.
  [ "$is_prerelease" = true ] || variable=MajorMinorPatch
  for other in master develop; do
    if [ "$other" != "$branch" ] && git rev-parse -q --verify "origin/$other" > /dev/null; then git branch -qf "$other" "origin/$other"; fi
  done
  git checkout -qB "$branch"
  # Without the first argument GitVersion takes the branch from the variables of the runner. The second one turns its telemetry off.
  env -u GITHUB_ACTIONS DO_NOT_TRACK=1 dotnet tool exec --yes "GitVersion.Tool@$gitversion_version" -- --no-cache --no-fetch --config "$here/$PROFILE.yml" --show-variable $variable
}

[[ $PROFILE =~ ^(simple|gitflow)$ ]] || refuse "Unknown profile '$PROFILE'."
[ "$(git rev-parse --is-shallow-repository)" = false ] || refuse "The history is not complete: check out with fetch-depth 0."
case "$PROFILE:$RELEASE_ON" in
  *:merge) by_merge ;;
  simple:manual) by_hand ;;
  *) refuse "The profile '$PROFILE' has no release-on '$RELEASE_ON'." ;;
esac

printf 'publish=%s\nis_prerelease=%s\nversion=%s\n' "$publish" "$is_prerelease" "$version" | tee -a "$GITHUB_OUTPUT"
