## Context

`bin/cli-release install DIR --launcher FILE` runs `bundle install` in the
candidate with `CLEAN_ENV`, then writes a shell launcher. `CliDriver` runs the
launcher through `GREETER_CLI_CMD`. When the suite runs under `bundle exec`,
Bundler 4.0.22 puts these in the environment: `BUNDLE_GEMFILE`,
`BUNDLE_LOCKFILE`, `BUNDLE_BIN_PATH`, `BUNDLER_SETUP`, `BUNDLER_VERSION`,
`RUBYOPT` and `RUBYLIB`. The launcher's `unset` line covers only
`BUNDLE_GEMFILE`, `BUNDLE_PATH`, `BUNDLE_BIN`, `RUBYOPT`, `GEM_HOME` and
`GEM_PATH`. The rest reach `exec bundle exec ruby exe/greeter`. With
`BUNDLE_LOCKFILE` set, the candidate's Bundler resolves against the suite's
`Gemfile.lock` and rewrites it. The CLI then exits non-zero and the driver
reports `:infrastructure_error`.

## Goals / Non-Goals

**Goals:**

- The candidate process sees none of the caller's values for the variables in
  scenario 1, and still sees the install-time `GEM_HOME` and `GEM_PATH`.
- A launch leaves a lockfile named by the caller's `BUNDLE_LOCKFILE`
  byte-for-byte unchanged.

**Non-Goals:** see the proposal.

## Port methods

No port change. `GreeterDriver` keeps its current signatures (`channel`,
`capabilities`, `supports?`, `greet`, `count_for`, `last_error`,
`last_native_error`, `native_idiom_for?`, `build_info`). No driver changes.

## Decisions

### Unset the variables in the launcher, not in the driver

The launcher is the boundary between the suite's bundle and the candidate's.
Unsetting there protects every caller of the launcher, including record mode
and the gate, and keeps `CliDriver` free of Bundler knowledge. The architecture
rules also keep environment idioms out of steps and the port.

The `unset` line becomes:

```sh
unset BUNDLE_GEMFILE BUNDLE_LOCKFILE BUNDLE_PATH BUNDLE_BIN BUNDLE_BIN_PATH \
      BUNDLER_SETUP BUNDLER_VERSION RUBYOPT RUBYLIB GEM_HOME GEM_PATH
```

The `export GEM_HOME=...` and `export GEM_PATH=...` lines that follow are
unchanged, so the candidate gets the values captured at install time.

### Explicit list, not `unset $(env | grep ^BUNDLE)`

A pattern would also clear `BUNDLE_FROZEN` and any `BUNDLE_*` setting a
caller set on purpose, and would hide which variables matter. An explicit list
is reviewable and matches the style of `CLEAN_ENV`. The cost is that a future
Bundler variable needs a new entry; the spec scenario names the list, so the
test fails loudly when the list and the requirement disagree.

### Test by running the launcher, not by reading its text

Asserting on the launcher's source would pass even if a variable were
re-exported later in the script. The test runs the launcher and inspects what a
child process sees.

## Test design

The examples go in `spec/cli_release_spec.rb`, in a new `describe` block next
to the `install` examples. They are tagged with
`requirement: 'the-candidate-launcher-runs-the-candidate-in-its-own-bundle'`
and a `scenario:` slug for each spec scenario, as the existing install examples
are:

- `launched-from-inside-the-suite-s-bundle-exec`
- `a-lockfile-named-by-the-caller-s-environment-is-left-unchanged`

- Candidate: tmp dir, Gemfile "source 'https://rubygems.org'\ngem 'json'\n",
  locked offline with `bundle lock --local` and the existing `bundler_env`
  pattern. json is a default gem, so no network is needed. If it cannot be
  locked offline, stop and tell the user. Offline locking leaves json's
  checksum empty, which frozen install refuses, so the CHECKSUMS section is
  removed from the candidate's Gemfile.lock after locking; a lockfile without
  a CHECKSUMS section is accepted. `exe/greeter` prints a JSON object
  of the nine variables plus `GEM_HOME` and `GEM_PATH` (missing ones as null).
- `BUNDLER_SETUP` sentinel: RubyGems requires the file `BUNDLER_SETUP` names
  at startup, so the before block writes a real file at
  `File.join(dir, 'caller-sentinel-bundler-setup.rb')` containing only
  "# caller-sentinel\n". The `BUNDLER_SETUP` value stays
  `caller_sentinel('bundler-setup')`, without the `.rb`.
- `GEM_HOME` and `GEM_PATH`: set them to `Gem.dir` and
  `Gem.path.join(File::PATH_SEPARATOR)` around `CliRelease.install`, restore
  them in an `ensure` block, and assert the candidate sees those exact values.
  Do not use fake paths; `bundle` must still find itself.
- Decoy: a sibling tmp dir whose Gemfile is only the source line, locked with
  `bundle lock` and `bundler_env`. It does not match the candidate's Gemfile.
- Scenario 1 caller values: `BUNDLE_GEMFILE` = decoy Gemfile,
  `BUNDLE_LOCKFILE` = decoy Gemfile.lock, and `BUNDLE_PATH`, `BUNDLE_BIN`,
  `BUNDLE_BIN_PATH`, `BUNDLER_SETUP` and `RUBYLIB` = paths under the tmp dir
  that contain "caller-sentinel". `RUBYOPT` = "-I<tmp>/caller-sentinel-rubyopt".
  `BUNDLER_VERSION` = `Bundler::VERSION`, because a fake version stops bundle
  before the candidate runs. Assert that no printed value contains
  "caller-sentinel" or the decoy dir, and that `BUNDLE_GEMFILE` and
  `BUNDLE_LOCKFILE`, where set, equal the candidate's own paths. Bundler on
  the Linux CI runner leaves one of them unset; an unset variable carries no
  caller value.
- Scenario 2: read the decoy lockfile bytes, run the launcher with
  `BUNDLE_LOCKFILE` set to it, and assert exit 0 and identical bytes.
- Red for the right reason: against today's launcher, scenario 1 fails on a
  leaked caller-sentinel or decoy value, and scenario 2 fails because the bytes
  changed or the exit was non-zero. Not on a load or syntax error.

## Risks / Trade-offs

- **A fixture variable is cleared by the test harness itself.** `bundle exec
  rspec` already sets some of these variables. The examples pass each variable
  explicitly in the launcher's environment, so they do not depend on what the
  outer run provides.
- **Bundler version drift.** The list reflects Bundler 4.0.22. A later version
  may add variables; the symptom would be the same failure in CI. Accepted;
  the requirement lists the variables so a change is a deliberate spec edit.
- **Local verification touches the working tree.** The check that
  `spec/drivers/cli_driver_spec.rb` leaves `git status --short` empty exists
  because the bug rewrites `Gemfile.lock` in place.

## Migration Plan

Merge the change. Rebase Dependabot PR #18 and confirm "Driver contract (cli)"
passes. Roll back by reverting the commit; nothing else depends on it.

## Open Questions

None.
