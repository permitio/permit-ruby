# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::Tenants do
  include_context 'with a stub server'

  let(:acme) { reply_for('tenants.get/all') }

  describe '#create' do
    it 'leaves out a description that is nil, and refuses other fields that are nil' do
      server.reply(200, acme)
      permit.tenants.create(key: 'acme', name: 'Acme', description: nil)

      expect(sent).to eq('key' => 'acme', 'name' => 'Acme')
      expect { permit.tenants.create(key: 'acme', name: 'Acme', attributes: nil) }
        .to raise_error(ArgumentError, 'TenantCreate.attributes is nil. Leave it out.')
    end
  end

  describe '#update' do
    it 'removes the values that are nil, but never the name' do
      server.reply(200, acme)
      permit.tenants.update('acme', description: nil, attributes: nil)

      expect(sent).to eq('attributes' => nil, 'description' => nil)
      expect { permit.tenants.update('acme', name: nil) }
        .to raise_error(ArgumentError, 'TenantUpdate.name is nil. Leave it out.')
    end
  end

  describe '#list' do
    it 'asks for the tenants that match all attributes' do
      server.reply(200, { data: [acme], total_count: 7 })
      page = permit.tenants.list(attributes: { tier: :gold, 'seats' => 10 },
                                 include_total_count: true)

      expect(page.map(&:key)).to eq([acme['key']])
      expect(page.total_count).to eq(7)
      expect(asked.first.split(/[?&]/))
        .to include('attr_tier=gold', 'attr_seats=10', 'include_total_count=true')
    end
  end

  describe '#bulk_delete' do
    it 'deletes nothing if one of the keys is missing' do
      expect { permit.tenants.bulk_delete(['acme', nil]) }
        .to raise_error(ArgumentError, /\Atenants\[1\] is nil/)
      expect { permit.tenants.bulk_delete('acme') }
        .to raise_error(ArgumentError, /\Atenants is a String/)
      expect(server.requests).to be_empty
    end
  end

  describe '#wait_for_sync' do
    it 'waits for a new tenant, and for no other change' do
      server.reply(200, acme)
      tenants = client(facts_via_pdp: true).tenants.wait_for_sync(5, policy: :fail)
      tenants.create(key: 'acme', name: 'Acme')

      expect(asked).to eq(['POST /facts/tenants'])
      expect(server.requests.last.headers)
        .to include('x-wait-timeout' => '5', 'x-timeout-policy' => 'fail')
      expect { tenants.update('acme', name: 'Acme Inc') }
        .to raise_error(Permit::StateError, /\AThe PDP does not wait for update_tenant\./)
    end
  end
end
