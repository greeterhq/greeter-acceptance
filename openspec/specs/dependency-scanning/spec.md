# dependency-scanning Specification

## Purpose

Keeps greeter-acceptance's gems and CI actions free of known advisories and moving references. CI fails on a gem advisory, every GitHub Action is pinned to a commit, and Dependabot proposes updates for gems and actions.

## Requirements

### Requirement: CI fails on a known advisory
A CI job named "Security Test" SHALL run `bundle exec bundle-audit check --update` against the committed `Gemfile.lock` and SHALL fail when any gem in that lockfile has a known advisory. The output SHALL name the gem, its version and the advisory. The job SHALL have no bypass.

#### Scenario: Advisory in the lockfile fails and is named
- **WHEN** bundler-audit checks a fixture `Gemfile.lock` that pins a gem version covered by an advisory in a fixture advisory database, with no network
- **THEN** it exits non-zero and its output names that gem, its version and the advisory id
- Maps to: `spec/security/advisory_scan_spec.rb`

#### Scenario: Security Test job audits the committed lockfile with no bypass
- **WHEN** `.github/workflows/ci.yml` and `git ls-files` are read
- **THEN** `Gemfile.lock` is tracked and `.bundler-audit.yml` is not, `ci.yml` runs on push, pull_request and schedule, the job with key `security` is named "Security Test", has no `needs`, and has a checkout step, a setup-ruby step with `bundler-cache: true`, and a step running `bundle exec bundle-audit check --update`, no `run:` contains `--ignore`, `bundle update` or `bundle lock`, the job sets no `continue-on-error` on itself or any step, has no `if:`, and has no `${{` expression in any `run:` step
- Maps to: `spec/workflows/security_ci_spec.rb`

### Requirement: Every action is pinned to a commit SHA
Every `uses:` in `.github/workflows/*.yml` SHALL reference a full 40-character commit SHA followed by the exact tag `vX.Y.Z` in a comment, and the `lint` job SHALL fail when an action is referenced by tag only. No action is exempt: a major tag `vN` in the comment is not accepted.

#### Scenario: Tag-only action fails the pin check
- **WHEN** the pin check runs on a fixture workflow with `uses: actions/checkout@v5`
- **THEN** it exits non-zero and names the file, the line and the action
- Maps to: `spec/bin/check_action_pins_spec.rb`

#### Scenario: SHA without an exact tag comment fails the pin check
- **WHEN** the pin check runs on a fixture workflow whose action is pinned to a 40-character SHA but has no `# vX.Y.Z` comment, or a SHA shorter than 40 characters
- **THEN** it exits non-zero and names the file, the line and the action
- Maps to: `spec/bin/check_action_pins_spec.rb`

#### Scenario: A major tag comment is not accepted
- **WHEN** the pin check runs on a fixture workflow with `actions/checkout@<40 hex> # v5`
- **THEN** it exits non-zero and reports that line with its file, line, action and the reason "SHA has no exact vX.Y.Z tag comment"
- Maps to: `spec/bin/check_action_pins_spec.rb`

#### Scenario: Workflows in this repo pin every action
- **WHEN** the pin check runs on every file in `.github/workflows/`
- **THEN** it reports no problem, which includes `ci.yml`, `gate.yml` and `record.yml`
- Maps to: `spec/workflows/security_ci_spec.rb`

#### Scenario: Lint job installs and runs pinact
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** the `lint` job uses `actions/setup-go` with `go-version: stable`, then runs `go install github.com/suzuki-shunsuke/pinact/v5/cmd/pinact@v5.0.2` and appends `$(go env GOPATH)/bin` to `$GITHUB_PATH`, then runs `pinact run --fix=false --no-api`, in that order
- Maps to: `spec/workflows/security_ci_spec.rb`

### Requirement: Dependabot opens update PRs for bundler and GitHub Actions
`.github/dependabot.yml` SHALL configure the `bundler` and `github-actions` ecosystems so Dependabot opens update pull requests for both, weekly, with minor and patch updates grouped and the label `dependencies`.

#### Scenario: Both ecosystems update weekly
- **WHEN** `.github/dependabot.yml` is parsed
- **THEN** it is `version: 2` and has exactly the ecosystems `bundler` and `github-actions`, each for directory `/` with `schedule.interval` `weekly`
- Maps to: `spec/workflows/dependabot_config_spec.rb`

#### Scenario: Minor and patch updates are grouped and labelled
- **WHEN** `.github/dependabot.yml` is parsed
- **THEN** each ecosystem has one group whose `update-types` are exactly `minor` and `patch`, and the label `dependencies`
- Maps to: `spec/workflows/dependabot_config_spec.rb`
