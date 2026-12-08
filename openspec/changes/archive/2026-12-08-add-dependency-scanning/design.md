# Design

## Context

greeter-http holds the reference implementation (`openspec/specs/dependency-scanning/spec.md`, `bin/check-action-pins`, `.github/dependabot.yml`, the pinact steps in `ci.yml`, and four specs with fixtures). This change reuses them, read-only, and adapts paths to this repo.

Current state of greeter-acceptance:

- `bundler-audit` is in the `development` group and `Gemfile.lock` is tracked. Nothing runs it. `.bundler-audit.yml` does not exist and must stay untracked.
- `ci.yml` has jobs `lint`, `spec-gate`, `rspec`, `drivers`, `pact`, `trace`, `notify-docs`, `pact-publish`. `gate.yml` (reusable, `workflow_call`) and `record.yml` also use actions. Every `uses:` is a tag (`checkout@v5`, `setup-ruby@v1`, `setup-node@v5`, `upload-artifact@v7`, `download-artifact@v8`, `create-github-app-token@v3`).
- Specs live flat under `spec/`, with `spec/bin/`, `spec/workflows/`, `spec/drivers/` and `spec/fixtures/`. `ci_workflow_spec.rb` and `record_workflow_spec.rb` find some steps by their tag.
- This repo calls no greeterhq action. `gate.yml` is only a callee, and the one `greeterhq/greeter-acceptance/...@v0.2.2` string in it is a comment.

## Goals / Non-Goals

**Goals:**
- Match greeter-http's observable behaviour: advisory failure, no bypass, SHA pins with exact tag comments, pinact in lint, weekly grouped Dependabot.
- Keep each spec scenario mapped to exactly one tagged RSpec example.

**Non-Goals:**
- See proposal.md, Non-goals.

## Decisions

### D1. Security Test job

Key `security`, `name: Security Test`, `runs-on: ubuntu-latest`, `permissions: {contents: read}`, no `needs`, no `if`, no `continue-on-error`. Steps: checkout (`persist-credentials: false`), setup-ruby with `ruby-version`, `bundler` and `bundler-cache: true` as in the other jobs, then `bundle exec bundle-audit check --update`. `--update` pulls ruby-advisory-db before checking, so a new advisory fails CI with no change to the repo; the weekly `schedule` trigger already runs every job, so advisories surface without a push. No `--ignore` anywhere, and no `${{` in `run:`.

Alternative: a `bin/security-scan` wrapper, as in greeter-http. Rejected: that script exists there to also run cfn-lint and checkov. Here it would wrap one command, and the spec would then read two files for one fact.

It does not need `lint`: advisory results do not depend on RuboCop, and an advisory should fail fast and independently.

### D2. Advisory fixture proof

Copy greeter-http's `spec/fixtures/advisory/` unchanged: `Gemfile.lock` pinning rack 2.0.7 and `db/gems/rack/CVE-2019-16782.yml` (patched `~> 1.6.12` and `>= 2.0.8`). `spec/security/advisory_scan_spec.rb` runs `bundle exec bundle-audit check <fixture> --gemfile-lock Gemfile.lock --database <fixture>/db` with no `--update`, so there is no network. `ADVISORY_FIXTURE` points the spec at another directory, for the mutation proof.

The fixture `Gemfile.lock` is not at the repo root, so Dependabot (`directory: "/"`) does not scan it. The suffix `Gemfile.lock` could still trip a naive file scan; the spec fixture is under `spec/fixtures/`, as in greeter-http.

### D3. bin/check-action-pins and MAJOR_ONLY

Copy from greeter-http, with two changes.

