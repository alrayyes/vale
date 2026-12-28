# Contributing

## What you need

- **bun** `1.3.14`, pinned in `.bun-version`. It installs the dev dependencies
  and runs the hooks; there is no node in this repo any more.
- **Docker**, to build the image, test it, run Vale from it and run hadolint.
- **gitleaks**, which the hooks run to scan for secrets. Install it from your
  package manager; CI uses the image pinned in `.github/gitleaks/Dockerfile`.

That is the whole toolchain. Everything else arrives through `bun install`.

## Getting set up

```sh
bun install
```

That installs the dependencies and, through the `prepare` script, installs
lefthook's git hooks. Do it before your first commit — the hooks are most of
what stops CI being the place you find things out.

## The checks

Run what the pipeline runs:

```sh
bun run lint                # biome: JSON, and anything else it supports
bun run lint:pkg            # sort-package-json: canonical key order
bun run format:check        # biome: Markdown and YAML layout
bun run lint:md             # markdownlint: structure, links, heading levels
bun run lint:mechanics      # ltex: grammar and spelling, every document
bun run lint:prose          # vale: house style, run from the image built here
gitleaks git --redact --no-banner  # secrets, across the whole history

docker run --rm -i -v "$PWD/.hadolint.yaml:/.hadolint.yaml:ro" hadolint/hadolint:v2.15.1-alpine@sha256:a1d49ae1a4e83c1dbad26b8c1ad7588c8bd1e04f4866b34ad3cac50335198552 hadolint --config /.hadolint.yaml - < Dockerfile
docker build -t vale:ci . && ./tests/smoke-test.sh vale:ci
./scripts/test-bump-styles.sh      # the weekly style bump, with no network
```

To run it by hand: `bun run audit` lists every known vulnerability in the
pinned dependencies, including ones the `Dependency advisories` ticket already
tracks. It isn't a hook or a CI step, because CI's gate fails only on what a
pull request adds.

Prose is linted in tiers because they answer to different things. Layout belongs
to Biome, structure to markdownlint, mechanics have a right answer, and style is
advice. Mechanics fails the build; style reports and does not, because style
advice that blocks a merge teaches people to skip the hooks.

`bun run format`, `bun run lint:fix` and `bun run lint:pkg:fix` are the
writing versions of `format:check`, `lint` and `lint:pkg`. They take file
arguments (`bun run format README.md`), which is how the hook calls them.

The hooks run the same commands, which is the point — they cannot drift from CI
if there is one copy of each:

- **pre-commit** judges only what the commit contains: gitleaks scans the
  index, and every other job is handed the staged files, so a half-finished
  file elsewhere can't fail or be rewritten by a commit. It formats them with
  Biome and restages what they touched, then runs markdownlint,
  and hadolint on a staged `Dockerfile` (read from the index). It may write,
  and it builds the image when the `Dockerfile` is staged.
- **commit-msg** runs commitlint.
- **pre-push** runs everything in check mode over the whole tree, including the
  two prose tiers, except grammar and spelling: that checks only the Markdown
  in your push, and all of it when `.ltex.json` or `scripts/lint-mechanics.sh`
  changed, so a push with no prose never starts the JVM. It never writes: a
  hook rewriting files under a push leaves the pushed commit and your working
  tree disagreeing about what was reviewed.

The first `bun run lint:mechanics` downloads ltex-ls-plus, which is about
300 MB because it ships its own JVM. It caches outside the repository under
`$XDG_CACHE_HOME`, so that is once per machine and a few seconds thereafter.
Vale needs no download of its own: the prose script builds this repository's
image and lints with it, offline.

The smoke test runs the built image offline over a repository written the way a
consumer writes one: the baked styles fire, the repository's own style and
vocabulary apply, and `git`, `bash` and `node` run. It's in the pre-push hook,
CI and the release job, where a red run publishes nothing.

The same build and smoke test also run every Monday (`scheduled-build.yml`), on
the default branch, with no push needed. Alpine package versions are unpinned,
so the package index can change under an unchanged base digest; a red scheduled
run is that showing up. GitHub emails whoever last edited the schedule, and the
run is on the Actions tab. The step lives in `.github/actions/build-and-smoke/`
so the three builds can't drift.

GitHub disables a scheduled workflow in a public repo after 60 days without
repository activity. A push, or enabling it again on the Actions tab, starts it
back up.

## Commits

