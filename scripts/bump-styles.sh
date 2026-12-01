#!/usr/bin/env bash
# Moves each style package in the Dockerfile to its latest upstream release,
# version and checksum together, and prints "NAME OLD NEW" for each one moved.
# Dependabot's Docker updater only reads FROM, so nothing else would.
set -euo pipefail

dockerfile=${1:-$(dirname "$0")/../Dockerfile}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Edited as a copy and moved into place at the end, so a failure halfway leaves
# the Dockerfile as it was.
cp "$dockerfile" "$tmp/Dockerfile"
report=

for name in Google proselint; do
  arg=${name^^}
  current=$(sed -n "s/^ARG ${arg}_VERSION=//p" "$dockerfile")
  if [ -z "$current" ] || ! grep -q "^ARG ${arg}_SHA256=" "$dockerfile"; then
    echo "$dockerfile: no ${arg}_VERSION and ${arg}_SHA256 lines" >&2
    exit 1
  fi

  latest=$(gh release view --repo "vale-cli/$name" --json tagName -q .tagName)
  # Upstream's text, headed for a URL, a sed program and a commit message.
  if ! [[ $latest =~ ^v?[0-9]+(\.[0-9]+)+$ ]]; then
    echo "$name: '$latest' is not a version tag" >&2
    exit 1
  fi
  [ "$latest" != "$current" ] || continue

  curl -fsSL --retry 5 --retry-all-errors -o "$tmp/$name.zip" \
    "https://github.com/vale-cli/$name/releases/download/$latest/$name.zip"
  checksum=$(sha256sum "$tmp/$name.zip" | cut -d' ' -f1)
  sed -i \
    -e "s/^ARG ${arg}_VERSION=.*/ARG ${arg}_VERSION=$latest/" \
    -e "s/^ARG ${arg}_SHA256=.*/ARG ${arg}_SHA256=$checksum/" \
    "$tmp/Dockerfile"
  report+="$name $current $latest"$'\n'
done

cat "$tmp/Dockerfile" >"$dockerfile"
printf '%s' "$report"
