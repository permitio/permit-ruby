# frozen_string_literal: true

RSpec.describe Permit::Scope do
  def load(**fields)
    described_class.load({ 'organization_id' => 'o' }.merge(fields.transform_keys(&:to_s)), 'at')
  end

  def refuse(text) = raise_error(internal('Malformed'), text)

  it 'reads what an API key belongs to' do
    expect(load(project_id: 'p', environment_id: 'e')).to eq(described_class.new('p', 'e'))
    expect(load(project_id: 'p', environment_id: nil)).to eq(described_class.new('p', nil))
    expect(load).to eq(described_class.new(nil, nil))
  end

  it 'refuses a reply of another form' do
    expect { described_class.load([], 'at') }.to refuse('at is an Array')
    expect { load(organization_id: nil) }.to refuse('at.organization_id is null')
    expect { load(project_id: 5) }.to refuse('at.project_id is an Integer')
  end

  it 'refuses a project or an environment that cannot be a part of a URL' do
    expect { load(project_id: '') }.to refuse('at.project_id is blank')
    expect { load(project_id: 'p', environment_id: ' ') }.to refuse('at.environment_id is blank')
    expect { load(project_id: 'a/b') }.to refuse('at.project_id holds a slash')
  end
end
