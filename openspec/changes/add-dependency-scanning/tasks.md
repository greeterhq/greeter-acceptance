# Tasks

## 1. Red tests

The owner opens the test guard before this group and closes it before group 2. Never run `tests-open` or `tests-close`, never commit. Every new example carries `requirement:` and `scenario:` from `specs/dependency-scanning/spec.md`. Copy and adapt greeter-http's files; do not write a SHA or tag comment by hand.

- [x] 1.0 Baseline on the current tree, before any test is written, with CI's command: `bundle exec rspec --exclude-pattern 'spec/drivers/**/*_spec.rb'`. Baseline summary line: `299 examples, 1 failure`. The one failure is `spec/trace_check_spec.rb:159`, which already fails because this change's delta has requirements with no tagged example. It is the ninth red. Verify: the line is recorded here.
- [x] 1.1 Copy `spec/fixtures/advisory/` (rack 2.0.7 `Gemfile.lock` and `db/gems/rack/CVE-2019-16782.yml`) from greeter-http unchanged, and write `spec/security/advisory_scan_spec.rb` for "Advisory in the lockfile fails and is named". Verify: `bundle exec rspec spec/security/advisory_scan_spec.rb` passes with no network. This example is green on arrival; task 1.8 proves it can fail.
- [x] 1.2 Copy the `spec/fixtures/action_pins/` fixtures `tag_only.yml`, `sha_without_comment.yml` and `short_sha.yml`. Add `major_tag.yml` (adapted from `major_only.yml`: `actions/checkout@<40 hex> # v5`). Do not copy `acceptance_refs.yml`. Verify: files exist, and no fixture name ends in `_spec.rb`.
- [x] 1.3 Write `spec/bin/check_action_pins_spec.rb` with three examples for "Tag-only action fails the pin check", "SHA without an exact tag comment fails the pin check" and "A major tag comment is not accepted". Verify: `bundle exec rspec spec/bin/check_action_pins_spec.rb` fails with expectation failures (the script does not exist, so its output lacks the file, line and action), not a `NameError` or syntax error.
- [x] 1.4 Write `spec/workflows/security_ci_spec.rb` with three examples for "Security Test job audits the committed lockfile with no bypass", "Workflows in this repo pin every action" and "Lint job installs and runs pinact". Use `CI_WORKFLOW` to override the `ci.yml` path. The lint example expects `pinact run --fix=false --no-api` with no `-e`. Drop greeter-http's `cd.yml`, `bin/security-scan` and deploy-dispatch parts. Verify: all three fail with expectation failures (no job named "Security Test", pin problems reported, no setup-go step).
- [x] 1.5 Write `spec/workflows/dependabot_config_spec.rb` with two examples for "Both ecosystems update weekly" and "Minor and patch updates are grouped and labelled". Use `DEPENDABOT_CONFIG` to override the path. Drop the ignore example. Verify: both fail with ".github/dependabot.yml is missing".
- [x] 1.6 In the same red step, change `spec/ci_workflow_spec.rb` line 277 and `spec/record_workflow_spec.rb` line 48 to match `actions/create-github-app-token@` instead of `...@v3` (design.md D6). Verify: `bundle exec rspec spec/ci_workflow_spec.rb spec/record_workflow_spec.rb` is green before and after the change.
- [x] 1.7 Run CI's command, `bundle exec rspec --exclude-pattern 'spec/drivers/**/*_spec.rb'`, and `bundle exec rubocop`, and keep the output for the PR. Verify: 9 examples are red against the baseline: `spec/trace_check_spec.rb:159` (red in 1.0, green once 1.1 to 1.5 tag every slug) and the 8 new examples (1.3: 3, 1.4: 3, 1.5: 2), which stay red until groups 2 and 3, each for the expected reason, the advisory example and the rest of the suite pass, and RuboCop is clean for the new spec files.
- [x] 1.8 Mutation proof for the green-on-arrival advisory example. Copy `spec/fixtures/advisory` to a temporary directory, change the locked rack to `2.0.8` in the copy, and run `ADVISORY_FIXTURE=<copy> bundle exec rspec spec/security/advisory_scan_spec.rb`. Verify: it fails because bundle-audit exits 0 and prints no `CVE-2019-16782`; the original fixture is unchanged (`git diff --stat spec/fixtures/advisory` is empty) and the example is green again without the variable.
- [ ] 1.9 Hand the red tests to the owner to commit. Verify: `bundle exec rspec spec/trace_check_spec.rb` and the repo's trace check report no unknown `requirement:` or `scenario:` slug.

## 2. Pin check script

The guard is closed from here. Do not edit `spec/` or `features/`.

