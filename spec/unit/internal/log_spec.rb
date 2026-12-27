# frozen_string_literal: true

require 'support/test_logger'

RSpec.describe 'Permit::Internal::Log' do
  let(:logger) { TestLogger.new }
  let(:log) { internal('Log').new(logger) }
  let(:route) { internal('Routes')::USERS_GET }

  def attempt(outcome) = log.attempt(route, 2, 0.0126, outcome)

  it 'writes one line about a request' do
    attempt(internal('Reply').new(status: 503, headers: { 'a' => 'hidden' }, body: 'hidden'))
    attempt(internal('NoReply').new(:lost, 'hidden', arrived: true))
    attempt(nil)

    line = 'debug get_user GET /v2/facts/{proj_id}/{env_id}/users/{user_id}: %s, attempt 2, 13 ms'
    expect(logger.lines)
      .to eq([format(line, 'status 503'), format(line, 'no reply (lost)'), format(line, 'stopped')])
  end

  it 'writes requests only at the level debug, and warnings always' do
    quiet = TestLogger.new(debug: false)
    log = internal('Log').new(quiet)
    log.attempt(route, 1, 0, nil)
    log.warn('Look at this.')

    expect(quiet.lines).to eq(['warn Look at this.'])
  end

  it 'does nothing without a logger' do
    log = internal('Log').new(nil)

    expect([log.attempt(route, 1, 0, nil), log.warn('x')]).to eq([nil, nil])
  end

  it 'survives a logger that raises' do
    log = internal('Log').new(TestLogger.new(failure: IOError))

    expect { [log.attempt(route, 1, 0, nil), log.warn('x')] }.not_to raise_error
  end
end