1. `MAJOR_ONLY` is an empty list. Every action used here (`actions/checkout`, `ruby/setup-ruby`, `actions/setup-node`, `actions/setup-go`, `actions/upload-artifact`, `actions/download-artifact`, `actions/create-github-app-token`) publishes exact `vX.Y.Z` tags. greeter-http needs the exception only for `aws-actions/setup-sam`, which this repo does not use. The `MAJOR_COMMENT` regex and the `MAJOR_ONLY.include?` line are removed with it, so no dead exception remains, and a major tag comment is a scenario that fails.
2. The `greeterhq/greeter-acceptance` suite-tag branch (`ACCEPTANCE`, `SUITE_TAG`) is removed. This repo calls no greeterhq action, and lint runs `pinact run --fix=false --no-api` with no `-e` exclusion, so a `greeterhq/greeter-acceptance/...@v1.2.3` reference would fail pinact anyway. The script and pinact then agree: every non-local reference needs a SHA. greeter-http's "Acceptance reusable workflows stay on a suite tag" scenario and its "Dependabot leaves the acceptance suite to the owner" scenario are dropped for the same reason (no ignore entry in `dependabot.yml`).

The script stays stdlib-only, prints `FILE:LINE: ACTION: reason`, exits 1 on a problem and 2 with no arguments. Local `./` and `docker://` references are skipped. It checks form only; it cannot check offline that a comment tag resolves to its SHA.

### D4. Pinning and the pinact task

The owner runs the `pinact` task; no SHA or tag comment is written by hand, including in tests or fixtures that need a real-looking SHA (those use the fixture values copied from greeter-http). `bin/check-action-pins .github/workflows/*.yml` then verifies the result. `gate.yml`'s first-line example comment (`gate.yml@v0.2.2`) starts with `#`, so the script's `uses:` pattern does not match it.

Lint job additions, after the existing RuboCop step, in this order: `actions/setup-go` with `go-version: stable`; `go install github.com/suzuki-shunsuke/pinact/v5/cmd/pinact@v5.0.2` and `echo "$(go env GOPATH)/bin" >> "$GITHUB_PATH"`; `pinact run --fix=false --no-api`. The step actions themselves are pinned by the owner's pinact run.

### D5. Dependabot

`.github/dependabot.yml`, `version: 2`, two entries (`bundler`, `github-actions`), directory `/`, `schedule.interval: weekly`, `labels: [dependencies]` (the owner has created the label), and a `minor-and-patch` group with `update-types: [minor, patch]`. No `ignore` entry. Dependabot rewrites both the SHA and the tag comment, which keeps the pin check green.

### D6. Existing specs

The red step changes `spec/ci_workflow_spec.rb` line 277 from `%r{actions/create-github-app-token@v3}` to `%r{actions/create-github-app-token@}`, and `spec/record_workflow_spec.rb` line 48 from `start_with?('actions/create-github-app-token@v3')` to `start_with?('actions/create-github-app-token@')`. Both match the action name only, so they pass before and after pinning. Both stay green throughout, so they are not part of the red count.

### D7. Spec layout and tags

| greeter-http path | Path here |
|---|---|
| `spec/bin/check_action_pins_spec.rb` | `spec/bin/check_action_pins_spec.rb` |
| `spec/workflows/dependabot_config_spec.rb` | `spec/workflows/dependabot_config_spec.rb` |
| `spec/workflows/security_ci_spec.rb` | `spec/workflows/security_ci_spec.rb` (no `cd.yml`, no `bin/security-scan`, no deploy-dispatch example) |
| `spec/security/advisory_scan_spec.rb` | `spec/security/advisory_scan_spec.rb` |
| `spec/fixtures/action_pins/*`, `spec/fixtures/advisory/*` | same paths; `major_only.yml` becomes the major-tag-rejected fixture, `acceptance_refs.yml` is not copied |

Each example carries `requirement:` and `scenario:` metadata using the slugs of the delta headings. `dependency-scanning` is a tooling capability under `.kiro/steering/scenario-traceability.md`: RSpec only, no Cucumber scenarios, and no edit to the channel-behaviour list. The new specs and fixtures need RuboCop-clean files and, if the example blocks exceed `RSpec/ExampleLength` or `RSpec/MultipleExpectations`, the repo's existing `.rubocop.yml` exclusion lists are the place to extend; confirm at apply time instead of guessing now.

## Accepted risks

