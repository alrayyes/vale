# Security

## Reporting a vulnerability

Please report it privately, through
[GitHub's private vulnerability reporting](https://github.com/alrayyes/vale/security/advisories/new)
— the Security tab of this repository, "Report a vulnerability". That opens a
draft advisory only you and the maintainers can see.

Not a public issue, please. A working exploit posted in the open is a working
exploit against everything that pulls this image.

Tell me what you did, what happened, and what you expected. A `Dockerfile` or a
workflow that reproduces it is worth more than a description of one.

I acknowledge within a week and tell you what I think, whether or not I
agree it is a vulnerability. If it is one, the fix ships as a `fix:` commit and
the advisory is published with the release that carries it.

## Supported versions

The latest release, and only the latest. Every fix cuts a new tag and a new
image, so "upgrade" is the patch. Pinned digests do not update themselves —
that is what pinning means — so a pin is a decision to stay on that image until
something moves it.

## What this image is exposed to

Worth knowing before you go looking, because these are deliberate:

- **It runs as root, like the `jdkato/vale` image it builds on.** A CI job using
  it as a container needs that for `actions/checkout`. A local run can pass
  `--user`, `--cap-drop=ALL`, `--read-only` and `--network=none`, as the
  [README](README.md#in-a-git-hook) does.
- **Alpine package versions are not pinned.** The base image digest is, and it
  is what a rebuild reproduces; the packages come from the Alpine branch that
  base was built on. The reasoning is in `.hadolint.yaml`. The practical effect
  is that a rebuild picks up Alpine's patches, and an unchanged digest does not.
- **No secret belongs in this image.** Credentials arrive at runtime.

## Verifying what you pulled

Every release is attested:

```sh
gh attestation verify oci://ghcr.io/alrayyes/vale:latest --repo alrayyes/vale
```

That tells you which commit and which workflow run built the digest. An image
that fails it did not come from here.
