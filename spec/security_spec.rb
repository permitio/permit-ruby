# frozen_string_literal: true

[OpenapiClient::PolicyRepoCreate, OpenapiClient::PolicyRepoRead].each do |model|
  RSpec.describe model do
    let(:fields) do
      required = { key: 'my-repository', credentials: OpenapiClient::SSHAuthData.new }
      required.merge!(id: '1', status: 'valid') if described_class == OpenapiClient::PolicyRepoRead
      required
    end

    it 'accepts Git shorthand, SSH, and HTTPS remotes' do
      %w[
        git@code.example.org:org/project.git
        dev-host:project.git
        ssh://git@dev-host:2222/project.git
        https://code.example.org/org/project.git
      ].each do |url|
        repository = described_class.new(fields.merge(url: url))
        expect(repository).to be_valid
        expect(repository.list_invalid_properties).to be_empty
      end
    end

    it 'rejects malformed URLs without partial-line or repeated-prefix matches' do
      invalid = [
        'git@host:projectXgit', 'host:.git', 'host:path', 'ssh://host:bad/path.git',
        'ftp://host/path.git', "host:path.git\ninvalid", "#{'a@' * 10_000}host:path.git"
      ]
      invalid.each do |url|
        expect { described_class.new(fields.merge(url: url)) }.to raise_error(ArgumentError, /url/)
      end
    end

    it 'applies the same validation when listing errors on a mutated object' do
      url = +'host:repo.git'
      repository = described_class.new(fields.merge(url: url))
      url.replace('invalid')
      expect(repository).not_to be_valid
      expect(repository.list_invalid_properties).to include(/invalid value for "url"/)
    end
  end
end

RSpec.describe OpenapiClient::ApiClient do
  subject(:transport) { described_class.new(OpenapiClient::Configuration.new) }

  it 'recognizes JSON subtypes without scanning unrelated content types' do
    expect(transport.json_mime?('Application/Problem+JSON; charset=utf-8')).to be(true)
    expect(transport.json_mime?('*/*')).to be(true)
    expect(transport.json_mime?('application/jsonp')).to be(false)
    expect(transport.json_mime?('text/plain; type=application/json')).to be(false)
    expect(transport.json_mime?('application/' * 10_000)).to be(false)
  end

  it 'handles long file names and removes both kinds of path separators' do
    name = 'report' * 10_000
    expect(transport.sanitize_filename(name)).to eq(name)
    expect(transport.sanitize_filename('C:\data/../report.json')).to eq('report.json')
    expect(transport.sanitize_filename('../..')).to eq('download')
    expect(transport.sanitize_filename(nil)).to eq('download')
  end

  it 'does not log request headers or follow redirects by default' do
    transport.config.debugging = true
    request = transport.build_request(:get, '/v2/api-key/scope')
    expect(request.options).to include(followlocation: false, verbose: false)
  end
end
