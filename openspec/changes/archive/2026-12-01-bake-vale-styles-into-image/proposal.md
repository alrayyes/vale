## Why

Every repository that lints prose with Vale downloads the Google and proselint
style packages with `vale sync` before each cold run. A failed download turns a
pipeline red on an unchanged tree, and each repository keeps its own pins and
retry logic. An image that already holds the styles removes all of it. See
[issue 1](https://github.com/alrayyes/vale/issues/1).

## What changes

- The image builds on `jdkato/vale`, pinned by tag and digest.
- Google and proselint are installed at build time from versioned release URLs,
  each verified against a SHA-256, into the directory `VALE_STYLES_PATH` names.
- `git`, `bash` and `node` are added, so the image can be a CI job's container.
- A smoke test runs the built image offline and gates every publish.
- A weekly job proposes a new style release.

## Capabilities

### New capabilities

- `image`: what the published image carries and how a repository uses it.

### Modified capabilities

- `release`: a publish waits for the smoke test.

## Impact

Consumers drop `vale sync` and the `Packages` line. No other repository changes
here.
