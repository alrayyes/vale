# vale

[![CI](https://github.com/alrayyes/vale/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/alrayyes/vale/actions/workflows/ci.yml)
[![licence](https://img.shields.io/badge/licence-GPL--3.0--or--later-blue)](LICENSE)

[Vale](https://vale.sh), the prose linter, in a container image that already
holds the [Google](https://github.com/vale-cli/Google) and
[proselint](https://github.com/vale-cli/proselint) styles. A repository that
lints with it never runs `vale sync`, so a failed style download can't turn its
pipeline red.

## Image

```text
ghcr.io/alrayyes/vale:<release>
ghcr.io/alrayyes/vale:latest
```

It builds on the official `jdkato/vale` image and adds:

- the Google and proselint styles, in `/usr/share/vale/styles`, which
  `VALE_STYLES_PATH` names;
- `git`, `bash` and `node`, so it works as a CI job's container.

The [Dockerfile](Dockerfile) pins every version. The image is `linux/amd64`
only. Its tags are this repository's release numbers, not Vale's.

## Moving a repository over

1. Delete the `Packages` line from `.vale.ini`.
2. Delete the `vale sync` step, any retry around it and the ignore entries for
   `styles/Google/` and `styles/proselint/`.
3. Keep `StylesPath` if the repository commits styles or vocabularies under it:
   they load alongside the baked ones. If it commits nothing there, delete the
   line too, because Vale stops with `E201` on a directory that doesn't exist.

```ini
StylesPath = styles
MinAlertLevel = warning
Vocab = House

[*.md]
BasedOnStyles = Vale, Google, proselint
Vale.Terms = YES
```

Rules still turn off in `.vale.ini`, as in `Google.We = NO`. A copy of
`styles/Google/` left over from an old `vale sync` doesn't replace the baked
rules. Put rules of your own in a style folder of their own.

## In CI

Pin the tag and the digest.

```yaml
jobs:
  vale:
    runs-on: ubuntu-24.04
    container:
      image: ghcr.io/alrayyes/vale:<release>@sha256:<digest>
      options: --entrypoint ""
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - run: vale README.md CONTRIBUTING.md
```

The container runs as root, which `actions/checkout` needs. If a later step runs
`git` itself, mark the checkout as safe first:
`git config --global --add safe.directory "$GITHUB_WORKSPACE"`.

Dependabot doesn't read a workflow's `container:` image. Renovate does.

## In a git hook

Run the same image through Docker, so the hook and CI can't drift. With
[lefthook](https://lefthook.dev):

```yaml
pre-commit:
  jobs:
    - name: vale
      glob: "*.md"
      run: >-
        docker run --rm --network=none --read-only --cap-drop=ALL
        --security-opt=no-new-privileges --user "$(id -u):$(id -g)"
        --volume "$PWD:/work:ro" --workdir /work
        ghcr.io/alrayyes/vale:<release>@sha256:<digest> {staged_files}
```

The entrypoint is `vale`, so everything after the image name goes to it. The run
needs no network and writes nothing. Add `--memory` and `--cpus` if the machine
needs the limits.

## Releasing

Nobody picks a version. release-please reads the Conventional Commits that land
on `main` and keeps a release pull request open, which merges itself once its
checks pass. The same run then builds the image, runs
[the smoke test](tests/smoke-test.sh) and pushes that exact image. A red smoke
test publishes nothing.

Only a change to what the image ships releases: a `feat:`, `fix:` or `perf:`
commit has to change the `Dockerfile` or `.dockerignore`.

Verify where an image came from:

```sh
gh attestation verify oci://ghcr.io/alrayyes/vale:latest --repo alrayyes/vale
```

## Keeping it current

Dependabot moves the base image. It can't see the style packages, so
`.github/workflows/check-upstream.yml` runs weekly, moves each version with its
checksum and opens a pull request that merges once the checks pass. Both
workflows, and the release, use the `RELEASE_TOKEN` secret, which needs write
access to contents and pull requests.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Security reports go through
[SECURITY.md](SECURITY.md), not the issue tracker.

## Licence

GPL-3.0-or-later for this repository. See [LICENSE](LICENSE). Vale and the
style packages in the image keep their own licences. Each package's is beside
its rules.
