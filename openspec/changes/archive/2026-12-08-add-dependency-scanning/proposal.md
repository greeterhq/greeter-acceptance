# Proposal

## Why

greeter-core, greeter-cli and greeter-http already fail CI on a gem advisory, pin every GitHub Action to a commit, and get weekly Dependabot updates. greeter-acceptance has none of this: `bundler-audit` is in the Gemfile but nothing runs it, and every action in `ci.yml`, `gate.yml` and `record.yml` is referenced by a moving tag (`@v5`, `@v1`). This repo also holds the ledger-writer and dispatch App tokens and publishes the reusable `gate.yml` that channels run, so a compromised action reaches more than this repo.

## What Changes

- Add a `Security Test` job (key `security`) to `.github/workflows/ci.yml` that runs `bundle exec bundle-audit check --update` against the tracked `Gemfile.lock`, with no bypass and no dependency on `lint`.
- Add `.github/dependabot.yml` for `bundler` and `github-actions`: weekly, minor and patch grouped, label `dependencies`.
- Add `bin/check-action-pins`, copied from greeter-http, and its spec fixtures. `MAJOR_ONLY` is an empty list here (see design.md), and the `greeterhq/greeter-acceptance` suite-tag branch is dropped because this repo calls no greeterhq action.
- Pin every `uses:` in `ci.yml`, `gate.yml` and `record.yml` to a 40-character SHA with the exact tag in a comment. The owner runs `pinact`; no SHA or comment is written by hand.
- Add a `pinact` step to the `lint` job (`setup-go`, `go install`, `$GITHUB_PATH`, `pinact run --fix=false --no-api`).
- Change two existing specs that find an action by its tag (`spec/ci_workflow_spec.rb` line 277, `spec/record_workflow_spec.rb` line 48) to match the action name only, so pinning does not break them.
- Record in design.md the accepted risk that channels call `gate.yml@v0.2.2`, and the security review.

## Capabilities

### New Capabilities
- `dependency-scanning`: CI fails on a known gem advisory, every GitHub Action is pinned to a commit, and Dependabot proposes updates for gems and actions. This is a tooling capability (verified by RSpec under `spec/`, no Cucumber scenarios).

### Modified Capabilities
None. No existing requirement changes. The two existing-spec edits above change how those examples find an action, not what they require.

## Channels affected

None. No `GreeterDriver` port method, driver, feature or step definition changes, and channel behaviour is untouched. Channels call `gate.yml@v0.2.2`, so they get the pinned `gate.yml` only when they re-pin to a new suite tag (design.md, Accepted risks).

## Semver impact

Tooling and workflow pins only: no scenario is added, stricter or removed and no port method changes. A patch bump of the suite tag is enough when the owner next tags. No consumer repo must bump `ACCEPTANCE_REF` because of this change; the re-pin to `v1.0.0` in Phase 9 picks up the pinned `gate.yml`.

## Non-goals

- Changing greeter-core, greeter-cli or greeter-http, or the pinact and dependabot setup there.
- A `bin/security-scan` script, Brakeman, cfn-lint or checkov. This repo has no Rails handler or IaC; only `bundle-audit` applies.
- Verifying offline or in CI that a comment tag resolves to its SHA (`pinact --no-api` and `bin/check-action-pins` check form only).
- Making `lint` or `Security Test` a required status check, or editing rulesets.
- Re-pinning channels to a new suite tag.

## Impact

- `.github/workflows/ci.yml`, `gate.yml`, `record.yml`; new `.github/dependabot.yml`.
- New `bin/check-action-pins`; new `spec/bin/check_action_pins_spec.rb`, `spec/workflows/security_ci_spec.rb`, `spec/workflows/dependabot_config_spec.rb`, `spec/security/advisory_scan_spec.rb`; new fixtures under `spec/fixtures/action_pins/` and `spec/fixtures/advisory/`.
- No change to `lib/`, `features/`, the Gemfile or `Gemfile.lock`.