- [ ] 2.1 Copy `bin/check-action-pins` from greeter-http, executable, with `MAJOR_ONLY` and its comment regex removed and the greeter-acceptance suite-tag branch removed (design.md D3). Update the header comment to say no action is exempt. Verify: the three examples from 1.3 pass, and `bin/check-action-pins` with no arguments exits 2.
- [ ] 2.2 Mutation-check the script outside the repo: on a temporary copy of `ci.yml`, run it and confirm it reports every current tag-only line with `FILE:LINE: ACTION: reason`. Verify: it exits 1 on the unpinned workflows now in the repo, which is the expected state before group 4.

## 3. CI jobs and Dependabot

- [ ] 3.1 Add the `security` job to `.github/workflows/ci.yml` as in design.md D1 (name "Security Test", no `needs`, no `if`, no `continue-on-error`, `permissions: {contents: read}`, checkout, setup-ruby with `bundler-cache: true`, `bundle exec bundle-audit check --update`). Add it to the header comment and diagram. Verify: the "Security Test job audits the committed lockfile with no bypass" example passes.
- [ ] 3.2 Add the pinact steps to the `lint` job (design.md D4): `actions/setup-go@v6` with `go-version: stable`, the `go install` and `$GITHUB_PATH` step, and `pinact run --fix=false --no-api`. Leave `uses:` unpinned for the owner's pinact run. Verify: the "Lint job installs and runs pinact" example passes.
- [ ] 3.3 Add `.github/dependabot.yml` (design.md D5). Verify: both examples from 1.5 pass.
- [ ] 3.4 Mutation proof for the job example: for each clause, run `CI_WORKFLOW=<copy> bundle exec rspec spec/workflows/security_ci_spec.rb` on a temporary copy of `ci.yml` with one change: `--ignore` in the audit step, `continue-on-error: true` on the job, `continue-on-error` on a step, an `if:` on the job, `needs: lint`, a `${{` in the `run:`, and `.bundler-audit.yml` staged in a throwaway clone. Verify: each copy fails the example and the real `ci.yml` still passes.

## 4. Pin the actions (owner runs pinact)

- [ ] 4.1 Ask the owner to run the `pinact` task over `.github/workflows/`. Do not run it, and do not write a SHA or tag comment by hand. Verify: `git diff` shows every `uses:` in `ci.yml`, `gate.yml` and `record.yml`, including the new `setup-go`, as a 40-character SHA with a `# vX.Y.Z` comment.
- [ ] 4.2 Run `bin/check-action-pins .github/workflows/*.yml`. Verify: it exits 0 with no output, and "Workflows in this repo pin every action" passes. Any remaining line goes back to the owner, not into a hand edit.
- [ ] 4.3 Run `bundle exec rspec spec/ci_workflow_spec.rb spec/record_workflow_spec.rb spec/workflows`. Verify: the two edited existing examples and the gate workflow examples are still green on the pinned workflows.

## 5. Verify and docs

- [ ] 5.1 Run `bundle exec rspec --exclude-pattern 'spec/drivers/**/*_spec.rb'` (CI's command) and `bundle exec rubocop`. Verify: 0 failures, and the 9 red examples from 1.7 are green, including `spec/trace_check_spec.rb:159`.
- [ ] 5.2 Run `GREETER_CHANNEL=cli bundle exec cucumber` and `GREETER_CHANNEL=http bundle exec cucumber` (http with its `GREETER_BASE_URL`), and check `tmp/traceability.json` against `docs/traceability-schema.md`. Verify: results match the pre-change run; no feature or step file changed.
- [ ] 5.3 Run `bundle exec bundle-audit check --update` locally and `pinact run --fix=false --no-api` (owner) before pushing. Verify: both exit 0. If bundle-audit reports an advisory, stop and report it; do not add `--ignore` or `.bundler-audit.yml`.
- [ ] 5.4 Run `openspec validate add-dependency-scanning --strict --no-interactive` and `openspec validate --all --strict --no-interactive`. Verify: both pass.
- [ ] 5.5 Check that `.bundler-audit.yml` is untracked and `Gemfile.lock` is tracked (`git ls-files`). Verify: matches the spec.
- [ ] 5.6 Write the PR description with: the red output from 1.7, the mutation proofs from 1.8 and 3.4, the pinact result from 4.1 and 5.3, and the URLs of the first green CI runs (push and pull_request, and the first schedule run when it happens). Verify: the description contains all four items.
- [ ] 5.7 State in the PR description that Phase 9 re-pins channels to `v1.0.0`, so the pinned `gate.yml` reaches them (design.md, Accepted risks). Do not edit `.talismanrc`; the owner refreshes it at commit time. Verify: the PR description says so.

## Workflow follow-up

- The owner commits the red tests, the implementation and the pinact result, and opens the PR.
- Archive the change after the first green CI run on the PR.
