# Design

## Context

- `match_iso8601` in pact-ruby v2 serialises the Ruby `Regexp` with `to_s`,
  which yields `(?i-mx:...)` and an unanchored pattern with no `Z` branch. The
  Rust verifier matches the whole value, so `2026-11-29T20:54:29Z` fails.
- The consumer spec never sees this. The mock server does not apply response
  matchers, so only a check of the written pact can catch it.
- The version header matchers already use `match_regex(VERSION_PATTERN, ...)`
  with a `^...$` pattern and verify correctly. The fix copies that approach.
- `spec/pact/providers/greeter_http_spec.rb` is under `spec/`, which the
  `protect-tests-during-apply` hook (`bin/guard-test-edits`) blocks unless
  `tmp/allow-test-edits` exists.

## Goals / Non-Goals

**Goals:**
- A written pact whose `$.greeted_at` rule the Rust verifier accepts for UTC,
  fractional-second and offset timestamps.
- A guard in "the written pact" group that fails on any unanchored or
  group-bearing response regex, so the next `match_*` helper that writes a Ruby
  `Regexp#to_s` is caught here.

**Non-Goals:**
- No port, driver or composition-root change, so there are no method
  signatures to show: the port is identical before and after.
- No Rust verifier in this repo's tests. The examples evaluate the written
  regex in Ruby.

## Decisions

1. **`match_regex` with an explicit pattern, not `match_iso8601`.**
   `TIMESTAMP_PATTERN = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})$/`
   sits beside `VERSION_PATTERN` in `GreeterHttpPact`, with example value
   `2026-01-01T12:00:00Z`. `match_regex` writes `Regexp#source`, so there is no
   `(?i-mx:` wrapper. Alternative: keep `match_iso8601` and post-process the
   pact file. Rejected: it hides the defect in a build step and the pact in the
   repo would not be what CI publishes.
2. **Capturing groups stay, `(?` groups go.** The timestamp pattern needs
   `(\.\d+)?` and `(Z|...)`. The rule bans only `(?`, which covers inline flags
   and non-capturing groups, the forms the Rust regex crate reads differently
   from Ruby when they come from `Regexp#to_s`.
3. **Guard reads the written pact, in the existing "the written pact" group.**
   New examples collect every `regex` matcher from `body` and `header` rules of
   every response, using the existing `matchers`/`matching_rules` helpers
   extended to enumerate paths. The `$.greeted_at` example checks the
   `regex` against the five sample strings with `Regexp.new(regex).match?`, where
   "fully matches" means `match?` is true and the anchors hold. Alternative: a
   separate unit spec for the constant only. Rejected: it would pass while the
   pact still carried the old matcher.
4. **Version bump 0.4.0 to 0.4.1, `version.rb` only.** Every consumer of the
   version (`bin/merge-ledger`, `features/support/hooks.rb`, `record.yml`'s tag
   check, `ci_workflow_spec.rb`) reads `GreeterAcceptance::VERSION`. The only
   `0.4.0` literal outside `lib/` is the generated `tmp/traceability.json`,
   which is not tracked input. Patch, not minor: no scenario or port changes.

## Risks / Trade-offs

- [Examples go red only on the written pact, not on the matcher alone] →
  Red tests are written first and run against the current spec file, which
  still calls `match_iso8601`; they fail on the unanchored `(?i-mx:` regex.
- [The Ruby check approximates the Rust verifier] → The pattern avoids
  constructs whose meaning differs between the two engines, and the `(?` ban
  enforces that.
- [v0.4.0 stays recorded until v0.4.1 is tagged] → Tag v0.4.1 on main right
  after merge. Tag publishing records stage and prod for the new version.
- [Editing `spec/` during apply is blocked by the guard] → See tasks.md: the
  maintainer keeps the guard open for that one file.

## Security considerations

Reviewed for the change as planned: one matcher in a test file and a version
constant. No new input, dependency, secret, network call or workflow change.

1. **Ruby and Rust read `^` and `$` differently (low, needs code).** In Ruby
   they match at line boundaries, so `2026-01-01T12:00:00Z\nx` matches
   `TIMESTAMP_PATTERN`. The Rust verifier matches the whole value, so it
   rejects it. A guard that calls `Regexp.new(source).match?` would accept a
   value the provider side rejects, and would pass a pattern that is looser
   than the contract. Mitigation: the guard evaluates each regex wrapped as
   `\A(?:source)\z` and includes `"2026-01-01T12:00:00Z\n"` among the strings
   that must not match. Task 1.3.
2. **Regex denial of service (none).** The pattern has no nested or
   overlapping quantifiers (`(\.\d+)?` and one alternati   overlapping quan  engine runs in linear time. No action.
3. **Test guard covers only the editor tools (observation, no change here).**
   `bin/guard-test-edits` is hooked on `fs_write|str_replace|fs_append`, so a
   shell command can still write under `spec/`, and `tmp/allow-test-edits` stays
   open until someone deletes it. Mitigation within this change: tasks.md has the
   maintainer remove the file after group 2 and task 2.3 checks the diff for
   unexpected files. Hardening the hook is a separate change.
4. **Release records the pact in prod before the provider verifies it
   (process, no code).** Tag v0.4.1 publishes and records stage and prod in
   one run, and the earlier pact was never verifiable. A matcher that is wrong
   again would reach prod the same way.    again would reach prod the same way.    again would reach prod the same way. b   again would reach prod the saes
   the tag. Listed in tasks.md follow-up.
5. **No secrets or personal data (none).** The pact holds the fixed sample
   `ada` and a fixed timestamp. The broker token path is untouched.
