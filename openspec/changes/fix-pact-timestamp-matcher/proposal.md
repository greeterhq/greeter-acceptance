# Proposal

## Why

greeter-http's first provider verification (CI run 46309071802, provider
18b92fb) failed both success interactions on `$.greeted_at`:

```
Expected '2026-11-29T20:54:29Z' to match '(?i-mx:\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)*(.\d{2}:\d{2})*)'
```

pact-ruby v2's `match_iso8601` writes `ISO8601_REGEX` through `Regexp#to_s`.
That regex has no `Z` alternative, and the Rust verifier matches the whole
value, so a UTC timestamp ending in `Z` never matches. The `(?i-mx:...)` wrapper
is not the cause: `match_regex` writes the same form and the version headers
verified with it. The consumer spec passed because the mock server never applies
response matchers. Suite tag v0.4.0 (8553bee) is recorded in stage and prod
with this pact, so the fix needs a new tag, v0.4.1, to replace it.

## What Changes

- In `spec/pact/providers/greeter_http_spec.rb`, replace `match_iso8601` with
  `match_regex(GreeterHttpPact::TIMESTAMP_PATTERN, '2026-01-01T12:00:00Z')`,
  where `TIMESTAMP_PATTERN = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})$/`.
- Add red examples to the "the written pact" group that read the written pact:
  every response regex matcher, applied to the whole value (`\A(?:regex)\z`),
  accepts its own example, and the `$.greeted_at` regex fully matches
  `2026-01-01T12:00:00Z`, `2026-01-01T12:00:00.123Z` and
  `2026-01-01T12:00:00+01:00` and does not match `2026-01-01` or `12:00:00Z`.
- Bump `GreeterAcceptance::VERSION` to `0.4.1` in
  `lib/greeter_acceptance/version.rb`. Nothing else reads a literal version
  (`bin/merge-ledger`, `features/support/hooks.rb` and the record workflow read
  the constant), so no other file changes.
- Tighten the `pact-consumer` requirement for provider-chosen values: the
  `greeted_at` pattern accepts `Z` and numeric offsets.
- Leave the version-header and `message` matchers unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `pact-consumer`: the requirement "Provider-chosen values are matched by type
  or pattern" gains a precise `greeted_at` pattern with a scenario, and a new
  requirement says every response regex accepts its own example.

## Non-goals

- No change to greeter-core, greeter-cli or greeter-http. greeter-http's
  verification failure is described above; its next run against the v0.4.1
  pact is its own work.
- No change to the interactions, provider states, request matchers or the
  other response matchers (`count`, strings, version headers).
- No change under `lib/` except `version.rb`, and none to the port, drivers or
  composition root.
- No provider-side check of the pact in this repo. The mock server never
  applies response matchers, so the guard is a structural check of the written
  pact.

## Channels affected

None for behaviour. The `cli` and `http` channels run the same Cucumber
scenarios as before. Only the published HTTP consumer pact changes, and only its
`greeted_at` matcher. greeter-http is the provider that verifies it.

## Impact

- Semver: patch bump, v0.4.0 to v0.4.1. No scenario, port method or driver
  behaviour changes. A pact matcher that the provider could not satisfy becomes
  one it can.
- Consumer repos: none must bump `ACCEPTANCE_REF`, because the Cucumber features
  are unchanged. greeter-http picks up the new pact from the broker
  (the v0.4.1 tag records it in stage and prod in place of v0.4.0).
- Files: `spec/pact/providers/greeter_http_spec.rb` (guarded: the maintainer
  keeps the `protect-tests-during-apply` guard open for it during apply),
  `lib/greeter_acceptance/version.rb`.
- Release: after merge, tag v0.4.1 on main. The record workflow checks the tag
  against `GreeterAcceptance::VERSION`, then `pact-publish` publishes and
  records the deployment.
