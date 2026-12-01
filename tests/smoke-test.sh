#!/usr/bin/env bash
# Proves a built image does what consumers run it for: it lints a repository
# with the Google and proselint styles, offline, and applies that repository's
# own styles and vocabulary. A successful `docker build` shows none of that.
set -euo pipefail

image=${1:?usage: smoke-test.sh IMAGE}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# A repository the way a consumer writes one: its own style and vocabulary under
# StylesPath, no Packages line and no downloaded styles.
mkdir -p "$work/styles/config/vocabularies/House" "$work/styles/House"
cat >"$work/.vale.ini" <<'INI'
StylesPath = styles
MinAlertLevel = warning
Vocab = House

[*.md]
BasedOnStyles = Vale, Google, proselint, House
Vale.Terms = YES
INI
printf 'Zorblax\n' >"$work/styles/config/vocabularies/House/accept.txt"
cat >"$work/styles/House/Banned.yml" <<'YML'
extends: existence
message: "'%s' is banned here."
level: error
ignorecase: true
tokens:
  - frobnicate
YML

printf '# Title\n\nZorblax reads the file and prints the result.\n' >"$work/clean.md"
printf '# Title\n\nThe meeting starts at 3pm, then you deplane.\n' >"$work/bad.md"
printf '# Title\n\nYou frobnicate the file.\n' >"$work/own.md"
chmod -R a+rX "$work"

failed=0
fail() {
	printf 'FAIL: %s\n%s\n' "$1" "${output-}" >&2
	failed=1
}

# lint [docker run options...] -- FILE: sets $output and $status.
lint() {
	local options=()
	while [ "$1" != -- ]; do
		options+=("$1")
		shift
	done
	shift
	status=0
	output=$(docker run --rm --network=none --read-only --cap-drop=ALL \
		--security-opt=no-new-privileges -v "$work:/work:ro" -w /work \
		"${options[@]}" "$image" --output=line "$1" 2>&1) || status=$?
}

lint -- clean.md
[ "$status" -eq 0 ] || fail "clean prose exited $status, wanted 0"

# 1 is Vale's "found an error". 2 is a broken run, such as a missing style, which
# would otherwise pass for a caught mistake.
lint -- bad.md
[ "$status" -eq 1 ] || fail "known errors exited $status, wanted 1"
grep -q 'Google.AMPM' <<<"$output" || fail "the Google style did not fire"
grep -q 'proselint.Airlinese' <<<"$output" || fail "the proselint style did not fire"

lint -- own.md
[ "$status" -eq 1 ] || fail "the repository's own rule exited $status, wanted 1"
grep -q 'House.Banned' <<<"$output" || fail "the repository's own style did not fire"

# A git hook runs as the caller, and a CI runner moves HOME inside the container.
lint --user 12345:12345 -e HOME=/github/home -- bad.md
if [ "$status" -ne 1 ] || ! grep -q 'Google.AMPM' <<<"$output"; then
	fail "the styles are lost under another user and HOME"
fi

# A checkout that once ran `vale sync` still has the old package lying around.
mkdir -p "$work/styles/Google"
printf 'extends: existence\nmessage: "stale copy"\nlevel: error\ntokens:\n  - "3pm"\n' \
	>"$work/styles/Google/AMPM.yml"
chmod -R a+rX "$work"
lint -- bad.md
if grep -q 'stale copy' <<<"$output"; then
	fail "a downloaded style in the repository replaced the baked one"
fi
rm -r "$work/styles/Google"

# A repository with nothing of its own needs no StylesPath at all.
printf '[*.md]\nBasedOnStyles = Vale, Google, proselint\n' >"$work/.vale.ini"
lint -- bad.md
if [ "$status" -ne 1 ] || ! grep -q 'proselint.Airlinese' <<<"$output"; then
	fail "no StylesPath: the baked styles did not load"
fi

# Both packages are redistributed here, so their licences travel with them.
status=0
output=$(docker run --rm --network=none --entrypoint sh "$image" -c \
	'test -s /usr/share/vale/styles/Google/LICENSE && test -s /usr/share/vale/styles/proselint/LICENSE' 2>&1) || status=$?
[ "$status" -eq 0 ] || fail "a style package is missing its licence"

# What a CI job running in this image needs before its first step.
status=0
output=$(docker run --rm --network=none --entrypoint sh "$image" -c \
	'git --version && bash --version && node --version' 2>&1) || status=$?
[ "$status" -eq 0 ] || fail "git, bash and node are not all there"

[ "$failed" -eq 0 ] || exit 1
echo "ok: $image lints offline with its baked styles"
