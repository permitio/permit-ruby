# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::AuditLogs do
  include_context 'with a stub server'

  describe 'the times of a list' do
    # The query of a list with these times.
    def query(from, to)
      server.reply(200, [])
      permit.audit_logs.list(timestamp_from: from, timestamp_to: to)
      asked.last[/timestamp.*(?=&page)/]
    end

    it 'are the whole seconds that hold them' do
      expect(query(Time.at(5.5), Time.at(7.5))).to eq('timestamp_from=5&timestamp_to=8')
      expect(query(Time.at(5), Time.at(5))).to eq('timestamp_from=5&timestamp_to=5')
    end

    it 'are never 0, which the API takes for no time' do
      expect(query(Time.at(0), Time.at(0))).to eq('timestamp_from=1&timestamp_to=1')
      expect(query(Time.at(-9.5), Time.at(-3))).to eq('timestamp_from=1&timestamp_to=1')
    end

    it 'can be one alone' do
      server.reply(200, [])
      permit.audit_logs.list(timestamp_to: Time.at(7.5))

      expect(asked).to eq(['GET /v2/pdps/default/dev/audit_logs?timestamp_to=8&page=1'])
    end

    it 'cannot be in the wrong order, nil or no Time' do
      logs = permit.audit_logs

      expect { logs.list(timestamp_from: Time.at(5.2), timestamp_to: Time.at(5.1)) }
        .to raise_error(ArgumentError, 'timestamp_to is before timestamp_from.')
      expect { logs.all(timestamp_from: nil) }
        .to raise_error(ArgumentError, /\Atimestamp_from is nil/)
      expect { logs.all(timestamp_to: 5) }
        .to raise_error(ArgumentError, /\Atimestamp_to is an Integer/)
    end
  end

  describe '#all' do
    it 'gives the audit logs up to the limit of the API, and then raises' do
      server.reply(200, reply_for('auditLogs.list/all'))
      server.reply(400, { error_code: 'MAX_RESULTS' })
      actions = []
      reading = -> { permit.audit_logs.all.each { |log| actions << log.action } }

      expect(&reading).to raise_error(Permit::ApiError) { |error| expect(error.status).to eq(400) }
      expect(actions).to eq(['read'])
    end
  end
end
