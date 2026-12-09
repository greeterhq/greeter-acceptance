# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

# The script's `$PROGRAM_NAME == __FILE__` guard keeps the CLI from running, so
# loading it only defines the CliRelease module.
load File.expand_path('../bin/cli-release', __dir__)

# fix-candidate-ruby-version: CliRelease.ruby_version translates the Ruby
# requirement in an artifact's Gemfile into a value ruby/setup-ruby accepts, or
# fails closed (design.md, "Translation rules" and "Security Considerations").
RSpec.describe 'CliRelease.ruby_version' do
  let(:dir) { Dir.mktmpdir('cli-release-spec') }
  let(:gemfile) { File.join(dir, 'Gemfile') }
  let(:failure) { CliRelease::Failure }
  let(:script) { File.expand_path('../bin/cli-release', __dir__) }

  after { FileUtils.remove_entry(dir) }

  def write_gemfile(body)
    File.write(gemfile, "source 'https://rubygems.org'\n#{body}\n")
  end

  def version_for(body)
    write_gemfile(body)
    CliRelease.ruby_version(dir)
  end

  describe 'a requirement it can translate',
           requirement: 'an-artifact-channel-is-gated-under-the-ruby-its-artifact-declares',
           scenario: 'an-exact-ruby-is-pinned' do
    {
      "ruby '3.3.5'" => '3.3.5',
      "ruby '= 3.3.5'" => '3.3.5',
      "ruby '=3.3.5'" => '3.3.5',
      "ruby '~> 3.3.5'" => '3.3',
      "ruby '~>3.3.5'" => '3.3',
      "ruby '~> 3.3'" => '3.3',
      "ruby '>= 3.3.5'" => '3.3',
      "ruby '>=3.3'" => '3.3',
      "ruby('3.3.5')" => '3.3.5',
      "ruby ( '3.3.5' )" => '3.3.5',
      'ruby "3.3.5"' => '3.3.5',
      "ruby '3.3.5'   " => '3.3.5',
      "  ruby '3.3.5'" => '3.3.5',
      "ruby '3.3.5' # pin" => '3.3.5',
      "ruby('~> 3.3.5') # series" => '3.3'
    }.each do |line, expected|
      it "translates #{line.inspect} to #{expected}" do
        expect(version_for(line)).to eq(expected)
      end
    end
  end

  describe 'no requirement',
           requirement: 'an-artifact-channel-is-gated-under-the-ruby-its-artifact-declares',
           scenario: 'no-ruby-is-declared' do
    it 'is nil when the Gemfile has no ruby line' do
      expect(version_for("gem 'greeter-core', '~> 0.1'")).to be_nil
    end

    it 'is nil when the only ruby line is commented out' do
      expect(version_for("# ruby '3.3.5'\n  # ruby '~> 3.3.5'")).to be_nil
    end

    it 'does not count a line that only starts with the word ruby' do
      expect(version_for("ruby_version = '3.3'")).to be_nil
    end
  end

  describe 'a requirement it refuses',
           requirement: 'an-untranslatable-ruby-requirement-fails-the-gate-before-install',
           scenario: 'a-requirement-that-cannot-be-translated' do
    [
      "ruby '3.3'",
      "ruby '= 3.3'",
      "ruby '< 4'",
      "ruby '~> 3'",
      "ruby '>= 3.3', '< 3.5'",
      "ruby '3.3.5', engine: 'jruby'",
      "ruby file: '.ruby-version'",
      "ruby '3.3.5p100'",
      "ruby '3.3; rm -rf /'"
    ].each do |line|
      it "refuses #{line.inspect} and names the line" do
        expect { version_for(line) }
          .to raise_error(failure, "unsupported ruby requirement in Gemfile: #{line}")
      end
    end

    it 'refuses a Gemfile with two ruby lines, naming the second',
       requirement: 'an-untranslatable-ruby-requirement-fails-the-gate-before-install',
       scenario: 'more-than-one-ruby-line' do
      expect { version_for("ruby '3.3.5'\nruby '3.3.6'") }
        .to raise_error(failure, "unsupported ruby requirement in Gemfile: ruby '3.3.6'")
    end
  end

  describe 'the line it names',
           requirement: 'only-a-plain-version-reaches-the-ruby-installer',
           scenario: 'a-gemfile-line-with-control-characters' do
    def refusal_for(body)
      version_for(body)
      nil
    rescue CliRelease::Failure => e
      e.message
    end

    it 'replaces a tab and an escape character with ? and stays on one line' do
      message = refusal_for("ruby '3.3\t\e[31m'")

      expect(message).to eq("unsupported ruby requirement in Gemfile: ruby '3.3??[31m'")
      expect(message.lines.size).to eq(1)
    end

    it 'replaces a bidirectional override with ?' do
      expect(refusal_for("ruby '3.3\u202E5'"))
        .to eq("unsupported ruby requirement in Gemfile: ruby '3.3?5'")
    end

    it 'truncates the line to 80 characters' do
      line = "ruby '< #{'9' * 200}'"
      message = refusal_for(line)

      expect(message).to eq("unsupported ruby requirement in Gemfile: #{line[0, 80]}")
    end
  end

  describe 'a Gemfile it will not read',
           requirement: 'an-unreadable-gemfile-fails-the-gate-before-install',
           scenario: 'the-gemfile-is-a-link-or-a-special-file' do
    it 'refuses a Gemfile that is a symbolic link, without reading its target' do
      File.write(File.join(dir, 'Gemfile.real'), "ruby '~> 3.3.5'\n")
      File.symlink(File.join(dir, 'Gemfile.real'), gemfile)

      expect { CliRelease.ruby_version(dir) }.to raise_error(failure, 'Gemfile is not a regular file')
    end

    it 'refuses a Gemfile that is a named pipe, without waiting on it' do
      File.mkfifo(gemfile)
      reader = Thread.new do
        CliRelease.ruby_version(dir)
      rescue CliRelease::Failure => e
        e
      end
      finished = reader.join(2)
      # Release a reader stuck in open(2) so a regression fails instead of hanging.
      File.open(gemfile, File::WRONLY | File::NONBLOCK, &:close) unless finished
      reader.join

      expect(finished).not_to be_nil, 'ruby_version blocked waiting on the named pipe'
      expect(reader.value).to be_a(failure).and(have_attributes(message: 'Gemfile is not a regular file'))
    end

    it 'refuses a Gemfile larger than 64 KiB' do
      body = "ruby '3.3.5'\n"
      File.write(gemfile, body + ('#' * (65_537 - body.bytesize)))

      expect { CliRelease.ruby_version(dir) }.to raise_error(failure, 'Gemfile is larger than 64 KiB')
    end

    it 'reads a Gemfile of exactly 64 KiB' do
      body = "ruby '3.3.5'\n"
      File.write(gemfile, body + ('#' * (65_536 - body.bytesize)))

      expect(CliRelease.ruby_version(dir)).to eq('3.3.5')
    end

    it 'refuses a Gemfile that is not valid UTF-8, echoing none of its bytes' do
      File.binwrite(gemfile, "ruby '3.3.5'\n# \xFF\xFE\n".b)

      expect { CliRelease.ruby_version(dir) }.to raise_error(failure, 'Gemfile is not valid UTF-8')
    end
  end

  describe 'the ruby-version command' do
    def run_script(body)
      write_gemfile(body)
      Open3.capture3(RbConfig.ruby, script, 'ruby-version', dir)
    end

    it 'prints the translated version and exits 0' do
      stdout, _stderr, status = run_script("ruby '~> 3.3.5'")

      expect(stdout).to eq("3.3\n")
      expect(status.exitstatus).to eq(0)
    end

    it 'exits 1 with the refusal on stderr and prints nothing on stdout' do
      stdout, stderr, status = run_script("ruby '< 4'")

      expect(status.exitstatus).to eq(1)
      expect(stderr).to include("bin/cli-release: unsupported ruby requirement in Gemfile: ruby '< 4'")
      expect(stdout).to be_empty
    end
  end

  # harden-candidate-install: the candidate is installed exactly as its own
  # Gemfile.lock pins it, or not at all. The Gemfile has no gems, so no network
  # is needed. The same install serves the gate and record mode, so the examples
  # are shared and included once for each requirement that states the behaviour.
  shared_examples 'a frozen candidate install' do
    let(:launcher) { File.join(dir, 'launcher') }
    let(:lockfile) { File.join(dir, 'Gemfile.lock') }
    let(:bundler_env) do
      # Under `bundle exec`, Bundler 4 sets BUNDLE_LOCKFILE to this repo's lockfile;
      # without clearing it, `bundle lock` would overwrite that file.
      { 'BUNDLE_GEMFILE' => nil, 'BUNDLE_LOCKFILE' => nil, 'BUNDLE_PATH' => nil, 'BUNDLE_BIN' => nil,
        'BUNDLE_FROZEN' => nil, 'RUBYOPT' => nil }
    end

    def lock_gemfile
      _output, status = Open3.capture2e(bundler_env, 'bundle', 'lock', chdir: dir)
      raise 'bundle lock failed' unless status.success?
    end

    before { File.write(gemfile, "source 'https://rubygems.org'\n") }

    it 'refuses a candidate with no Gemfile.lock' do
      expect { CliRelease.install(dir: dir, launcher: launcher) }
        .to raise_error(failure, /Gemfile\.lock must be present and match the Gemfile/)
    end

    it 'refuses a candidate whose Gemfile.lock no longer matches its Gemfile' do
      lock_gemfile
      File.write(gemfile, "source 'https://rubygems.org'\ngem 'json'\n")

      expect { CliRelease.install(dir: dir, launcher: launcher) }
        .to raise_error(failure, /Gemfile\.lock must be present and match the Gemfile/)
    end

    it 'writes an executable launcher for a candidate whose Gemfile.lock matches' do
      lock_gemfile

      expect(CliRelease.install(dir: dir, launcher: launcher)).to eq(File.expand_path(launcher))
      expect(File.executable?(launcher)).to be(true)
    end
  end

  describe 'install' do
    context 'when the gate installs the candidate',
            requirement: 'an-artifact-channel-s-candidate-is-installed-exactly-as-locked',
            scenario: 'a-candidate-without-a-lockfile' do
      it_behaves_like 'a frozen candidate install'
    end

    context 'when a record run installs the release',
            requirement: 'a-record-run-installs-an-artifact-channel-s-release-exactly-as-locked',
            scenario: 'a-release-whose-lockfile-is-missing-or-out-of-date' do
      it_behaves_like 'a frozen candidate install'
    end
  end

  # isolate-candidate-launcher: the launcher runs the candidate in its own bundle
  # whatever Bundler and Ruby settings the caller holds. The candidate prints the
  # variables it sees; a decoy bundle stands in for the suite's own, so a leaked
  # BUNDLE_GEMFILE or BUNDLE_LOCKFILE is recognisable and its lockfile can be checked.
  describe 'the candidate launcher' do
    let(:launcher) { File.join(dir, 'launcher') }
    let(:decoy) { Dir.mktmpdir('cli-release-decoy') }

    def printed_variables
      %w[BUNDLE_GEMFILE BUNDLE_LOCKFILE BUNDLE_PATH BUNDLE_BIN BUNDLE_BIN_PATH BUNDLER_SETUP
         BUNDLER_VERSION RUBYOPT RUBYLIB GEM_HOME GEM_PATH]
    end

    def bundler_env
      { 'BUNDLE_GEMFILE' => nil, 'BUNDLE_LOCKFILE' => nil, 'BUNDLE_PATH' => nil, 'BUNDLE_BIN' => nil,
        'BUNDLE_FROZEN' => nil, 'RUBYOPT' => nil }
    end

    def install_time_gem_env
      { 'GEM_HOME' => Gem.dir, 'GEM_PATH' => Gem.path.join(File::PATH_SEPARATOR) }
    end

    def lock(directory, *args)
      output, status = Open3.capture2e(bundler_env, 'bundle', 'lock', *args, chdir: directory)
      raise "bundle lock #{args.join(' ')} failed in #{directory}: #{output}" unless status.success?
    end

    def install_with_gem_env
      saved = ENV.values_at('GEM_HOME', 'GEM_PATH')
      ENV.update(install_time_gem_env)
      CliRelease.install(dir: dir, launcher: launcher)
    ensure
      ENV['GEM_HOME'], ENV['GEM_PATH'] = saved
    end

    def caller_sentinel(name)
      File.join(dir, "caller-sentinel-#{name}")
    end

    before do
      File.write(gemfile, "source 'https://rubygems.org'\ngem 'json'\n")
      lock(dir, '--local')
      # Offline locking leaves json's checksum empty, which frozen install refuses;
      # a lockfile without a CHECKSUMS section is accepted.
      candidate_lockfile = File.join(dir, 'Gemfile.lock')
      File.write(candidate_lockfile, File.read(candidate_lockfile).sub(/^CHECKSUMS\n(?:  .*\n)*\n?/, ''))
      # RubyGems requires the file BUNDLER_SETUP names at startup, so the sentinel must exist.
      File.write(File.join(dir, 'caller-sentinel-bundler-setup.rb'), "# caller-sentinel\n")
      FileUtils.mkdir_p(File.join(dir, 'exe'))
      File.write(File.join(dir, 'exe', 'greeter'), <<~RUBY)
        require 'json'
        puts JSON.generate(#{printed_variables.inspect}.to_h { |name| [name, ENV.fetch(name, nil)] })
      RUBY
      File.write(File.join(decoy, 'Gemfile'), "source 'https://rubygems.org'\n")
      lock(decoy)
      install_with_gem_env
    end

    after { FileUtils.remove_entry(decoy) }

    context 'when it is launched from inside the suite\'s bundle exec',
            requirement: 'the-candidate-launcher-runs-the-candidate-in-its-own-bundle',
            scenario: 'launched-from-inside-the-suite-s-bundle-exec' do
      let(:caller_env) do
        { 'BUNDLE_GEMFILE' => File.join(decoy, 'Gemfile'),
          'BUNDLE_LOCKFILE' => File.join(decoy, 'Gemfile.lock'),
          'BUNDLE_PATH' => caller_sentinel('bundle-path'),
          'BUNDLE_BIN' => caller_sentinel('bundle-bin'),
          'BUNDLE_BIN_PATH' => caller_sentinel('bundle-bin-path'),
          'BUNDLER_SETUP' => caller_sentinel('bundler-setup'),
          'BUNDLER_VERSION' => Bundler::VERSION,
          'RUBYOPT' => "-I#{dir}/caller-sentinel-rubyopt",
          'RUBYLIB' => caller_sentinel('rubylib') }
      end
      let(:seen) do
        stdout, stderr, status = Open3.capture3(caller_env, launcher)
        raise "the launcher exited #{status.exitstatus}: #{stderr}" unless status.success?

        JSON.parse(stdout)
      end

      it 'shows the candidate none of the caller\'s values' do
        leaked = seen.select { |_name, value| value&.include?('caller-sentinel') || value&.include?(decoy) }

        expect(leaked).to eq({})
      end

      it 'points BUNDLE_GEMFILE and BUNDLE_LOCKFILE, where set, at the candidate\'s own files' do
        own = { 'BUNDLE_GEMFILE' => File.realpath(gemfile),
                'BUNDLE_LOCKFILE' => File.realpath(File.join(dir, 'Gemfile.lock')) }
        set = seen.slice(*own.keys).compact.transform_values { |path| File.realpath(path) }
        expect(set).to eq(own.slice(*set.keys))
      end

      it 'keeps the GEM_HOME and GEM_PATH captured at install time' do
        expect(seen.slice('GEM_HOME', 'GEM_PATH')).to eq(install_time_gem_env)
      end
    end

    context 'when the caller\'s BUNDLE_LOCKFILE names a lockfile that does not match the candidate',
            requirement: 'the-candidate-launcher-runs-the-candidate-in-its-own-bundle',
            scenario: 'a-lockfile-named-by-the-caller-s-environment-is-left-unchanged' do
      it 'exits 0 and leaves that lockfile byte-for-byte unchanged' do
        decoy_lockfile = File.join(decoy, 'Gemfile.lock')
        before_bytes = File.binread(decoy_lockfile)

        _stdout, stderr, status = Open3.capture3({ 'BUNDLE_LOCKFILE' => decoy_lockfile }, launcher)

        expect(status.exitstatus).to eq(0), "the launcher exited #{status.exitstatus}: #{stderr}"
        expect(File.binread(decoy_lockfile)).to eq(before_bytes)
      end
    end
  end
end
