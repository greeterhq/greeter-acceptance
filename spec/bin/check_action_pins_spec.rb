# frozen_string_literal: true

require 'open3'
require 'rbconfig'

# Runs bin/check-action-pins as a subprocess on fixture workflows in
# spec/fixtures/action_pins/ (add-dependency-scanning). The script prints
# "FILE:LINE: ACTION: reason" per problem and exits 1, or exits 0.
RSpec.describe 'bin/check-action-pins' do
  let(:repo_root) { File.expand_path('../..', __dir__) }
  let(:script) { File.join(repo_root, 'bin', 'check-action-pins') }
  let(:fixtures) { 'spec/fixtures/action_pins' }

  def check(*names)
    Open3.capture2e(RbConfig.ruby, script, *names.map { |name| "#{fixtures}/#{name}" }, chdir: repo_root)
  end

  def location(name, text)
    index = File.readlines(File.join(repo_root, fixtures, name)).index { |line| line.include?(text) }
    "#{fixtures}/#{name}:#{index.to_i + 1}"
  end

  it 'reports the file, line and action of a tag-only reference',
     :aggregate_failures,
     requirement: 'every-action-is-pinned-to-a-commit-sha',
     scenario: 'tag-only-action-fails-the-pin-check' do
    output, status = check('tag_only.yml')

    expect(status.success?).to be(false)
    expect(output).to include(location('tag_only.yml', 'actions/checkout@v5'), 'actions/checkout@v5')
    expect(output).not_to include('ruby/setup-ruby')
  end

  it 'reports a SHA with no exact tag comment and a SHA shorter than 40 characters',
     :aggregate_failures,
     requirement: 'every-action-is-pinned-to-a-commit-sha',
     scenario: 'sha-without-an-exact-tag-comment-fails-the-pin-check' do
    output, status = check('sha_without_comment.yml', 'short_sha.yml')

    expect(status.success?).to be(false)
    expect(output).to include(location('sha_without_comment.yml', 'actions/checkout@'),
                              'actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1')
    expect(output).to include(location('short_sha.yml', 'actions/checkout@'), 'actions/checkout@3d3c42e')
  end

  it 'reports a SHA whose comment is a major tag',
     :aggregate_failures,
     requirement: 'every-action-is-pinned-to-a-commit-sha',
     scenario: 'a-major-tag-comment-is-not-accepted' do
    output, status = check('major_tag.yml')

    expect(status.success?).to be(false)
    expect(output).to include(location('major_tag.yml', 'actions/checkout@'), 'actions/checkout@',
                              'SHA has no exact vX.Y.Z tag comment')
  end
end