[Conventional Commits](https://www.conventionalcommits.org/), enforced by
commitlint on `@commitlint/config-conventional` unextended. The format is not
decoration: release-please reads it to decide the next version, so a commit that
does not parse gets no changelog entry and moves no version.

- `fix:` takes the patch, `feat:` the minor, a `BREAKING CHANGE:` footer the
  major.
- `chore:` and `docs:` release nothing. That is deliberate for tooling — bumping
  biome should not republish a byte-identical container — and it is why a base
  image bump is configured to raise `fix(deps):` instead.

Only a change to what ships should release, and the commit type is the lever.
In this repo the logic paths are the `Dockerfile` and `.dockerignore`, plus any
file the `Dockerfile` copies in. Prose, tests, CI and hook config, linter
config, `package.json` (dev tooling only) and `bun.lock` are not. So:

- A `feat:`, `fix:` or `perf:` commit touches at least one logic path.
  Otherwise type it `docs:`, `test:`, `ci:`, `build:` or `chore:`.
- `.ci/check-release-type` enforces that in the `commit-msg` hook, on every
  commit in CI, and on the pull request title in the `pr-title` workflow, since
  a squash merge lands the title and not the commits. Its cases are in
  `.ci/test-check-release-type`.
- The title also has to fit commitlint's 100 character header. Dependabot's
  group titles often don't, so `pr-title` reads
  `.commitlintrc.dependabot.json`, without that limit, for its pull requests
  only. Commit messages keep it.
- release-please's `exclude-paths` backs it up for `.github/`, `.claude/`,
  `.ci/`, `openspec/`, `scripts/`, `styles/` and `tests/`. It takes directory prefixes
  only: a glob or a root file such as `README.md` never matches, checked
  against release-please 17.11.2's source. A commit that mixes an excluded
  directory with any other file still releases. So the commit type has to
  carry the rest.

If you add a `COPY` to the `Dockerfile`, add the path it copies to
`.ci/check-release-type`.

One logical change per commit, each building and passing its own tests. A
refactor and a feature are two commits.

## Changing the Dockerfile

Two things there are load-bearing, and both have their reasoning written beside
them:

- **Alpine package versions are deliberately unpinned**, and hadolint's DL3018
  is switched off in `.hadolint.yaml` to allow it. An apk version belongs to the
  Alpine branch the base image is built on rather than to this file, and Alpine
  keeps one build per branch and prunes the rest — so there is no version list
  to read and no archive to pin against. Read that file in full before adding
  a package.
- **The base image is pinned by tag and digest**, and that is the part that is
  genuinely reproducible. Dependabot moves it.
- **Each style package is pinned by version and SHA-256**, in the `ARG` lines.
  `scripts/bump-styles.sh` moves both together, weekly through
  `check-upstream.yml`. Change a version by hand and the build fails until its
  checksum matches.

Adding a package makes the image bigger for everyone pulling it, so it wants an
argument in the commit message, not just a line in the `RUN`.

## Tracking a change

A non-trivial change carries two records, side by side: a GitHub issue for
why it matters, and an OpenSpec change under `openspec/changes/` for
_what the system must do_ — a proposal, a spec delta where behaviour
actually changes, and a task list. Neither replaces the other. Create one
with `openspec new change <name>`, or ask your assistant to propose one;
`openspec archive <name>` folds a finished change's spec deltas into
`openspec/specs/` once it ships. A pure tooling, config or docs change with
no observable behaviour change sets `skip_specs: true` in the change's
`.openspec.yaml` rather than inventing a spec for it.

`openspec/` and `.claude/` (OpenSpec's own generated skills and commands)
are excluded from this repo's Markdown linting: they follow OpenSpec's own
template contract, not this repo's house style.

## Opening a pull request

Branch, push, open a pull request — nothing lands on `main` directly. Read your
own diff first; if it carries two changes, say so at the top of the description
rather than leaving it to be found.

Label it from GitHub's stock set: `bug` for a fix, `enhancement` for a new
capability, `documentation` for prose. Use `gh label list` to see what the
repo has.

Spend the description on **why**. The diff already says what.

**Pull requests are squash merged**, and it is the only method this repository
allows. That is release-please's documented workflow: one pull request becomes
one commit on `main`, and the changelog entry is that commit.

Merge commits were the alternative and they doubled every changelog entry.
GitHub builds the body of a merge commit from the pull request title, so a
branch carrying its own `fix(ci): ...` commit and the merge commit landing it on
`main` both parse as conventional commits, and release-please counted them
twice. No setting
avoids it — GitHub permits only three title/body combinations for merge
commits, and each leaves the conventional subject somewhere release-please
reads.

The cost is that a branch built as a readable sequence of commits collapses to
one, so **the pull request title and body become the commit message**. Write
them accordingly.

## Releasing

You do not. release-please keeps a release pull request open against `main`
carrying the next version and the changelog entry; merging it tags the release,
and the same run builds the image, runs the smoke test, pushes that image to
`ghcr.io` and attests its provenance.

It is one workflow rather than two because a tag pushed with `GITHUB_TOKEN`
starts no further workflow run — a separate on-tag workflow would silently never
fire, and the first symptom is a release with no image against it.
