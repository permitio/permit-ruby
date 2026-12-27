# frozen_string_literal: true

require 'support/kit_replies'
require 'support/markdown_page'
require 'support/subprocess'

# An example runs the block of Ruby code that its tag `runs` names, in a process of its own.
RSpec.describe 'README.md and the pages in docs/' do
  include Subprocess

  include_context 'with a server that answers everything'

  let(:samples) do
    MarkdownPage.all.flat_map(&:blocks).select { |block| block.language == 'ruby' }
  end
  let(:sample) { |example| samples.find { |block| block.name == example.metadata[:runs] }.code }

  # Returns what the sample prints. It gets a client, unless it makes one or is a spec.
  def play(before: '', after: '')
    client = 'permit = Permit::Client.new' unless sample.match?(/Client\.new|RSpec\.describe/)
    run_ruby(["require 'permit-sdk'", client, before, sample, after].join("\n"), env: environment)
  end

  # What the server was asked, as `POST /allowed {...}`, without the question for the scope.
  def asked
    server.requests.reject { |request| request.target == KitReplies::SCOPE }.map do |request|
      "#{request.http_method} #{request.target} #{request.body}".strip
    end
  end

  it 'names a line for the Gemfile that takes this version', runs: 'README.md: Install' do
    name, range = play(before: 'def gem(*words) = puts(words)').lines(chomp: true)

    expect(name).to eq('permit-sdk')
    expect(Gem::Requirement.new(range))
      .to be_satisfied_by(Gem::Version.new(Permit::VERSION).release)
  end

  describe 'the permission checks' do
    let(:acme) { '"tenant":"acme","context":{"tenant":"acme"}' }

    it 'prints an allowed first check', runs: 'README.md: Check your first permission' do
      expect(play).to eq("Allowed\n")
      expect(asked).to eq(
        ['POST /allowed {"user":{"key":"alice"},"action":"read",' \
         '"resource":{"type":"document","tenant":"default","context":{"tenant":"default"}}}']
      )
    end

    it 'prints a denied first check', runs: 'README.md: Check your first permission' do
      server.reply(200, { allow: false })

      expect(play).to eq("Denied\n")
    end

    it 'checks with attributes and a tenant', runs: 'README.md: Permission checks' do
      expect(play).to eq("Alice may read the report\n")
      expect(asked).to eq(
        ['POST /allowed {"user":{"key":"alice","attributes":{"department":"finance"}},' \
         "\"action\":\"read\",\"resource\":{\"type\":\"document\",\"key\":\"report-7\",#{acme}}," \
         '"context":{"ip":"192.0.2.7"}}']
      )
    end

    it 'prints nothing if the PDP denies it', runs: 'README.md: Permission checks' do
      server.reply(200, { allow: false })

      expect(play).to eq('')
    end

    it 'filters a list', runs: 'README.md: Many objects' do
      server.reply(200, { allow: [{ allow: true }, { allow: false }] })

      expect(play).to eq("Budget\n")
      expect(asked.first).to include("\"key\":\"report-7\",#{acme}", "\"key\":\"report-8\",#{acme}")
    end

    it 'makes several checks', runs: 'README.md: Many objects (2)' do
      server.reply(200, { allow: [{ allow: true }, { allow: false }] })

      expect(play(after: 'p may_read, may_delete')).to eq("true\nfalse\n")
    end

    it 'asks what a user may do', runs: 'README.md: Other questions' do
      server.reply(200, { '__tenant:acme' => { permissions: ['document:read'] } })
      server.reply(200, [{ key: 'acme' }])
      server.reply(200, { allowed_tenants: [{ allow: true, tenant: { key: 'acme' } }] })

      expect(play).to eq("__tenant:acme: document:read\nacme\nacme\n")
      expect(asked.first)
        .to eq('POST /user-permissions {"user":{"key":"alice"},"tenants":["acme"]}')
    end

    it 'asks who may do something', runs: 'README.md: Other questions (2)' do
      held = { user: 'alice', tenant: 'acme', resource: '__tenant:acme', role: 'viewer' }
      server.reply(200, { resource: 'document:report-7', tenant: 'acme', users: { alice: [held] } })

      expect(play).to eq("alice\n")
    end

    it 'checks a URL', runs: 'README.md: Other questions (3)' do
      server.reply(200, { allow: false })

      expect(play).to eq("No access\n")
      expect(play).to eq('')
    end

    it 'asks an AuthZEN decision for its answer', runs: 'README.md: AuthZEN' do
      server.reply(200, { decision: false })

      expect(play).to eq('')
      expect(play).to eq("Alice may read the report\n")
    end

    it 'checks with a shorter time limit', runs: 'docs/http-client.md: Time limits' do
      play

      expect(asked.first).to start_with('POST /allowed ')
    end
  end

  describe 'the failures' do
    it 'gives no access without a decision', runs: 'README.md: When a call fails' do
      server.reply(401)

      expect(play(after: "p may_read?(permit, 'alice', 'document')"))
        .to eq('No access, because the check failed: check: status 401. ' \
               "Check that the PDP runs with the same API key as this client.\nfalse\n")
    end

    it 'gives access after a decision', runs: 'README.md: When a call fails' do
      expect(play(after: "p may_read?(permit, 'alice', 'document')")).to eq("true\n")
    end

    it 'creates a user who is missing', runs: 'README.md: When a call fails (2)' do
      server.reply(200, KitReplies.scope)
      server.reply(404, { error_code: 'NOT_FOUND' })

      expect(play).to eq('')
      expect(asked).to eq(['PATCH /v2/facts/p/e/users/alice {"email":"alice@example.com"}',
                           'POST /v2/facts/p/e/users {"email":"alice@example.com","key":"alice"}'])
    end

    it 'prints the fields that failed', runs: 'README.md: When a call fails (2)' do
      server.reply(200, KitReplies.scope)
      server.reply(422, { detail: [{ loc: %w[body email], msg: 'not an email', type: 'value' }] })

      expect(play).to eq("body.email: not an email\n")
    end

    it 'sets the time limits', runs: 'README.md: Time limits and repeats' do
      expect(play(after: 'p allowed')).to eq("true\n")
    end
  end

  describe 'the users and roles' do
    let(:users) { '/v2/facts/p/e/users' }
    let(:role) { '{"role":"viewer","tenant":"acme"}' }
    let(:held) { { 'key' => 'alice', 'role' => 'viewer', 'tenant' => 'acme' } }

    it 'saves a user and gives them a role', runs: 'README.md: Users and roles' do
      expect(play).to eq("Welcome!\nviewer in acme\n")
      expect(asked).to eq(
        ['POST /v2/facts/p/e/tenants {"key":"acme","name":"Acme Inc."}',
         "PUT #{users}/alice " \
         '{"email":"alice@example.com","first_name":"Alice","key":"alice"}',
         "POST #{users}/alice/roles #{role}",
         'GET /v2/facts/p/e/role_assignments?user=alice&page=1&per_page=1000',
         'GET /v2/facts/p/e/role_assignments?user=alice&page=2&per_page=1000',
         "DELETE #{users}/alice/roles #{role}"]
      )
    end

    it 'sets up a resource and a role', runs: 'README.md: Resources and roles in code' do
      play

      expect(asked).to eq(
        ['POST /v2/schema/p/e/resources ' \
         '{"actions":{"read":{},"pay":{}},"key":"invoice","name":"Invoice"}',
         'POST /v2/schema/p/e/roles ' \
         '{"key":"accountant","name":"Accountant","permissions":["invoice:read"]}',
         'POST /v2/schema/p/e/roles/accountant/permissions {"permissions":["invoice:pay"]}']
      )
    end

    it 'reads lists', runs: 'README.md: Lists' do
      expect(play).to eq("1 of 1\nalice\nalice: no email\n")
      expect(asked).to eq(
        ["GET #{users}?role=viewer&page=1&per_page=50", "GET #{users}?page=1&per_page=100",
         "GET #{users}?page=2&per_page=100", "GET #{users}?page=1&per_page=100",
         "GET #{users}?page=2&per_page=100"]
      )
    end

    it 'clears a field', runs: 'README.md: nil, and a value that is not set' do
      play

      expect(asked).to eq(["PATCH #{users}/alice {\"first_name\":\"Ann\",\"last_name\":null}"])
    end

    it 'leaves out a filter that is nil', runs: 'README.md: nil, and a value that is not set (2)' do
      play(before: "ENV.delete('ROLE')")
      play(before: "ENV['ROLE'] = 'viewer'")

      expect(asked).to eq(["GET #{users}?search=example.com&page=1",
                           "GET #{users}?role=viewer&search=example.com&page=1"])
    end

    it 'stores and reads attributes', runs: 'README.md: Attributes' do
      held['attributes'] = { 'level' => 3 }

      expect(play(after: 'p level')).to eq("3\n")

      expect(asked).to eq(
        ["PUT #{users}/alice {\"attributes\":{\"level\":3,\"teams\":[\"finance\",\"audit\"]," \
         '"address":{"country":"NL"}},"key":"alice"}', "GET #{users}/alice"]
      )
    end

    it 'waits for the PDP', runs: 'README.md: See a change in the next check' do
      expect(play(after: 'p allowed')).to eq("true\n")
      expect(asked.first)
        .to eq('POST /facts/users/alice/roles {"role":"viewer","tenant":"default"}')
      expect(server.requests.first.headers)
        .to include('x-wait-timeout' => '5', 'x-timeout-policy' => 'fail')
    end

    it 'uses another environment', runs: 'README.md: Another project or environment' do
      expect(play).to eq("alice\n")
      expect(asked).to eq(['GET /v2/facts/my-project/staging/users/alice'])
    end
  end

  describe 'the settings' do
    it 'writes a line for each request', runs: 'README.md: Log' do
      printed = play(after: "permit.users.get('alice')")

      expect(printed.gsub(/\d+ ms/, '12 ms')).to include(
        'get_user GET /v2/facts/{proj_id}/{env_id}/users/{user_id}: status 200, attempt 1, 12 ms'
      )
    end

    it 'hides personal data', runs: 'README.md: Personal data and secrets' do
      held['email'] = 'alice@example.com'

      expect(play)
        .to match(/\A#<Permit::Models::UserRead .*email=\[REDACTED\],.* key="alice",.*>\n\z/)
    end
  end

  describe 'Rails and tests' do
    let(:rails) do
      <<~RUBY
        class ApplicationController
          def self.rescue_from(error, with:) = define_method(:rescued) { [error, with] }
          def params = { id: '7' }
          def current_user = Struct.new(:id).new(1)
          def head(status) = puts(status)
          def render(plain:) = puts(plain)
          def logger = Class.new { def error(text) = puts(text) }.new

          def answer
            show
          rescue rescued.first => e
            send(rescued.last, e)
          end
        end
        Report = Struct.new(:id, :account_key, :title) { def self.find(id) = new(id, 'acme', 'Budget') }
        PERMIT = Permit::Client.new
      RUBY
    end

    it 'creates one client', runs: 'README.md: Rails, threads and workers' do
      printed = play(before: 'module Rails; def self.logger = nil; end',
                     after: "p PERMIT.check('alice', 'read', 'document')")

      expect(printed).to eq("true\n")
    end

    it 'answers in a controller', runs: 'README.md: Rails, threads and workers (2)' do
      server.reply(200, { allow: true })
      server.reply(200, { allow: false })
      server.reply(403)

      expect(play(before: rails, after: '3.times { ReportsController.new.answer }')).to eq(
        "Budget\nforbidden\nNo access, because a call to Permit failed: check: status 403. " \
        "Check that the PDP runs with the same API key as this client.\nservice_unavailable\n"
      )
    end

    it 'tests an application', runs: 'README.md: Tests of your application' do
      printed = play(before: "require 'rspec/core'",
                     after: "exit(RSpec::Core::Runner.run(['--options', File::NULL]))")

      expect(printed).to include('2 examples, 0 failures')
    end
  end

  describe 'docs/adding-operations.md' do
    it 'shows the code of the service', runs: 'docs/adding-operations.md: The service' do
      file = File.join(MarkdownPage::ROOT, 'lib/permit/services/users.rb')
      code = File.read(file).gsub(/^ *#.*\n/, '')
      methods = sample.split("\n\n").map { |part| part.sub(/^    end\n  end\nend\n\z/, '') }

      expect(code).to include(*methods)
    end

    it 'shows a service that runs', runs: 'docs/adding-operations.md: The service' do
      # It defines methods again that the SDK has already.
      play(before: '$VERBOSE = nil', after: <<~RUBY)
        permit.users.all.first
        permit.users.create(key: 'a b')
        permit.users.delete('a b')
        permit.users.bulk_delete(['a b'])
      RUBY

      expect(asked).to eq(
        ['GET /v2/facts/p/e/users?page=1&per_page=100', 'POST /v2/facts/p/e/users {"key":"a b"}',
         'DELETE /v2/facts/p/e/users/a%20b', 'DELETE /v2/facts/p/e/bulk/users {"idents":["a b"]}']
      )
    end

    it 'shows a spec that passes', runs: 'docs/adding-operations.md: The tests' do
      folder = File.join(MarkdownPage::ROOT, 'spec')
      printed = play(before: "$LOAD_PATH << #{folder.dump}; require 'rspec/core'",
                     after: "exit(RSpec::Core::Runner.run(['--options', File::NULL]))")

      expect(printed).to include('1 example, 0 failures')
    end
  end

  describe 'the texts' do
    let(:readme) { MarkdownPage.new('README.md') }

    it 'has an example here for each block of Ruby code' do
      tested = RSpec.world.all_examples.filter_map { |example| example.metadata[:runs] }

      expect(tested.uniq).to match_array(samples.map(&:name))
    end

    MarkdownPage.all.each do |page|
      it "names the language of each block of code in #{page.path}" do
        expect(page.blocks.map(&:language) - %w[ruby sh]).to be_empty
      end

      it "has only links in #{page.path} that lead somewhere" do
        broken = page.links.reject do |link|
          next true if link.start_with?('https://')

          file, anchor = link.split('#', 2)
          path = file.empty? ? page.path : File.join(File.dirname(page.path), file)
          File.exist?(File.join(MarkdownPage::ROOT, path)) &&
            (anchor.nil? || MarkdownPage.new(path).anchors.include?(anchor))
        end

        expect(broken).to eq([])
      end
    end

    # YARD does not change relative links, so they would lead nowhere on the site.
    it 'has a title page of the reference with whole URLs and with classes that exist' do
      page = MarkdownPage.new('docs/reference.md')
      classes = page.sections.values.join.scan(/`(Permit::[\w:]+)`/).flatten

      expect(page.links).to all(start_with('https://'))
      expect(classes.map { |name| Object.const_get(name).name }).to eq(classes)
    end

    # The check of the types in CI hides the parameters of the methods.
    it 'has every setting of the client in the README', :unhooked do
      settings = Permit::Client.instance_method(:initialize).parameters.map(&:last)

      expect(readme.sections['Settings']).to include(*settings.map { |name| "`#{name}`" })
    end

    it 'has every error in the README' do
      errors = Permit.constants.map { |name| Permit.const_get(name) }
      errors.select! { |item| item.is_a?(Class) && item <= Permit::Error }

      expect(readme.sections['When a call fails']).to include(*errors.map { |error| "`#{error}`" })
    end

    it 'has an example for every service in the README' do
      services = Permit::Services.constants.map do |name|
        name.to_s.gsub(/(?<=[a-z])(?=[A-Z])/, '_').downcase
      end

      expect(readme.sections['Examples'])
        .to include(*services.map { |name| "[`#{name}`](examples/#{name}.rb)" })
    end
  end

  describe 'the decisions of AuthZEN' do
    # What is behind the arguments of a call. The text starts with their parenthesis.
    def behind_arguments(text)
      steps = { '(' => 1, ')' => -1 }
      depth = 0
      last = text.each_char.find_index { |char| (depth += steps.fetch(char, 0)).zero? }
      text[(last + 1)..]
    end

    # The code that takes a decision object, or a list of them, for the answer.
    def mistakes(code)
      names = code.scan(/^\s*(\w+) = (?:\w+\.)*auth_zen\.evaluation/).flatten
      before, *calls = code.split(/\bauth_zen\.evaluations?(?=\()/)
      code = [before, *calls.map { |call| behind_arguments(call) }].join('found')
      code = code.gsub(/\b(?:\w+\.)+found\b/, 'found')
      object = /\b(?:#{['found', *names].join('|')})\b/
      code.scan(/(?:\b(?:if|unless|while|until|and|or|not)|&&|\|\||!) *#{object}(?!\.)/) +
        code.scan(/#{object} *(?:\?|&&|\|\||\band\b|\bor\b)/) +
        code.scan(/#{object}\.(?:all|any|none|one)\?(?! *[({])/)
    end

    it 'finds the two mistakes that docs/decisions.md names' do
      page = File.read(File.join(MarkdownPage::ROOT, 'docs/decisions.md'))
      rows = page.scan(/^\| `(if [^`]+)` \| (\*\*Always)?/)

      expect(rows.size).to eq(5)
      rows.each { |code, wrong| expect(mistakes(code).any?).to be(!wrong.nil?), code }
    end

    it 'asks each decision for its answer' do
      examples = Dir[File.join(MarkdownPage::ROOT, 'examples/*.rb')].map { |path| File.read(path) }

      expect([*samples.map(&:code), *examples].flat_map { |code| mistakes(code) }).to be_empty
    end
  end
end
