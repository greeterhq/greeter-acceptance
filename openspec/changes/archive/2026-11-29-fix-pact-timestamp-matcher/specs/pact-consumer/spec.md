## MODIFIED Requirements

### Requirement: Provider-chosen values are matched by type or pattern
The pact SHALL match `count` with an integer matcher, `greeted_at` with a
timestamp pattern that accepts a `Z` or numeric-offset ending, the version
headers with `^\d+\.\d+\.\d+$`, and the other provider-chosen strings by type,
so provider verification fails when one of these fields is renamed, removed or
retyped, and passes on any other value.

#### Scenario: Count is expected as an integer
- **WHEN** the pact file written by the pact run is read
- **THEN** each success response body has a `count` key and an integer matching rule on `$.count`, and no matching rule or body value pins an exact `count`, `greeted_at` or version
- Maps to: `spec/pact/providers/greeter_http_spec.rb`

#### Scenario: The greeted_at pattern accepts UTC and offset timestamps
- **WHEN** the pact file written by the pact run is read
- **THEN** each success response has exactly one regex rule on `$.greeted_at`, and that regex fully matches `2026-01-01T12:00:00Z`, `2026-01-01T12:00:00.123Z` and `2026-01-01T12:00:00+01:00`, and does not match `2026-01-01` or `12:00:00Z`
- Maps to: `spec/pact/providers/greeter_http_spec.rb`

## ADDED Requirements

### Requirement: Response regex matchers accept their own example
Every regex matcher the pact writes for a response, in the body or in a header,
SHALL accept the example value the pact holds for it when applied to the whole
value (`\A(?:regex)\z`), so the provider verifier, which matches the whole
value, accepts what the consumer spec recorded.

#### Scenario: Every response regex accepts its own example
- **WHEN** the pact file written by the pact run is read
- **THEN** every regex matcher in every response body and header rule, applied to the whole value as `\A(?:regex)\z`, accepts the example value the pact holds at that path or header
- Maps to: `spec/pact/providers/greeter_http_spec.rb`
