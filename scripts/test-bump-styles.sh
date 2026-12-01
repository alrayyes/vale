#!/usr/bin/env bash
# Cases for bump-styles.sh, with a fake gh and curl so none of them needs a
# network. Also checks the workflow that runs it can push what it changes.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

# `gh release view --repo vale-cli/NAME ...` answers from $NAME_LATEST.
cat >"$tmp/bin/gh" <<'FAKE'
#!/usr/bin/env bash
case "$*" in
*vale-cli/Google*) echo "$GOOGLE_LATEST" ;;
*vale-cli/proselint*) echo "$PROSELINT_LATEST" ;;
*) exit 1 ;;
esac
FAKE
# Writes the URL it was asked for as the download, so each release has its own
# checksum. CURL_FAILS makes it fail the way a bad download does.
cat >"$tmp/bin/curl" <<'FAKE'
#!/usr/bin/env bash
[ -z "${CURL_FAILS:-}" ] || exit 22
while [ $# -gt 0 ]; do
  case $1 in
  -o) out=$2; shift ;;
  https://*) url=$1 ;;
  esac
  shift
done
printf '%s' "$url" >"$out"
FAKE
chmod +x "$tmp/bin/gh" "$tmp/bin/curl"

sum() {
  printf 'https://github.com/vale-cli/%s/releases/download/%s/%s.zip' "$1" "$2" "$1" |
    sha256sum | cut -d' ' -f1
}

dockerfile=$tmp/Dockerfile
fixture() {
  cat >"$dockerfile" <<'FIXTURE'
FROM example
ARG GOOGLE_VERSION=v0.7.2
ARG GOOGLE_SHA256=aaaa
ARG PROSELINT_VERSION=v0.4.0
ARG PROSELINT_SHA256=bbbb
RUN true
FIXTURE
  cp "$dockerfile" "$tmp/before"
}

failed=0
fail() {
  echo "FAIL: $1"
  failed=1
}

bump() {
  status=0
  output=$(PATH="$tmp/bin:$PATH" "$root/scripts/bump-styles.sh" "$dockerfile" 2>"$tmp/errors") || status=$?
}

has() { grep -qx "$1" "$dockerfile"; }

fixture
GOOGLE_LATEST=v0.7.2 PROSELINT_LATEST=v0.4.0 bump
[ "$status" -eq 0 ] || fail "nothing to bump exited $status"
[ -z "$output" ] || fail "nothing to bump printed: $output"
cmp -s "$dockerfile" "$tmp/before" || fail "an up-to-date Dockerfile was changed"

fixture
GOOGLE_LATEST=v0.8.0 PROSELINT_LATEST=v0.4.0 bump
[ "$status" -eq 0 ] || fail "a bump exited $status"
[ "$output" = "Google v0.7.2 v0.8.0" ] || fail "the bump was reported as: $output"
has "ARG GOOGLE_VERSION=v0.8.0" || fail "the Google version did not move"
has "ARG GOOGLE_SHA256=$(sum Google v0.8.0)" || fail "the Google checksum did not follow"
has "ARG PROSELINT_VERSION=v0.4.0" || fail "proselint moved without a release"
has "ARG PROSELINT_SHA256=bbbb" || fail "the proselint checksum moved without a release"

fixture
GOOGLE_LATEST=v0.8.0 PROSELINT_LATEST=v0.5.0 bump
has "ARG PROSELINT_SHA256=$(sum proselint v0.5.0)" || fail "the second package was not bumped"
[ "$(wc -l <<<"$output")" -eq 2 ] || fail "two bumps were reported as: $output"

# The first package downloads, then everything breaks: nothing may change.
fixture
GOOGLE_LATEST=v0.8.0 PROSELINT_LATEST=v0.5.0 CURL_FAILS=1 bump
[ "$status" -ne 0 ] || fail "a failed download exited 0"
cmp -s "$dockerfile" "$tmp/before" || fail "a failed download changed the Dockerfile"

# The tag is upstream's text, headed for a URL, a sed program and a commit.
for tag in '' 'latest' 'v1.0.0|x' $'v1.0.0\nv2'; do
  fixture
  GOOGLE_LATEST=$tag PROSELINT_LATEST=v0.4.0 bump
  [ "$status" -ne 0 ] || fail "the tag '$tag' was accepted"
  cmp -s "$dockerfile" "$tmp/before" || fail "the tag '$tag' changed the Dockerfile"
done

fixture
sed -i '/^ARG GOOGLE_SHA256=/d' "$dockerfile"
GOOGLE_LATEST=v0.8.0 PROSELINT_LATEST=v0.4.0 bump
[ "$status" -ne 0 ] || fail "a Dockerfile with no checksum line was accepted"

# The real Dockerfile still has the lines the script looks for.
for name in GOOGLE PROSELINT; do
  grep -Eq "^ARG ${name}_VERSION=v[0-9.]+$" "$root/Dockerfile" || fail "no ${name}_VERSION in the Dockerfile"
  grep -Eq "^ARG ${name}_SHA256=[0-9a-f]{64}$" "$root/Dockerfile" || fail "no ${name}_SHA256 in the Dockerfile"
done

# `git push` uses the credential checkout persists. The default token can't
# write, and a branch it pushed would start no checks.
checkout=$(awk '
  /^ *- / { in_step = 0 }
  /uses: actions\/checkout@/ { in_step = 1 }
  in_step
' "$root/.github/workflows/check-upstream.yml")
grep -qE '^ +token: \$\{\{ secrets\.RELEASE_TOKEN \}\}$' <<<"$checkout" ||
  fail "check-upstream.yml's checkout must set token to RELEASE_TOKEN"

[ "$failed" -eq 0 ] && echo "ok: bump-styles"
exit "$failed"
