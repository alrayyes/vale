# The official Vale image, with the style packages it would otherwise download on
# every cold run. Pinned by tag and digest, so a rebuild reproduces what was
# scanned; Dependabot's Docker updater reads this line and moves both.
FROM jdkato/vale:v3.32.0@sha256:2a88cb876a0713fbf4be3973285ef213360dbc8d8605414a8c83f06b6ce01d1b

LABEL org.opencontainers.image.source="https://github.com/alrayyes/vale" \
      org.opencontainers.image.url="https://github.com/alrayyes/vale" \
      org.opencontainers.image.title="vale" \
      org.opencontainers.image.description="Vale with the Google and proselint styles baked in."

# The style packages. The proselint archive ships no licence file, so the build
# takes it from the same tag. .github/workflows/check-upstream.yml moves each version
# together with its checksum (scripts/bump-styles.sh); the names are what that
# script looks for.
ARG GOOGLE_VERSION=v0.8.0
ARG GOOGLE_SHA256=b30d78b6a574c998dacb96a42c67b7820160ec570d8ea19dc2d322b227ca78f1
ARG PROSELINT_VERSION=v0.4.2
ARG PROSELINT_SHA256=1bd1cebca49eb44b3dfcb0745fa3a3d3a8ef62159bd0194dfa55b24b1313f7ce

# Vale reads this directory as well as the StylesPath a repository's .vale.ini
# names, so a repository keeps its own styles and vocabularies. Not under HOME:
# a CI runner moves HOME inside a job container.
ENV VALE_STYLES_PATH=/usr/share/vale/styles

# git, bash and node stay: a CI job using this image as its `container:` needs
# them for actions/checkout and its own steps. curl is only here for the build.
# Package versions are deliberately unpinned; see .hadolint.yaml.
RUN apk --no-cache add bash git nodejs && \
    apk --no-cache add --virtual .fetch curl && \
    mkdir -p "$VALE_STYLES_PATH" && \
    curl -fsSL --retry 5 --retry-all-errors -o /tmp/Google.zip \
        "https://github.com/vale-cli/Google/releases/download/${GOOGLE_VERSION}/Google.zip" && \
    curl -fsSL --retry 5 --retry-all-errors -o /tmp/proselint.zip \
        "https://github.com/vale-cli/proselint/releases/download/${PROSELINT_VERSION}/proselint.zip" && \
    printf '%s  %s\n' \
        "$GOOGLE_SHA256" /tmp/Google.zip \
        "$PROSELINT_SHA256" /tmp/proselint.zip >/tmp/styles.sha256 && \
    sha256sum -c /tmp/styles.sha256 && \
    unzip -q /tmp/Google.zip -d "$VALE_STYLES_PATH" && \
    unzip -q /tmp/proselint.zip -d "$VALE_STYLES_PATH" && \
    curl -fsSL --retry 5 --retry-all-errors -o "$VALE_STYLES_PATH/proselint/LICENSE" \
        "https://raw.githubusercontent.com/vale-cli/proselint/${PROSELINT_VERSION}/LICENSE" && \
    chmod -R a+rX "$VALE_STYLES_PATH" && \
    rm /tmp/Google.zip /tmp/proselint.zip /tmp/styles.sha256 && \
    apk del .fetch

# No USER line, so this stays root like its base. An image built to be a CI job's
# own `container:` has to: actions/checkout breaks under another user. A local
# run can still pass --user.

# No HEALTHCHECK: the image runs nothing long-lived. The entrypoint is the
# base's, `vale`.
