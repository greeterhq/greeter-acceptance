## 1. Red tests

- [ ] 1.1 In `spec/cli_release_spec.rb`, add examples for scenario "Launched
  from inside the suite's bundle exec". Candidate: tmp dir, source-only
  Gemfile, locked with the `bundler_env` pattern, `exe/greeter` printing a
  JSON object of the nine variables plus `GEM_HOME` and `GEM_PATH` (missing
  ones as null). Set `GEM_HOME` and `GEM_PATH` to `Gem.dir` and
  `Gem.path.join(File::PATH_SEPARATOR)` around `CliRelease.install`, restoring
  them in an `ensure` block. Decoy: sibling tmp dir with the source line plus
  `gem 'bundler'`, locked with `bundle lock --local` and `bundler_env`; if it
  cannot be locked offline, stop and tell the user. Run the launcher with
  `BUNDLE_GEMFILE` and `BUNDLE_LOCKFILE` at the decoy, `BUNDLER_VERSION` =
  `Bundler::VERSION`, `RUBYOPT` = "-I<tmp>/caller-sentinel-rubyopt", and the
  rest at "caller-sentinel" paths. Assert no printed value contains
  "caller-sentinel" or the decoy dir, `BUNDLE_GEMFILE` and `BUNDLE_LOCKFILE`
  equal the candidate's own paths, and `GEM_HOME` and `GEM_PATH` equal the
  install-time values. Tag with `requirement:` and `scenario:` slugs matching
  the spec delta. Written while the user opens the test guard. Show it red for
  the right reason: a leaked caller-sentinel or decoy value, not a load or
  syntax error.
- [ ] 1.2 In the same file, add the example for scenario "A lockfile named by
  the caller's environment is left unchanged": read the decoy lockfile bytes,
  run the launcher with `BUNDLE_LOCKFILE` set to it, and assert exit 0 and
  identical bytes. Same tagging. Show it red for the right reason: changed
  bytes or a non-zero exit, not a load or syntax error.

## 2. Implementation

- [ ] 2.1 In `bin/cli-release`, make `CliRelease.launcher_script` unset every
  variable in scenario 1: `BUNDLE_GEMFILE`, `BUNDLE_LOCKFILE`, `BUNDLE_PATH`,
  `BUNDLE_BIN`, `BUNDLE_BIN_PATH`, `BUNDLER_SETUP`, `BUNDLER_VERSION`,
  `RUBYOPT` and `RUBYLIB`, keeping the `GEM_HOME` and `GEM_PATH` exports.

## 3. Verify

- [ ] 3.1 `bundle exec rspec --exclude-pattern 'spec/drivers/**/*_spec.rb'`
  passes.
- [ ] 3.2 `bundle exec rubocop` passes.
- [ ] 3.3 Run `spec/drivers/cli_driver_spec.rb` locally with `GREETER_CLI_CMD`
  set to a launcher from `bin/cli-release install`, and confirm
  `git status --short` is empty afterwards.
- [ ] 3.4 `openspec validate isolate-candidate-launcher --strict` passes.