**Channels call `gate.yml@v0.2.2`.** A channel's release workflow runs the suite's `gate.yml` at the suite tag it pins. The SHA-pinned `gate.yml` from this change therefore reaches a channel only when that channel re-pins to a new suite tag that contains it (Phase 9: re-pin to `v1.0.0`). Until then channels run the unpinned `gate.yml` inside `v0.2.2`. This is accepted. The `suite-tags` ruleset protects `v*` tags, so the content behind `v0.2.2` cannot be moved or deleted, and the unpinned actions it uses are reached only through a tag the owner controls.

## Security review (.kiro/steering/security-review.md)

| # | Item | Finding | Result |
|---|---|---|---|
| 1 | OWASP API Top 10, handler, input reflection, error leakage, log injection | No handler or endpoint is added or changed. | N/A |
| 2 | IAM scope | `security` has `permissions: {contents: read}` and mints no token. Top-level permissions stay `contents: read`. Dependabot PRs get no secrets; `rspec`, `lint` and `security` need none. | OK |
| 3 | Dependency confusion on greeter-core | The Gemfile has one `source 'https://rubygems.org'` and no `greeter-core` gem; the suite is black-box. Dependabot adds no new source. | OK |
| 4 | New tooling sending traffic to a deployed stage | `bundle-audit --update` fetches ruby-advisory-db from github.com only. It sends nothing to a stage, so `X-Greeter-Synthetic` does not apply, and nothing targets prod. | OK |
| 5 | New tokens or secrets | None. The pin check, pinact and bundle-audit use no token. | OK |
| 6 | Telemetry, raw guest names | None added. | N/A |
| 7 | Third-party actions pinned to SHAs with the tag in a comment | Delivered by this change for `ci.yml`, `gate.yml` and `record.yml`, and enforced by `lint` after it. The `go install ...@v5.0.2` of pinact is a Go module tag, verified by the Go checksum database, not a SHA. | Accepted |
| 8 | Event payloads as data | No `${{` in `security` `run:` (asserted by the job example). Existing `run:` steps are not changed. | OK |
| 9 | `actions/setup-go` with `go-version: stable` floats | The Go toolchain that builds pinact is not pinned. Same choice as the other three repos. | Accepted |
| 10 | `pinact --no-api` checks form, not that a tag matches its SHA | A wrong SHA/tag pairing is caught only when the owner runs pinact with the API, and by review of Dependabot PRs. | Accepted |
| 11 | `bundle-audit --update` trusts the ruby-advisory-db repository at run time | A compromised database could hide an advisory (no false pass of a gem, but a missed finding) or fail CI. Same trade-off as the other repos; CI fails closed on a fetch error. | Accepted |
| 12 | `gate.yml@v0.2.2` reaches channels unpinned until they re-pin | See Accepted risks. | Accepted |

No finding blocks the change.

## Risks / Trade-offs

- [A future advisory fails `Security Test`] → Bump the gem; never add `--ignore` or `.bundler-audit.yml`. The owner confirmed `bundle-audit check` on main bdfa3cf prints "No vulnerabilities found", so the first run is expected green.
- [`Security Test` is not a required check] → The ruleset is outside this change; the owner decides.
- [Dependabot opens a burst of action-bump PRs on its first weekly run] → Minor and patch updates are grouped, so each ecosystem opens at most one grouped PR plus any major bumps.
## Decisions from the owner

- `Gemfile.lock` has no known advisory (`bundle-audit check` on main bdfa3cf: "No vulnerabilities found"). No `--ignore`, no `.bundler-audit.yml`.
- `.talismanrc` is not edited by this change. The owner refreshes its checksums at commit time.
- Dropping the suite-tag branch, the acceptance scenario and the Dependabot ignore entry is confirmed. `MAJOR_ONLY` stays empty.
- The task 3.4 clause mutation proofs stay.
- Every "0 failures" check uses CI's command, `bundle exec rspec --exclude-pattern 'spec/drivers/**/*_spec.rb'`. The CI `drivers` job covers `spec/drivers`, so local driver failures (no real channel here) are not part of this change's checks.
