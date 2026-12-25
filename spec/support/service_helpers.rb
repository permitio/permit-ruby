# frozen_string_literal: true

require 'json'
require_relative 'stub_server'

# The replies of the shared cases in api-specs/conformance.
module SharedReplies
  FOLDER = File.expand_path('../../api-specs/conformance', __dir__)

  # The body of the reply of a case, such as `users.get/all`.
  def reply_for(id)
    cases = JSON.parse(File.read(File.join(FOLDER, "#{id[/\A\w+/]}.json"))).fetch('cases')
    cases.find { |row| row['id'] == id }.fetch('reply').fetch('body')
  end
end

# Gives an example a client whose API and PDP are one stub server.
RSpec.shared_context 'with a stub server' do
  include SharedReplies

  include_context 'with stub servers'

  let(:server) { stub_server }
  let(:permit) { client }

  # A client with these settings. It does not ask for the scope of its key.
  def client(**settings)
    Permit::Client.new(api_key: 'permit_key_of_a_spec', api_url: server.url, pdp_url: server.url,
                       project: 'default', environment: 'dev', **settings)
  end

  # Plans replies, each with a status and a body. Each one moves the clock of the SDK by so many
  # seconds, and takes no real time.
  def slow_replies(seconds, *replies)
    ahead = 0
    allow(internal('Deadline')).to(receive(:now).and_wrap_original { |now| now.call + ahead })
    replies.each do |status, body|
      server.answer do |socket|
        ahead += seconds
        socket.write(StubServer.http(status, body))
      end
    end
  end

  # What the server was asked, as `GET /v2/...`.
  def asked = server.requests.map { |request| "#{request.http_method} #{request.target}" }

  # The body of the last request.
  def sent = JSON.parse(server.requests.last.body)
end
