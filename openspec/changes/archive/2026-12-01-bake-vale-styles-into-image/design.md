## Context

Vale reads styles from the project's `StylesPath` and from a default styles
directory, which `VALE_STYLES_PATH` overrides
([`StylesPath`](https://docs.vale.sh/keys/stylespath)). Run against v3.29.0,
`vale ls-config` lists both directories, so a repository keeps its own styles and
vocabularies while the image supplies the packages.

## Decisions

- **`VALE_STYLES_PATH=/usr/share/vale/styles`**, not the default under `HOME`: a
  CI runner changes `HOME` inside a job container. Writing into a repository's
  `StylesPath` was rejected, since the checkout mounts over it.
- **Pins as `ARG` lines in the `Dockerfile`**, moved by a weekly job. The Docker
  updater in Dependabot only reads `FROM`.
- **The image runs as root**, as the base does. `actions/checkout` in a job
  container fails under another user.
- **The release job pushes the image it tested**, with `docker push`, instead of
  rebuilding: Alpine packages are unpinned, so a second build can differ.

## Risks

- A repository whose `StylesPath` holds only downloaded styles has no such
  directory after dropping `vale sync`, and Vale stops with `E201`. The README
  says to remove the line.
