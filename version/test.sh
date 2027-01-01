#!/usr/bin/env bash
# Checks version.sh on throwaway repositories. Needs the .NET SDK 10 or newer, for GitVersion.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export GITHUB_OUTPUT=$work/output
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
failed=0
# GitVersion orders commits by date, so each one gets its own.
clock=$(($(date +%s) - 86400))
tick() { clock=$((clock + 60)); export GIT_AUTHOR_DATE="$clock +0000" GIT_COMMITTER_DATE="$clock +0000"; }
commit() { tick; git commit -q --allow-empty -m "Change"; }
start() { PROFILE=$1 RELEASE_ON=$2; export PROFILE RELEASE_ON; git init -qb master "$work/$1-$2"; cd "$work/$1-$2"; commit; }
branch() { git checkout -q "${2:-master}"; git checkout -qb "$1"; commit; }
merge() { tick; git checkout -q "${2:-master}"; git merge -q --no-ff -m "Merge pull request #1 from someone/$1" "$1"; }
# expect <case> <event> <ref> <publish is_prerelease version, or refused>
expect() {
  local got
  : > "$GITHUB_OUTPUT"
  if EVENT=$2 REF=$3 COMMIT_MSG=$(git log -1 --format=%B) bash "$here/version.sh" > "$work/log" 2>&1; then
    got=$(cut -d= -f2 "$GITHUB_OUTPUT" | paste -sd' ' | sed 's/ $//')
  elif grep -q '^::error::' "$work/log"; then
    got=refused
  else
    got=crashed
  fi
  if [ "$got" = "$4" ]; then echo "ok   $1: $got"; else echo "FAIL $1: expected $4, got $got"; cat "$work/log"; failed=1; fi
}
short() { git rev-parse --short HEAD; }
hand=workflow_dispatch master=refs/heads/master

start simple manual
expect "manual: nothing merged" $hand $master refused
branch fix/one; merge fix/one
expect "manual: first release" $hand $master "true false 0.1.0"
git tag v0.1.0
expect "manual: released commit" $hand $master refused
branch fix/two; merge fix/two
expect "manual: a fix" $hand $master "true false 0.1.1"
branch feat/one; merge feat/one; branch feat/two; merge feat/two; branch fix/feat/three; merge fix/feat/three
expect "manual: two features and fixes are one step" $hand $master "true false 0.2.0"
expect "manual: a merge publishes nothing" push $master "false true 0.2.0-preview.g$(short)"
expect "manual: a pull request is a preview" pull_request refs/pull/1/merge "false true 0.2.0-preview.g$(short)"
expect "manual: a tag with the name of the branch is a preview" $hand refs/tags/master "false true 0.2.0-preview.g$(short)"
git tag v0.9.0; branch fix/four; merge fix/four; git tag v0.10.0; branch fix/five; merge fix/five; git tag v0.11.0-rc.1
expect "manual: the highest stable tag counts" $hand $master "true false 0.10.1"
git clone -q --depth 1 "file://$PWD" "$work/shallow"
(cd "$work/shallow"; expect "a shallow clone" $hand $master refused; exit $failed) || failed=1

start simple merge
branch feat/first; commit
expect "simple: by hand on a branch" $hand refs/heads/feat/first "true true 0.1.0-first.2"
git tag v0.1.0-first.2
expect "simple: released commit" $hand refs/heads/feat/first refused
merge feat/first
expect "simple: first feature" push $master "true false 0.1.0"
expect "simple: by hand on master" $hand $master refused
expect "simple: a pull request" pull_request refs/pull/1/merge "false false"
git tag v0.1.0; branch fix/one; merge fix/one
expect "simple: a fix" push $master "true false 0.1.1"
git tag v0.1.1; branch chore/tidy; merge chore/tidy
expect "simple: a chore" push $master "false false"
branch feat/second; merge feat/second
expect "simple: a feature after a chore" push $master "true false 0.2.0"

start gitflow merge
git checkout -qb develop; branch feat/first develop; merge feat/first develop
expect "gitflow: by hand on develop" $hand refs/heads/develop "true true 0.1.0-dev.3"
git tag v0.1.0-dev.3; merge develop
expect "gitflow: release" push $master "true false 0.1.0"
expect "gitflow: by hand on master" $hand $master refused
git tag v0.1.0; branch hotfix/one
expect "gitflow: hotfix" $hand refs/heads/hotfix/one "true false 0.1.1"
git tag v0.1.1; branch feat/second develop; merge feat/second develop
expect "gitflow: develop after a release" $hand refs/heads/develop "true true 0.2.0-dev.2"
git tag v0.2.0-dev.2; merge develop
expect "gitflow: release after a hotfix" push $master "true false 0.2.0"
git tag v0.2.0; branch chore/tidy; merge chore/tidy
expect "gitflow: a chore" push $master "false false"
export RELEASE_ON=manual
expect "gitflow: no release by hand" $hand $master refused
exit $failed
