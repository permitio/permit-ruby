# frozen_string_literal: true

require_relative '../../../lib/permit/internal/resend'

RSpec.describe 'Permit::Internal::Resend' do
  def resend = internal('Resend')

  # The statuses after which a request is sent again.
  def statuses(rule, unclear:)
    [200, 301, 400, 401, 403, 404, 408, 409, 422, 429, 500, 501, 502, 503, 504, 505]
      .select { |status| resend.after_status?(rule, status, unclear) }
  end

  # The second list is for a call whose earlier request may have reached the server.
  {
    if_failed: [[429, 500, 502, 503, 504], [409, 429, 500, 502, 503, 504]],
    if_refused: [[429], [429]],
    if_failed_or_conflict: [[409, 429, 500, 502, 503, 504], [409, 429, 500, 502, 503, 504]],
    never: [[], []]
  }.each do |rule, (clear, unclear)|
    it "has the statuses of #{rule}" do
      expect(statuses(rule, unclear: false)).to eq(clear)
      expect(statuses(rule, unclear: true)).to eq(unclear)
    end
  end

  it 'sends again after a lost connection only what is safe to do twice' do
    safe = %i[if_failed if_refused if_failed_or_conflict never].select do |rule|
      resend.after_loss?(rule)
    end

    expect(safe).to eq(%i[if_failed if_failed_or_conflict])
  end

  describe '.rule' do
    let(:route) do
      internal('Route').of('assign_role', 'POST', '/roles',
                           resend: :if_failed, except: { 'role' => ['member', :if_refused] })
    end

    it 'is the rule of the route' do
      [nil, { 'role' => 'editor' }, { 'tenant' => 'member' }, [{ 'role' => 'member' }], 'member']
        .each { |body| expect(resend.rule(route, body)).to eq(:if_failed) }
    end

    it 'is another one for a value in the body that the route names' do
      expect(resend.rule(route, { 'role' => 'member', 'tenant' => 'acme' })).to eq(:if_refused)
    end
  end
end
