# frozen_string_literal: true

require_relative '../scripts/api_snapshot'

RSpec.describe ApiSnapshot, :unhooked do
  # The lines of a class or a module, without its name.
  def part(name)
    title, *lines = described_class.text.split("\n\n").map { |part| part.lines(chomp: true) }
                                   .find { |found| found.first.split[1] == name }
    [title, *lines.map(&:strip)]
  end

  it 'is the same as api.txt' do
    file = File.expand_path('../api.txt', __dir__)
    saved = File.read(file) if File.exist?(file)

    expect(described_class.text).to eq(saved), <<~TEXT
      The public API is not the one in api.txt. Write the file again, and look at the change:
      bundle exec ruby scripts/api_snapshot.rb > api.txt
    TEXT
  end

  it 'has the methods with their parameters and defaults' do
    expect(part('Permit::Services::Tenants')).to include(
      'class Permit::Services::Tenants',
      'def create(tenant = UNSET, **fields)',
      'def bulk_delete(tenants)',
      'def list(attributes: UNSET, include_total_count: false, search: UNSET, page: 1, ' \
      'per_page: nil)',
      'def wait_for_sync(seconds, policy: nil)'
    )
  end

  it 'has the superclass, the modules and how to make an object' do
    expect(part('Permit::RateLimitedError'))
      .to eq(['class Permit::RateLimitedError < Permit::ApiError',
              'def self.new(message = nil, retry_after: nil, **rest)', 'def retry_after'])
    expect(part('Permit::Page')).to include('include Enumerable')
    expect(part('Permit::Scope')).to include('def self.new(project:, environment:)')
  end

  it 'has a parameter without a name as Ruby writes it' do
    expect(part('Permit::Secret')).to include('def as_json(*)', 'def to_json(*)')
  end

  it 'has the values of the constants' do
    expect(part('Permit::Models::ApiKeyObjectType'))
      .to include('ENV = "env"', 'ALL = ["org", "project", "env"]')
  end

  it 'has nothing that is marked as private' do
    expect(described_class.text).not_to match(/Internal|FIELDS|pretty_print/)
    expect(part('Permit::Pages').join).not_to include('self.new')
  end
end
