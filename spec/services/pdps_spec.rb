# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::Pdps do
  include_context 'with a stub server'

  describe '#list' do
    it 'leaves out the API key of a PDP, also if the API sends one' do
      key = 'key-of-the-pdp'
      config = reply_for('pdps.list/all').first
      server.reply(200, [config.merge('client_secret' => key, 'opal_server_access_token' => key)])
      pdp = permit.pdps.list.first

      expect(pdp).not_to respond_to(:client_secret)
      expect(pdp).not_to respond_to(:opal_server_access_token)
      expect([pdp.inspect, pdp.to_h.to_s]).not_to include(include(key))
    end
  end

  describe '#refresh and #refresh_pdp' do
    it 'are sent again after a lost connection, because the PDPs only read the same data again' do
      refreshed = reply_for('pdps.refresh/all')
      2.times do
        server.drop
        server.reply(200, refreshed)
      end
      pdps = client(max_backoff: 0).pdps

      expect(pdps.refresh.pdp_ids).to eq(refreshed['pdp_ids'])
      expect(pdps.refresh_pdp('c1', shard_id: 0).update_id).to eq(refreshed['update_id'])
      expect(asked).to eq((['POST /v2/pdps/default/dev/configs/refresh'] * 2) +
                          (['POST /v2/pdps/default/dev/configs/c1/refresh'] * 2))
    end
  end
end
