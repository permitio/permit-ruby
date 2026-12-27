# frozen_string_literal: true

require_relative '../../../lib/permit/internal/gate'

RSpec.describe 'Permit::Internal::Gate' do
  subject(:gate) { internal('Gate').new }

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  # Closes the second gate while the first one waits. Returns what the wait gave, and its seconds.
  def wait_while_closing(waiting, closing)
    started = now
    waiter = Thread.new { waiting.sleep(10) }
    sleep(0.01) until waiter.stop?
    closing.close
    [waiter.value, now - started]
  end

  it 'lets calls through until it is closed' do
    expect { gate.check }.not_to raise_error
    gate.close

    expect(gate).to be_closed
    expect { gate.check }.to raise_error(Permit::StateError, 'The client is closed.')
    expect { gate.close }.not_to raise_error
  end

  it 'waits for the time that it gets' do
    started = now

    expect(gate.sleep(0.05)).to be(true)
    expect(now - started).to be_between(0.05, 2)
    expect(gate.sleep(0)).to be(true)
  end

  it 'ends a wait at once when it is closed' do
    result, seconds = wait_while_closing(gate, gate)

    expect(result).to be(false)
    expect(seconds).to be < 2
  end

  it 'does not wait at all after it was closed' do
    gate.close
    started = now

    expect(gate.sleep(10)).to be(false)
    expect(now - started).to be < 2
  end

  context 'when it is that of a view' do
    subject(:view) { gate.view }

    let(:gate) { internal('Gate').new }

    it 'is closed with the other one, which also ends its wait' do
      result, seconds = wait_while_closing(view, gate)

      expect(result).to be(false)
      expect(seconds).to be < 2
      expect(view).to be_closed
    end

    it 'can be closed alone' do
      view.close

      expect { view.check }.to raise_error(Permit::StateError)
      expect { gate.check }.not_to raise_error
      expect(gate.sleep(0)).to be(true)
      expect(gate.view).not_to be_closed
    end

    it 'does not end the wait of another view' do
      other = gate.view
      waiter = Thread.new { other.sleep(0.1) }
      sleep(0.01) until waiter.stop?
      view.close

      expect(waiter.value).to be(true)
    end

    it 'is closed with the first gate of a chain, and not with one in between' do
      last = view.view
      view.close
      expect(last).not_to be_closed

      gate.close
      expect(last).to be_closed
    end

    it 'cannot be made of a closed gate' do
      view.close

      expect { view.view }.to raise_error(Permit::StateError, 'The client is closed.')
    end
  end

  it 'works in a forked process, also if another thread waits' do
    waiter = Thread.new { gate.sleep(10) }
    sleep(0.01) until waiter.stop?
    pid = fork { exit!(gate.sleep(0.01) && gate.close && gate.closed? ? 0 : 1) }

    expect(Process.wait2(pid).last).to be_success
    expect(gate).not_to be_closed
    gate.close
    waiter.join
  end
end
