# frozen_string_literal: true

require_relative '../../../lib/permit/internal/retry_after'

RSpec.describe 'Permit::Internal::RetryAfter' do
  let(:now) { Time.utc(2026, 12, 22, 10, 0, 0) }

  {
    '7' => 7,
    '0' => 0,
    ' 7 ' => 7,
    '9223372036854775807' => (2**63) - 1,
    'Tue, 22 Dec 2026 10:01:00 GMT' => 60,
    'Tue, 22 Dec 2026 09:00:00 GMT' => 0
  }.each do |text, seconds|
    it "reads #{text.inspect}" do
      expect(internal('RetryAfter').seconds(text, now: now)).to eq(seconds)
    end
  end

  it 'takes a value of more than 100 characters for no header' do
    expect(internal('RetryAfter').seconds("#{'0' * 99}7", now: now)).to eq(7)
    expect(internal('RetryAfter').seconds("#{'0' * 100}7", now: now)).to be_nil
  end

  it 'counts a part of a second as a whole one' do
    text = 'Tue, 22 Dec 2026 10:01:00 GMT'

    expect(internal('RetryAfter').seconds(text, now: now + 0.4)).to eq(60)
  end

  [nil, '', '-1', '1.5', '+7', "7\n8", '1, 2', 'soon', '9223372036854775808',
   'Tue, 32 Dec 2026 10:01:00 GMT', "\xFF".b].each do |text|
    it "takes #{text.inspect} for no header" do
      expect(internal('RetryAfter').seconds(text, now: now)).to be_nil
    end
  end
end
