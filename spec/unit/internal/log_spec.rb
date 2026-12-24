# frozen_string_literal: true

require 'logger'
require 'stringio'

RSpec.describe 'Permit::Internal::Log' do
  let(:output) { StringIO.new }
  let(:logger) { Logger.new(output, formatter: ->(level, _, _, text) { "#{level} #{text}\n" }) }
  let(:log) { internal('Log').new(logger) }
  let(:route) { internal('Routes')::USERS_GET }

  def attempt(outcome) = log.attempt(route, 2, 0.0126, outcome)

  it 'writes one line about a request' do
    attempt(internal('Reply').new(status: 503, headers: { 'a' => 'hidden' }, body: 'hidden'))
    attempt(internal('NoReply').new(:lost, 'hidden', arrived: true))
    attempt(nil)

    line = 'DEBUG get_user GET /v2/facts/{proj_id}/{env_id}/users/{user_id}: %s, attempt 2, 13 ms'
    expect(output.string.lines(chomp: true))
      .to eq([format(line, 'status 503'), format(line, 'no reply (lost)'), format(line, 'stopped')])
  end

  it 'writes requests only at the level debug, and warnings always' do
    logger.level = Logger::WARN
    attempt(nil)
    log.warn('Look at this.')

    expect(output.string).to eq("WARN Look at this.\n")
  end

  it 'does nothing without a logger' do
    log = internal('Log').new(nil)

    expect([log.attempt(route, 1, 0, nil), log.warn('x')]).to eq([nil, nil])
  end

  it 'survives a logger that raises' do
    logger.formatter = ->(*) { raise IOError, 'full' }

    expect { [attempt(nil), log.warn('x')] }.not_to raise_error
  end
end
