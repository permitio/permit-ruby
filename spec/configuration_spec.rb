# frozen_string_literal: true

RSpec.describe OpenapiClient::Configuration do
  subject(:config) { described_class.new }

  it 'uses a relative URL until a server has been configured' do
    expect(config.base_url).to eq('')
  end

  it 'removes redundant base path separators' do
    config.server_index = nil
    [nil, '', '/', '//'].each do |base_path|
      config.base_path = base_path
      expect(config.base_url).to eq('http://localhost')
    end
  end
end
