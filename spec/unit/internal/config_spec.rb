# frozen_string_literal: true

require 'support/test_authority'
require 'support/test_logger'
require 'tempfile'

RSpec.describe 'Permit::Internal::Config' do
  let(:settings) do
    { api_key: Permit::UNSET, api_url: Permit::UNSET, pdp_url: Permit::UNSET, project: nil,
      environment: nil, timeout: 30, api_timeout: nil, pdp_timeout: nil, max_retries: 3,
      max_backoff: 5, default_tenant: 'default', context: {}, facts_via_pdp: false,
      wait_for_sync: nil, sync_policy: nil, ca_file: nil, logger: nil }
  end

  # The settings of a client with a key and with these changes, in an environment with nothing.
  def config(env: {}, **changes)
    internal('Config').make(env: env, **settings, api_key: 'a-key', **changes)
  end

  # Without a cause, because Ruby prints that too, and its text can quote the setting.
  def refuse(text) = raise_error(ArgumentError, text) { |error| expect(error.cause).to be_nil }

  it 'has a default for everything but the key' do
    expect(config).to have_attributes(
      api_url: URI('https://api.permit.io'), pdp_url: URI('http://localhost:7766'), scope: nil,
      api_timeout: 30.0, pdp_timeout: 30.0, max_retries: 3, max_backoff: 5.0,
      default_tenant: 'default', context: {}, facts_via_pdp: false, wait: nil, store: nil
    )
  end

  describe 'the key and the URLs' do
    let(:env) do
      { 'PERMIT_API_KEY' => 'env-key', 'PERMIT_API_URL' => 'http://api:1/',
        'PERMIT_PDP_URL' => 'https://pdp:2/base//' }
    end

    it 'come from the environment, without the slash at the end' do
      found = config(env: env, api_key: Permit::UNSET)

      expect(found.api_key.reveal).to eq('env-key')
      expect(found).to have_attributes(api_url: URI('http://api:1'),
                                       pdp_url: URI('https://pdp:2/base'))
    end

    it 'come from the code if it has them' do
      found = config(env: env, api_url: 'https://a', pdp_url: 'https://b')

      expect(found.api_key.reveal).to eq('a-key')
      expect(found).to have_attributes(api_url: URI('https://a'), pdp_url: URI('https://b'))
    end

    it 'have their defaults if the environment has an empty text' do
      expect(config(env: { 'PERMIT_API_URL' => '' }).api_url).to eq(URI('https://api.permit.io'))
    end

    it 'are never taken from the environment instead of a value that is not valid' do
      %i[api_key api_url pdp_url].each do |name|
        expect { config(env: env, name => nil) }.to refuse("#{name} is nil. Use a String.")
        expect { config(env: env, name => ' ') }.to refuse("#{name} is blank. It needs a value.")
      end
    end
  end

  it 'needs a key' do
    [{}, { 'PERMIT_API_KEY' => '' }].each do |env|
      expect { config(env: env, api_key: Permit::UNSET) }
        .to refuse('There is no API key. Pass api_key, or set PERMIT_API_KEY.')
    end
  end

  ['canary key', "canary\n", "canary\u00E9", "canary\0", "canary\x7F"].each do |key|
    it "refuses the key #{key.inspect} without quoting it" do
      text = ' holds a space, a line break or another character that an API key does not have.'

      expect { config(api_key: key) }.to refuse("api_key#{text}")
      expect { config(env: { 'PERMIT_API_KEY' => key }, api_key: Permit::UNSET) }
        .to refuse("PERMIT_API_KEY#{text}")
    end
  end

  {
    'localhost:7766' => 'must start with http:// or https://.',
    'ftp://canary' => 'must start with http:// or https://.',
    '/canary' => 'must start with http:// or https://.',
    'https://' => 'needs a valid host and port.',
    'https:///canary' => 'needs a valid host and port.',
    'https://canary:0' => 'needs a valid host and port.',
    'https://canary:65536' => 'needs a valid host and port.',
    'https://user:canary@host' => 'must not hold a user name or password.',
    'https://canary@host' => 'must not hold a user name or password.',
    'https://host?canary' => 'must not hold a query or a fragment.',
    'https://host/#canary' => 'must not hold a query or a fragment.',
    'https://host/a//canary' => 'must not hold an empty or dot segment in its path.',
    'https://host/../canary' => 'must not hold an empty or dot segment in its path.',
    'https://ho st/canary' => 'is not a valid URL. Check it for spaces and line breaks.',
    "https://host/canary\n" => 'is not a valid URL. Check it for spaces and line breaks.'
  }.each do |url, text|
    it "refuses the URL #{url.inspect} without quoting it" do
      expect { config(api_url: url) }.to refuse("api_url #{text}")
      expect { config(pdp_url: url) }.to refuse("pdp_url #{text}")
      expect { config(env: { 'PERMIT_PDP_URL' => url }) }.to refuse("PERMIT_PDP_URL #{text}")
    end
  end

  it 'reads a URL with very many slashes at once' do
    url = "https://host#{'/' * 100_000}"

    Timeout.timeout(1) do
      expect(config(api_url: url).api_url).to eq(URI('https://host'))
      expect { config(api_url: "#{url}canary") }
        .to refuse('api_url must not hold an empty or dot segment in its path.')
    end
  end

  describe 'the times' do
    it 'can differ for the API and the PDP' do
      expect(config(timeout: 2, pdp_timeout: Rational(1, 2)))
        .to have_attributes(api_timeout: 2.0, pdp_timeout: 0.5)
      expect(config(api_timeout: 7)).to have_attributes(api_timeout: 7.0, pdp_timeout: 30.0)
    end

    it 'are at most a year' do
      expect(config(timeout: 1e300, max_backoff: Float::INFINITY))
        .to have_attributes(api_timeout: 31_536_000.0, max_backoff: 31_536_000.0)
    end

    {
      0 => '0', -1 => '-1', Float::NAN => 'NaN', Complex(1, 1) => '1+1i', '30' => 'a String',
      true => 'true'
    }.each do |value, shown|
      it "refuse #{value.inspect}" do
        text = "is #{shown}. Use a number of seconds above 0."

        expect { config(timeout: value) }.to refuse("timeout #{text}")
        expect { config(api_timeout: value) }.to refuse("api_timeout #{text}")
        expect { config(pdp_timeout: value) }.to refuse("pdp_timeout #{text}")
      end
    end

    it 'can be 0 only for the wait between two attempts' do
      expect(config(max_backoff: 0).max_backoff).to eq(0.0)
      expect { config(max_backoff: -1) }
        .to refuse('max_backoff is -1. Use a number of seconds from 0.')
      expect { config(timeout: nil) }.to refuse('timeout is nil. Use a number of seconds above 0.')
    end
  end

  it 'refuses a number of retries that is no Integer from 0' do
    { -1 => '-1', 1.5 => 'a Float', nil => 'nil', '3' => 'a String' }.each do |value, shown|
      expect { config(max_retries: value) }
        .to refuse("max_retries is #{shown}. Use an Integer from 0.")
    end
  end

  describe 'the scope' do
    it 'can be a project, with an environment or without' do
      expect(config(project: 'p', environment: 'e').scope).to eq(Permit::Scope.new('p', 'e'))
      expect(config(project: 'p').scope).to eq(Permit::Scope.new('p', nil))
    end

    {
      { environment: 'e' } => 'environment needs project.',
      { project: ' ' } => 'project is blank. It needs a value.',
      { project: '..' } => /\Aproject is or holds a part that is only/,
      { project: 'a/b' } => /\Aproject /,
      { project: 'p', environment: "e\n" } => /\Aenvironment /
    }.each do |changes, text|
      it "refuses #{changes}" do
        expect { config(**changes) }.to refuse(text)
      end
    end
  end

  describe 'the facts' do
    it 'can wait for the PDP container' do
      wait = config(facts_via_pdp: true, wait_for_sync: 1.5, sync_policy: :fail).wait

      expect(wait.headers).to eq('X-Wait-Timeout' => '1.5', 'X-Timeout-Policy' => 'fail')
      expect(config(facts_via_pdp: true, wait_for_sync: 0).wait.headers)
        .to eq('X-Wait-Timeout' => '0')
    end

    {
      { facts_via_pdp: nil } => /\Afacts_via_pdp is nil\./,
      { facts_via_pdp: 'true' } => /\Afacts_via_pdp is a String\./,
      { wait_for_sync: 5 } => 'wait_for_sync needs facts_via_pdp: true.',
      { facts_via_pdp: true, sync_policy: :fail } => 'sync_policy needs wait_for_sync.',
      { facts_via_pdp: true, wait_for_sync: -1 } =>
        'wait_for_sync is -1. Use a number of seconds from 0.',
      { facts_via_pdp: true, wait_for_sync: 1, sync_policy: :stop } =>
        'The sync policy is neither :ignore nor :fail.'
    }.each do |changes, text|
      it "refuse #{changes}" do
        expect { config(**changes) }.to refuse(text)
      end
    end
  end

  it 'takes a default tenant or none' do
    expect(config(default_tenant: nil).default_tenant).to be_nil
    expect { config(default_tenant: '') }.to refuse('default_tenant is blank. It needs a value.')
    expect { config(default_tenant: 5) }.to refuse('default_tenant is an Integer. Use a String.')
  end

  it 'copies the context' do
    context = { region: { name: +'eu' } }
    found = config(context: context).context
    context[:region][:name] << '-west'

    expect(found).to eq('region' => { 'name' => 'eu' })
    expect(found).to be_frozen
    expect { config(context: nil) }.to refuse(/\Acontext is nil\./)
  end

  describe 'ca_file' do
    let(:system) { TestAuthority.new('System') }
    let(:own) { TestAuthority.new('Own') }

    # Yields the path of a file with the certificates of these authorities.
    def file_of(*authorities)
      Tempfile.create('ca') do |file|
        file.write(authorities.map { |authority| authority.certificate.to_pem }.join)
        file.flush
        yield file.path
      end
    end

    # OpenSSL finds the certificates of the system with this variable.
    around do |example|
      before = ENV.fetch('SSL_CERT_FILE', nil)
      file_of(system) do |path|
        ENV['SSL_CERT_FILE'] = path
        example.run
      end
    ensure
      ENV['SSL_CERT_FILE'] = before
    end

    # Whether a client with a file of these authorities trusts `own`, and `system`.
    def trusted(*authorities)
      store = file_of(*authorities) { |path| config(ca_file: path).store }
      [own, system].map { |authority| store.verify(authority.certificate) }
    end

    it 'takes the place of the certificates of the system' do
      expect(trusted(own)).to eq([true, false])
    end

    it 'can have the certificates of several authorities' do
      expect(trusted(own, system)).to eq([true, true])
    end

    {
      'a file that does not exist' => '/nowhere/canary', 'a file of another kind' => __FILE__,
      'an empty text' => '', 'an Integer' => 5, 'a zero byte' => "canary\0"
    }.each do |what, path|
      it "refuses #{what}" do
        expect { config(ca_file: path) }
          .to refuse('ca_file is not the path of a readable PEM file with certificates.')
      end
    end
  end

  it 'refuses a logger that cannot log' do
    expect(config(logger: TestLogger.new).log).to be_a(internal('Log'))
    expect { config(logger: $stderr) }.to refuse('logger has no method debug?.')
  end
end
