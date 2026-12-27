# frozen_string_literal: true

RSpec.describe 'Permit::Internal::Endpoint' do
  def endpoint(url, pdp: true)
    internal('Endpoint').new(url: URI(url), pdp: pdp, connections: nil)
  end

  it 'has an address without the path and without a usual port' do
    {
      'https://api.permit.io/base' => 'https://api.permit.io', 'http://pdp:80' => 'http://pdp',
      'https://host:80/' => 'https://host:80', 'http://[::1]:7766/a' => 'http://[::1]:7766'
    }.each { |url, address| expect(endpoint(url).address).to eq(address) }
  end

  {
    'http://pdp:7000' => true, 'http://10.0.0.1' => true, 'http://0.0.0.0' => true,
    'https://pdp' => false, 'http://localhost:7766' => false, 'http://127.0.0.1' => false,
    'http://[::1]' => false
  }.each do |url, in_clear|
    it "#{in_clear ? 'crosses' : 'does not cross'} a network without encryption for #{url}" do
      expect(endpoint(url).in_clear?).to be(in_clear)
    end
  end

  it 'knows the cloud PDP' do
    %w[https://cloudpdp.api.permit.io https://CloudPDP.api.permit.io./base].each do |url|
      expect(endpoint(url)).to be_cloud_pdp
      expect(endpoint(url, pdp: false)).not_to be_cloud_pdp
    end
    %w[https://pdp https://cloudpdp.api.permit.io.example.com].each do |url|
      expect(endpoint(url)).not_to be_cloud_pdp
    end
  end
end
