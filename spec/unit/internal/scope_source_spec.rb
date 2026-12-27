# frozen_string_literal: true

RSpec.describe 'Permit::Internal::ScopeSource' do
  let(:source) { internal('ScopeSource').new }
  let(:scope) { Permit::Scope.new(project: 'default', environment: 'dev') }
  let(:client) { internal('Gate').new }
  let(:asked) { Queue.new }
  let(:gate) { Queue.new }

  def within(seconds) = internal('Deadline').new(seconds)

  # Asks in a thread, and waits until the block runs. It goes on when `gate` gets something, which
  # is the result or an error.
  def ask_slowly
    thread = Thread.new do
      source.get(within(5), client) do
        asked << true
        answer = gate.pop
        answer.is_a?(Exception) ? raise(answer) : answer
      end
    rescue Permit::Error => e
      e
    end
    raise 'the thread began no lookup' unless asked.pop(timeout: 5)

    thread
  end

  # Asks in this many threads, and waits until they all wait for the running lookup.
  def ask_while_running(count, seconds: 5)
    threads = Array.new(count) do
      Thread.new do
        source.get(within(seconds), client) do
          asked << true
          scope
        end
      rescue Permit::Error => e
        e
      end
    end
    Thread.pass until threads.all?(&:stop?)
    threads
  end

  it 'gives the scope of the settings without a lookup' do
    fixed = internal('ScopeSource').new(scope)

    expect(fixed.get(within(0), client) { raise 'asked' }).to equal(scope)
  end

  it 'asks once for many threads, and keeps the scope' do
    first = ask_slowly
    others = ask_while_running(31)
    gate << scope

    expect([first, *others].map(&:value)).to all equal(scope)
    expect(source.get(within(0), client) { raise 'asked' }).to equal(scope)
    expect(asked).to be_empty
  end

  it 'does not ask if another lookup ended while the call began' do
    lookup = internal('ScopeSource::Lookup')
    allow(lookup).to(receive(:new).and_wrap_original do |new|
      allow(lookup).to receive(:new).and_call_original
      Thread.new { source.get(within(1), client) { scope } }.join
      new.call
    end)

    expect(source.get(within(1), client) { raise 'asked' }).to equal(scope)
  end

  it 'gives a refusal of the key to every thread that waits, and does not keep it' do
    first = ask_slowly
    others = ask_while_running(4)
    gate << Permit::UnauthorizedError.new('no', status: 401)
    errors = [first, *others].map(&:value)

    expect(errors).to all have_attributes(class: Permit::UnauthorizedError, status: 401)
    expect(errors.uniq(&:object_id).size).to eq(5)
    expect(source.get(within(1), client) { scope }).to equal(scope)
  end

  it 'gives each thread an error with a backtrace of its own' do
    threads = [ask_slowly, *ask_while_running(1)]
    gate << Permit::UnauthorizedError.new('no', status: 401)
    places = threads.map { |thread| thread.value.backtrace.join[/ask_\w+/] }

    expect(places).to eq(%w[ask_slowly ask_while_running])
  end

  it 'lets another thread ask after a failure that says nothing about the key' do
    first = ask_slowly
    others = ask_while_running(4)
    gate << Permit::TimeoutError.new('late')

    expect(first.value).to be_a(Permit::TimeoutError)
    expect(others.map(&:value)).to all equal(scope)
    expect(asked.size).to eq(1)
  end

  it 'lets another thread ask if the one that asked was killed' do
    first = ask_slowly
    others = ask_while_running(4)
    first.kill

    expect(others.map(&:value)).to all equal(scope)
    expect(asked.size).to eq(1)
  end

  it 'gives nothing to a thread whose time is over while another one asks' do
    first = ask_slowly
    late = ask_while_running(1, seconds: 0.05).first

    expect(late.value).to be_nil
    gate << scope
    expect(first.value).to equal(scope)
  end

  it 'asks again in a process that was forked during a lookup' do
    first = ask_slowly
    reader, writer = IO.pipe
    pid = fork do
      writer.write(source.get(within(1), client) { scope }.project)
      exit!(0)
    end
    writer.close
    Process.wait(pid)

    expect(reader.read).to eq('default')
    gate << scope
    expect(first.value).to equal(scope)
  end
end
