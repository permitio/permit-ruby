# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::RelationshipTuples do
  include_context 'with a stub server'

  let(:tuples) { permit.relationship_tuples }
  let(:in_folder) { { subject: 'folder:f1', relation: 'parent', object_key: 'document:doc-1' } }

  describe '#create' do
    it 'refuses a nil tenant instead of creating the instances without one' do
      expect { tuples.create(**in_folder, tenant: nil) }
        .to raise_error(ArgumentError, 'RelationshipTupleCreate.tenant is nil. Leave it out.')
      expect(server.requests).to be_empty
    end

    it 'says that the field for the object is object_key' do
      expect { tuples.create(subject: 'folder:f1', relation: 'parent', object: 'document:doc-1') }
        .to raise_error(ArgumentError, 'tuple has no field "object". Use object_key.')
    end
  end

  describe '#delete' do
    it 'takes the names of a tuple that was read' do
      server.reply(200, [reply_for('relationshipTuples.create/all')])
      server.reply(204)
      tuples.list.each do |tuple|
        tuples.delete(tuple.to_h.slice(:subject, :relation, :object_key))
      end

      expect(sent).to eq('subject' => 'folder:f1', 'relation' => 'parent',
                         'object' => 'document:doc-1')
    end
  end

  describe 'the calls for several tuples' do
    it 'name the tuple that is not valid, and send none' do
      %i[bulk_create bulk_delete].each do |name|
        expect { tuples.public_send(name, [in_folder, { subject: 'folder:f1' }]) }
          .to raise_error(ArgumentError, 'tuples[1]: missing keyword: :object_key, :relation')
      end
      expect(server.requests).to be_empty
    end

    it 'leave it to the API to refuse an empty list' do
      2.times { server.reply(422) }

      expect { tuples.bulk_create([]) }.to raise_error(Permit::ValidationError)
      expect(sent).to eq('operations' => [])
      expect { tuples.bulk_delete([]) }.to raise_error(Permit::ValidationError)
      expect(sent).to eq('idents' => [])
    end
  end

  describe 'the iterators' do
    it 'never ask for more than 100 items at once' do
      2.times { server.reply(200, { data: [] }) }
      tuples.all(per_page: 5000).to_a
      tuples.all_detailed(per_page: 5000).to_a

      expect(asked).to all end_with('?page=1&per_page=100')
    end
  end
end
