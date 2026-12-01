# image Specification

## Purpose

What the published image carries and how a repository uses it.

## Requirements

### Requirement: Styles work offline

The image SHALL lint with the `Vale`, `Google` and `proselint` styles without
network access and without `vale sync`.

#### Scenario: Clean prose

- **WHEN** a repository naming those styles runs the image with no network over
  clean prose
- **THEN** it exits 0

#### Scenario: Known error

- **WHEN** the prose breaks a Google and a proselint error rule
- **THEN** it exits 1 and names both rules

### Requirement: Repository configuration still applies

A repository's own styles and vocabularies under its `StylesPath` SHALL apply
alongside the baked styles.

#### Scenario: Own style and vocabulary

- **WHEN** a repository commits a style folder and a vocabulary
- **THEN** its rule fires and its accepted words pass the spelling check

#### Scenario: No `StylesPath`

- **WHEN** `.vale.ini` has no `StylesPath` line
- **THEN** the baked styles still load

### Requirement: Pinned inputs

The base image SHALL be pinned by tag and digest, and each style package SHALL
come from a versioned release URL and match a recorded SHA-256.

#### Scenario: Wrong checksum

- **WHEN** a downloaded package doesn't match its checksum
- **THEN** the build fails

#### Scenario: New upstream release

- **WHEN** a style package publishes a newer release
- **THEN** the weekly job opens a pull request moving the version and checksum

### Requirement: Usable as a CI job container

The image SHALL provide `git`, `bash` and `node`.

#### Scenario: Tools present

- **WHEN** the entrypoint is overridden with a shell
- **THEN** all three run
