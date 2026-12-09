# Spec Delta

## ADDED Requirements

### Requirement: The candidate launcher runs the candidate in its own bundle

The launcher the gate writes for an artifact channel's candidate SHALL run the
candidate in the candidate's own bundle, whatever Bundler or Ruby environment
the caller holds. It SHALL NOT pass the caller's Bundler or Ruby load settings
to the candidate, and it SHALL NOT modify a lockfile the caller's environment
names.

#### Scenario: Launched from inside the suite's bundle exec

- **WHEN** the launcher is run with `BUNDLE_GEMFILE`, `BUNDLE_LOCKFILE`, `BUNDLE_PATH`, `BUNDLE_BIN`, `BUNDLE_BIN_PATH`, `BUNDLER_SETUP`, `BUNDLER_VERSION`, `RUBYOPT` and `RUBYLIB` set by the caller

- **THEN** the candidate process sees none of the caller's values for those variables, `BUNDLE_GEMFILE` and `BUNDLE_LOCKFILE`, where set, name the candidate's own `Gemfile` and `Gemfile.lock`, and it still sees the `GEM_HOME` and `GEM_PATH` captured when the candidate was installed

#### Scenario: A lockfile named by the caller's environment is left unchanged

- **WHEN** the launcher is run with `BUNDLE_LOCKFILE` naming a lockfile that does not match the candidate's Gemfile

- **THEN** the launch exits 0 and that lockfile is byte-for-byte unchanged
