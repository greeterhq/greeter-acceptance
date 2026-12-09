## Why

`CliRelease.launcher_script` in `bin/cli-release` writes the launcher that runs
an artifact channel's candidate. The launcher unsets only `BUNDLE_GEMFILE`,
`BUNDLE_PATH`, `BUNDLE_BIN`, `RUBYOPT`, `GEM_HOME` and `GEM_PATH`. When the
suite runs under `bundle exec`, Bundler 4.0.22 also sets `BUNDLE_LOCKFILE` (to
the suite's `Gemfile.lock`), `BUNDLE_BIN_PATH`, `BUNDLER_SETUP`,
`BUNDLER_VERSION` and `RUBYLIB`. These reach the candidate's own
`bundle exec`, which then resolves the candidate's Gemfile against the suite's
`Gemfile.lock` and rewrites that file.

In CI, Dependabot PR #18 (json 3.2.0, prism 2.2.0, rubocop 1.93.0) makes the
CLI exit non-zero, so "Driver contract (cli)" reports `:infrastructure_error`.
`CLEAN_ENV` in the same file already clears `BUNDLE_LOCKFILE` for `install`;
the launcher does not.

## What Changes

- The launcher unsets every Bundler and Ruby variable the suite's
  `bundle exec` can leak into the candidate: `BUNDLE_GEMFILE`,
  `BUNDLE_LOCKFILE`, `BUNDLE_PATH`, `BUNDLE_BIN`, `BUNDLE_BIN_PATH`,
  `BUNDLER_SETUP`, `BUNDLER_VERSION`, `RUBYOPT` and `RUBYLIB`.
- The launcher still exports the `GEM_HOME` and `GEM_PATH` captured at install
  time.
- A launch no longer modifies a lockfile named by `BUNDLE_LOCKFILE` in the
  caller's environment.
- New requirement "The candidate launcher runs the candidate in its own bundle"
  in the `acceptance-gate` capability, with two scenarios.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `acceptance-gate`: adds the requirement "The candidate launcher runs the
  candidate in its own bundle". It sits next to "An artifact channel's
  candidate is installed exactly as locked".

`acceptance-gate` is a tooling capability. Its scenarios are verified by RSpec
examples in `spec/cli_release_spec.rb`, not by Cucumber scenarios.

## Impact

- Code: `bin/cli-release` (`CliRelease.launcher_script`) only.
- Tests: new examples in `spec/cli_release_spec.rb`.
- Semver: patch bump of this suite's tag. No scenario, port method or driver
  behaviour changes. No consumer repo needs to bump `ACCEPTANCE_REF` for
  correctness; consumers that pin a tag affected by the leak (any run of the
  artifact channel under `bundle exec` with a Bundler that sets these
  variables) pick up the fix by moving to the new tag.
- CI: unblocks Dependabot PR #18 once rebased onto the fix.

## Channels affected

- `cli`: the only artifact channel. Its candidate is started through the
  launcher, so the fix applies here.
- `http`: not affected. It is reached by URL and has no launcher.

## Non-goals

- No change to `CLEAN_ENV` or to how `install` runs.
- No change to `BUNDLE_FROZEN` handling in the launcher.
- No change to the `GreeterDriver` port, to any driver, or to any Cucumber
  feature.
- No change to greeter-core, greeter-cli or greeter-http. If the CLI still
  fails after this fix, the gap is described and the change stops there.
- No pin or downgrade of the Dependabot bumps in PR #18.
- No attempt to clear every variable Bundler might set in future versions; the
  list is the set observed with Bundler 4.0.22.
