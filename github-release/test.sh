#!/usr/bin/env bash
# Checks release.sh with a gh that only writes down its arguments. Nothing is published.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin" "$work/out"
cat > "$work/bin/gh" <<'GH'
#!/usr/bin/env bash
if [ "$1" = api ]; then echo "${TAG:-}"; exit "${API:-0}"; fi
echo "$*" | sed 's#[^ ]*/SHA256SUMS#SHA256SUMS#' > "$CALL"
cp "${!#}" "$CALL.sums"
GH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH" CALL=$work/call GITHUB_SHA=abc GH_REPO=someone/something
cd "$work"
echo one > "out/a 1.tgz"; echo two > out/b.tgz
failed=0
# expect <case> <call of gh, or refused> <variables>
expect() {
  local got=refused
  rm -f "$CALL"
  if env "${@:3}" bash "$here/release.sh" > log 2>&1; then got=$(cat "$CALL"); elif [ -e "$CALL" ]; then got=published; fi
  if [ "$got" = "$2" ]; then echo "ok   $1"; else echo "FAIL $1: expected $2, got $got"; cat log; failed=1; fi
}
expect "a release" "release create v1.2.0 --latest --target abc --title 1.2.0 --generate-notes out/a 1.tgz out/b.tgz SHA256SUMS" VERSION=1.2.0 IS_PRERELEASE=false FILES=$'out/a*\nout/b.tgz\n'
if (cd out && sha256sum -c "$CALL.sums" > /dev/null) && [ "$(wc -l < "$CALL.sums")" = 2 ]; then echo "ok   checksums"; else echo "FAIL checksums"; failed=1; fi
expect "a pre-release" "release create v1.2.0-dev.1 --prerelease --target abc --title 1.2.0-dev.1 --generate-notes out/b.tgz SHA256SUMS" VERSION=1.2.0-dev.1 IS_PRERELEASE=true FILES=out/b.tgz
expect "a longer tag is another version" "release create v1.2.0 --latest --target abc --title 1.2.0 --generate-notes out/b.tgz SHA256SUMS" VERSION=1.2.0 IS_PRERELEASE=false FILES=out/b.tgz TAG=refs/tags/v1.2.0-dev.1
expect "a tag that is there" refused VERSION=1.2.0 IS_PRERELEASE=false FILES=out/b.tgz TAG=refs/tags/v1.2.0
expect "no answer about the tags" refused VERSION=1.2.0 IS_PRERELEASE=false FILES=out/b.tgz API=1
expect "a missing file" refused VERSION=1.2.0 IS_PRERELEASE=false FILES=$'out/b.tgz\nout/c'
expect "no version" refused VERSION=v1.2 IS_PRERELEASE=false FILES=out/b.tgz
expect "neither true nor false" refused VERSION=1.2.0 IS_PRERELEASE= FILES=out/b.tgz
exit $failed
