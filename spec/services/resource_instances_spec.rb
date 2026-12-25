# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::ResourceInstances do
  include_context 'with a stub server'

  let(:document) { reply_for('resourceInstances.get/all') }

  it 'takes an instance with its resource' do
    server.reply(200, document)
    server.reply(200, document)
    server.reply(204)
    permit.resource_instances.get('document:doc-1')
    permit.resource_instances.update('document:doc-1', attributes: {})
    permit.resource_instances.delete('document:doc-1')

    expect(asked.map { |line| line.split.first }).to eq(%w[GET PATCH DELETE])
    expect(asked.map { |line| line.split.last }.uniq)
      .to eq(['/v2/facts/default/dev/resource_instances/document%3Adoc-1'])
  end

  describe '#get' do
    it 'refuses the key detailed alone, because its path is that of the detailed list' do
      message = "instance_id is 'detailed', and the API reads that path as list_detailed. Name " \
                'the instance with its resource, such as document:detailed.'

      [permit, client(facts_via_pdp: true)].product(['detailed', :detailed]) do |one, key|
        expect { one.resource_instances.get(key) }.to raise_error(ArgumentError, message)
      end
      expect(server.requests).to be_empty
    end

    it 'takes the key detailed with its resource, or for a change' do
      2.times { server.reply(200, document) }
      server.reply(204)
      permit.resource_instances.get('document:detailed')
      permit.resource_instances.update('detailed', attributes: {})
      permit.resource_instances.delete('detailed')

      path = '/v2/facts/default/dev/resource_instances'
      expect(asked).to eq(["GET #{path}/document%3Adetailed", "PATCH #{path}/detailed",
                           "DELETE #{path}/detailed"])
    end
  end

  describe '#list_detailed' do
    it 'counts the instances, also with one item on the page' do
      server.reply(200, reply_for('resourceInstances.listDetailed/all'))
      page = permit.resource_instances.list_detailed(tenant: 'acme', per_page: 1)

      expect(page.total_count).to eq(7)
      expect(page.first.relationships.map(&:subject)).to eq(['folder:f1'])
      expect(asked).to eq(['GET /v2/facts/default/dev/resource_instances/detailed?' \
                           'tenant=acme&page=1&per_page=1'])
    end
  end

  describe '#all' do
    it 'searches for one text or for several' do
      2.times { server.reply(200, []) }
      permit.resource_instances.all(search: 'doc-1').to_a
      permit.resource_instances.all(search: %w[doc-1 doc-2]).to_a

      expect(asked.map { |line| line[/\?(.*)&page=1/, 1] })
        .to eq(['search=doc-1', 'search=doc-1&search=doc-2'])
    end
  end

  describe '#bulk_replace' do
    it 'names the instance that has no tenant, and sends none of them' do
      whole = { key: 'doc-1', resource: 'document', tenant: 'acme' }

      expect { permit.resource_instances.bulk_replace([whole, whole.except(:tenant)]) }
        .to raise_error(ArgumentError, 'instances[1]: missing keyword: :tenant')
      expect(server.requests).to be_empty
    end
  end

  describe '#update' do
    it 'removes all attributes for nil, and none if they are left out' do
      2.times { server.reply(200, document) }
      permit.resource_instances.update('document:doc-1', attributes: nil)
      permit.resource_instances.update('document:doc-1')

      expect(server.requests.map(&:body)).to eq(['{"attributes":null}', '{}'])
    end
  end

  describe '#wait_for_sync' do
    let(:instances) { client(facts_via_pdp: true).resource_instances }
    let(:waiting) { instances.wait_for_sync(5, policy: :fail) }

    it 'waits for a new instance and for a changed one' do
      2.times { server.reply(200, document) }
      waiting.create(key: 'doc-1', resource: 'document', tenant: 'acme')
      waiting.update('document:doc-1', attributes: {})

      waits = server.requests.map { |one| one.headers.slice('x-wait-timeout', 'x-timeout-policy') }
      expect(asked).to eq(['POST /facts/resource_instances',
                           'PATCH /facts/resource_instances/document%3Adoc-1'])
      expect(waits).to eq([{ 'x-wait-timeout' => '5', 'x-timeout-policy' => 'fail' }] * 2)
    end

    {
      all: [], all_detailed: [], bulk_delete: [['document:doc-1']], bulk_replace: [[]],
      delete: ['document:doc-1'], get: ['document:doc-1'], list: [], list_detailed: []
    }.each do |name, arguments|
      it "refuses #{name}, for which the PDP does not wait" do
        expect { waiting.public_send(name, *arguments) }
          .to raise_error(Permit::StateError, /Call it on the service without wait_for_sync/)
        expect(server.requests).to be_empty
      end
    end
  end
end
