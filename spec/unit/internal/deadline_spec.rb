# frozen_string_literal: true

require_relative '../../../lib/permit/internal/deadline'

RSpec.describe 'Permit::Internal::Deadline' do
  def deadline(seconds) = internal('Deadline').new(seconds)

  it 'has the seconds that are left' do
    limit = deadline(5)

    expect(limit.left).to be_between(4, 5)
    expect(limit).not_to be_passed
    expect { sleep(0.01) }.to(change(limit, :left).by_at_most(-0.01))
  end

  it 'has passed when nothing is left, and then counts below zero' do
    expect(deadline(0)).to be_passed
    expect(deadline(-1)).to be_passed
    expect(deadline(-1).left).to be < -0.9
  end

  it 'allows a wait that ends before it, and keeps one that does not' do
    limit = deadline(5)

    expect([limit.allows?(4), limit.refused]).to eq([true, nil])
    expect([limit.allows?(6), limit.refused]).to eq([false, 6])
  end

  it 'does not move when somebody sets the clock of the system' do
    limit = deadline(5)
    allow(Time).to receive(:now).and_return(Time.now + 3600)

    expect(limit).not_to be_passed
    expect(internal('Deadline').now)
      .to be_within(1).of(Process.clock_gettime(Process::CLOCK_MONOTONIC))
  end
end
