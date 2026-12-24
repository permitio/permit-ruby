# frozen_string_literal: true

require 'openssl'

# An authority that a test trusts, and that signs certificates for the servers of the test.
class TestAuthority
  # The certificate that a client has to trust.
  attr_reader :certificate

  # A store finds a certificate by the name, so two authorities in one store need two names.
  def initialize(name = 'Test authority')
    @key = OpenSSL::PKey::EC.generate('prime256v1')
    @certificate = issue(name, @key) do |certificate, extensions|
      certificate.issuer = certificate.subject
      extensions.issuer_certificate = certificate
      certificate.add_extension(extensions.create_extension('basicConstraints', 'CA:TRUE', true))
      certificate.add_extension(extensions.create_extension('keyUsage', 'keyCertSign', true))
    end
  end

  # The certificates of the system, and that of this authority.
  def store
    OpenSSL::X509::Store.new.tap do |store|
      store.set_default_paths
      store.add_cert(certificate)
    end
  end

  # What a server needs to speak TLS. `name` is such as `DNS:localhost` or `IP:127.0.0.1`.
  def server_context(name)
    key = OpenSSL::PKey::EC.generate('prime256v1')
    signed = issue(name, key) do |issued, extensions|
      issued.issuer = certificate.subject
      extensions.issuer_certificate = certificate
      issued.add_extension(extensions.create_extension('subjectAltName', name))
    end
    OpenSSL::SSL::SSLContext.new.tap { |context| context.add_certificate(signed, key) }
  end

  private

  def issue(name, key)
    certificate = OpenSSL::X509::Certificate.new
    certificate.version = 2
    certificate.serial = OpenSSL::BN.rand(64)
    certificate.subject = OpenSSL::X509::Name.new([['CN', name]])
    certificate.public_key = key
    certificate.not_before = Time.now - 60
    certificate.not_after = Time.now + 3600
    yield certificate, OpenSSL::X509::ExtensionFactory.new(nil, certificate)
    certificate.sign(@key, 'SHA256')
  end
end
