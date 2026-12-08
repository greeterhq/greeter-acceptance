# frozen_string_literal: true

require 'open3'
require 'rbconfig'
require 'yaml'

# Structural checks on .github/workflows/ci.yml for dependency scanning and action
# pinning (add-dependency-scanning). Nothing here touches the network. CI_WORKFLOW
# points the spec at another ci.yml (to prove the examples can fail).
RSpec.describe 'CI security workflow' do
  let(:repo_root) { File.expand_path('../..', __dir__) }
  let(:workflows_dir) { File.join(repo_root, '.github', 'workflows') }
  let(:workflow) { YAML.safe_load_file(ci_path, aliases: false) }
  let(:jobs) { workflow.fetch('jobs') }

  def ci_path
    ENV.fetch('CI_WORKFLOW', File.join(workflows_dir, 'ci.yml'))
  end

  def security_entry
    entry = jobs.find { |_key, candidate| candidate['name'] == 'Security Test' }
    expect(entry).not_to be_nil, 'ci.yml has no job named "Security Test"'
    entry || ['', {}]
  end

  def runs(job)
    job.fetch('steps', []).filter_map { |step| step['run']&.gsub(/\s+/, ' ')&.strip }
  end

  def in_order?(indexes)
    indexes.none?(&:nil?) && indexes.each_cons(2).all? { |first, second| first <= second }
  end

  def tracked?(path)
    _out, status = Open3.capture2e('git', 'ls-files', '--error-unmatch', path, chdir: repo_root)
    status.success?
  end

  def step_swallows_failure?(job)
    job.key?('continue-on-error') || job.fetch('steps', []).any? { |step| step.key?('continue-on-error') }
  end

  def step_using(job, action)
    job.fetch('steps', []).find { |step| step['uses'].to_s.start_with?("#{action}@") }
  end

  it 'audits the committed lockfile with no bypass',
     :aggregate_failures,
     requirement: 'ci-fails-on-a-known-advisory',
     scenario: 'security-test-job-audits-the-committed-lockfile-with-no-bypass' do
    key, job = security_entry
    commands = runs(job)

    expect(tracked?('Gemfile.lock')).to be(true)
    expect(tracked?('.bundler-audit.yml')).to be(false)
    expect(workflow.fetch('on').keys).to include('push', 'pull_request', 'schedule')
    expect(key).to eq('security')
    expect(job).not_to have_key('needs')
    expect(step_using(job, 'actions/checkout')).not_to be_nil
    expect(step_using(job, 'ruby/setup-ruby')&.dig('with', 'bundler-cache')).to be(true)
    expect(commands).to include('bundle exec bundle-audit check --update')
    expect(commands.join("\n")).not_to match(/--ignore|\bbundle\s+(update|lock)\b/)
    expect(commands.join("\n")).not_to include('${{')
    expect(step_swallows_failure?(job)).to be(false)
    expect(job).not_to have_key('if')
  end

  it 'pins every action in .github/workflows to a commit SHA with a tag comment',
     :aggregate_failures,
     requirement: 'every-action-is-pinned-to-a-commit-sha',
     scenario: 'workflows-in-this-repo-pin-every-action' do
    files = Dir.glob('.github/workflows/*.yml', base: repo_root).sort
    output, status = Open3.capture2e(RbConfig.ruby, File.join(repo_root, 'bin', 'check-action-pins'), *files,
                                     chdir: repo_root)

    expect(files).to include('.github/workflows/ci.yml', '.github/workflows/gate.yml', '.github/workflows/record.yml')
    expect(output).to be_empty
    expect(status.success?).to be(true)
  end

  it 'installs pinact after setup-go and runs it with the tag-only lint flags in the lint job',
     :aggregate_failures,
     requirement: 'every-action-is-pinned-to-a-commit-sha',
     scenario: 'lint-job-installs-and-runs-pinact' do
    steps = jobs.fetch('lint').fetch('steps')
    setup_go = steps.index { |step| step['uses'].to_s.start_with?('actions/setup-go@') }
    install = steps.index do |step|
      step['run'].to_s.include?('go install github.com/suzuki-shunsuke/pinact/v5/cmd/pinact@v5.0.2')
    end
    path = steps.index do |step|
      step['run'].to_s.include?('$(go env GOPATH)/bin') && step['run'].to_s.include?('$GITHUB_PATH')
    end
    lint = steps.index { |step| step['run'].to_s.gsub(/\s+/, ' ').strip == 'pinact run --fix=false --no-api' }

    expect(steps[setup_go || 0].dig('with', 'go-version')).to eq('stable')
    expect(in_order?([setup_go, install, path, lint])).to be(true)
  end
end
