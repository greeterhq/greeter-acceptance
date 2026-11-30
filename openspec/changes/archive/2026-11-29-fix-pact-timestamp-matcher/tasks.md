# Tasks

The fix is in `spec/pact/providers/greeter_http_spec.rb`, which the
`protect-tests-during-apply` hook (`bin/guard-test-edits`) blocks. **The
maintainer keeps the guard open for that file during apply** (creates
`tmp/allow-test-edits` before group 1 and removes it after group 2). The agent
edits no other file under `spec/` or `features/`, and does not create the
override itself.

## 1. Red tests

- [x] 1.1 In the "the written pact" group of `spec/pact/providers/greeter_http_spec.rb`, add an example for scenario "Every response regex accepts its own example" (requirement `response-regex-matchers-accept-their-own-example`): pair every `regex` matcher from the `body` and `header` rules of each response with the example value the pact holds at that path or header, and expect `\A(?:regex)\z` to accept it. Run `bundle exec rspec -t pact spec/pact/providers`; verify it fails on `$.greeted_at` only (expectation failure, not a syntax error or `NameError`).
- [x] 1.2 In the same group, add an example for scenario "The greeted_at pattern accepts UTC and offset timestamps": expect one `regex` rule on `$.greeted_at` per success response that fully matches `2026-01-01T12:00:00Z`, `2026-01-01T12:00:00.123Z` and `2026-01-01T12:00:00+01:00` and does not match `2026-01-01` or `12:00:00Z`. Run the same command; verify it fails on the `Z` sample against the current matcher. Tag it with `requirement:` and `scenario:` slugs like its neighbours.
- [x] 1.3 Make the guard match the provider's whole-value semantics (design.md, Security considerations 1): in the examples of 1.1 and 1.2, evaluate each regex as `Regexp.new("\\A(?:#{regex})\\z")` and add `"2026-01-01T12:00:00Z\n"` to the strings `$.greeted_at` must not match. Verify both examples are red against the current pact and green after group 2.
- [x] 1.4 Show both examples red in the session before moving on, and commit them as a failing-test commit if the maintainer asks for one (repo rule: failing test committed before the implementation).

## 2. Fix the matcher and bump the version

- [x] 2.1 In `spec/pact/providers/greeter_http_spec.rb`, add `TIMESTAMP_PATTERN = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})$/` to `GreeterHttpPact` and replace `match_iso8601('2026-01-01T12:00:00Z')` in `greeted_body` with `match_regex(GreeterHttpPact::TIMESTAMP_PATTERN, '2026-01-01T12:00:00Z')`. Verify `bundle exec rspec -t pact spec/pact/providers` is green, and that `pacts/greeter-acceptance-greeter-http.json` holds `"match": "regex"` on `$.greeted_at` with `regex` equal to the pattern source.
- [x] 2.2 The maintainer removes `tmp/allow-test-edits`. In `lib/greeter_acceptance/version.rb` set `VERSION = '0.4.1'` (no other file under `lib/`). Verify `ruby -Ilib -rgreeter_acceptance/version -e 'print GreeterAcceptance::VERSION'` prints `0.4.1`, and `bundle exec rspec` stays green, including `spec/ci_workflow_spec.rb`'s tag check.
- [x] 2.3 Verify the diff touches only `spec/pact/providers/greeter_http_spec.rb` and `lib/greeter_acceptance/version.rb` outside `openspec/`, and nothing in greeter-core, greeter-cli or greeter-http.

## 3. Verify and docs

- [x] 3.1 Run `GREETER_CHANNEL=cli bundle exec cucumber` and `GREETER_CHANNEL=http bundle exec cucumber` (the http run needs `GREETER_BASE_URL`); verify both pass and `tmp/traceability.json` validates against `docs/traceability-schema.md` with `suite_version` `v0.4.1`.
- [x] 3.2 Run `bundle exec rspec`, `bundle exec rubocop` and `openspec validate fix-pact-timestamp-matcher --strict --no-interactive`; verify all pass.
- [x] 3.3 Check `README.md` for text that names the greeted_at matcher or the suite version; verify nothing stale remains (update only if it does).

## Workflow follow-up

- After merge to main, tag `v0.4.1` so `pact-publish` publishes the fixed pact and records stage and prod in place of v0.4.0.
- Before pushing the tag, have greeter-http verify the main-branch pact from the broker, so prod is recorded only with a pact the provider accepts.
- Archive the change after the project's review requirements are satisfied.
