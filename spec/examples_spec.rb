# frozen_string_literal: true

require 'support/kit_replies'
require 'support/subprocess'

# Runs each program in examples/ in a process of its own.
RSpec.describe 'examples/' do
  include Subprocess

  include_context 'with a server that answers everything'

  def play(name)
    file = File.expand_path("../examples/#{name}.rb", __dir__)
    # proxy_configs.rb takes the credential of a service from this variable.
    run_program(file, env: { **environment, 'REPORTS_TOKEN' => 'token_of_a_spec' })
  end

  Dir.glob('*.rb', base: File.expand_path('../examples', __dir__)).each do |file|
    it "runs #{file}, and Ruby warns about nothing" do
      printed = play(File.basename(file, '.rb'))

      expect(printed).not_to match(/warning:|\A\z/)
      expect(server.requests).not_to be_empty
    end
  end

  it 'gives no access in check.rb if the PDP denies it, or does not answer' do
    server.reply(200, { allow: false })

    expect(play('check')).to include('alice may read documents: false',
                                     'alice may read report-7: true', 'Without a PDP: false')
  end

  it 'keeps in users.rb a user that was there before' do
    server.always do |request|
      status, body = KitReplies.to(request)
      [request.http_method == 'PUT' ? 200 : status, body]
    end

    expect(play('users')).to start_with("carol is back\n")
    expect(server.requests.map { |request| "#{request.http_method} #{request.target}" })
      .not_to include('DELETE /v2/facts/p/e/users/carol')
  end
end
