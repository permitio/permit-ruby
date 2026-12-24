# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::AuditLogs do
  include_context 'with a stub server'

  # The query of a list with these times.
  def query(from, to)
    server.reply(200, [])
    permit.audit_logs.list(timestamp_from: from, timestamp_to: to)
    asked.last[/timestamp.*(?=&page)/]
  end

  it 'asks for the whole seconds that hold the times' do
    expect(query(Time.at(5.5), Time.at(7.5))).to eq('timestamp_from=5&timestamp_to=8')
    expect(query(Time.at(5), Time.at(5))).to eq('timestamp_from=5&timestamp_to=5')
  end

  it 'never asks for the time 0, which the API takes for no time' do
    expect(query(Time.at(0), Time.at(0))).to eq('timestamp_from=1&timestamp_to=1')
  end

  it 'refuses times in the wrong order, and no time' do
    list = permit.audit_logs

    expect { list.list(timestamp_from: Time.at(6), timestamp_to: Time.at(5)) }
      .to raise_error(ArgumentError, 'timestamp_to is before timestamp_from.')
    expect { list.all(timestamp_from: nil) }
      .to raise_error(ArgumentError, /\Atimestamp_from is nil/)
    expect { list.all(timestamp_to: 5) }
      .to raise_error(ArgumentError, /\Atimestamp_to is an Integer/)
  end
end
