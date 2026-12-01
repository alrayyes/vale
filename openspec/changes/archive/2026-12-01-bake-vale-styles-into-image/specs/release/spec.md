## ADDED Requirements

### Requirement: The smoke test gates publishing

The release job SHALL push only the image the smoke test passed.

#### Scenario: Smoke test fails

- **WHEN** the smoke test fails in the release job
- **THEN** nothing is pushed to the registry
