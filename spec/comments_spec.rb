# frozen_string_literal: true

require 'support/comment_samples'
require 'support/kit_replies'
require 'support/subprocess'

# The samples run in a process of their own. The tag `about` names the class or the method whose
# sample an example runs.
RSpec.describe 'The samples in the comments of lib/' do
  include Subprocess

  include_context 'with a server that answers everything'

  let(:sample) { |example| CommentSamples.all.fetch(example.metadata[:about]) }

  # What the comments behind the lines of the sample say that these return.
  let(:promised) { sample.scan(/# => (\[.*\]|\w+)/).join("\n").concat("\n") }

  # What an application has, and the samples only name.
  let(:application) do
    <<~RUBY
      require 'permit-sdk'

      PERMIT = Permit::Client.new(facts_via_pdp: true)
      Row = Struct.new(:id, :account_key)

      def permit = PERMIT
      def user = Row.new(7)
      def role = Row.new('1' * 32)
      def tenant = role
      def reports = [Row.new(7, 'acme'), Row.new(8, 'acme')]
      def token = 'token_of_a_spec'
      def invite = permit.user_invites.get(role.id)
      def found = [Permit::AuthZenResource.new(type: 'document', id: 'report-7')]
      def questions
        [{ subject: { type: 'user', id: 'jane' }, action: 'read', resource: { type: 'document' } }]
      end
      def head(status) = puts(status)
      def show_report = puts('The report')
      def show_all = puts('All reports')

      # Runs a sample, and says it if one fails.
      def try(name)
        yield
      rescue StandardError => e
        puts "The sample of \#{name} failed: \#{e.class}: \#{e.message}"
      end
    RUBY
  end

  # Prints what each line returns that has a comment about it.
  def printing(code) = code.gsub(/^(.*\S) *# => .*/) { "p((#{Regexp.last_match(1)}))" }

  # Returns what the sample prints.
  def play(before: '', after: '')
    run_ruby([application, before, printing(sample), after].join("\n"), env: environment)
  end

  # What the server was asked, without the question for the scope.
  def asked
    server.requests.reject { |request| request.target == KitReplies::SCOPE }.map do |request|
      "#{request.http_method} #{request.target} #{request.body}".strip
    end
  end

  # Nothing listens on this port, so the PDP cannot be reached.
  def without_pdp
    "permit = Permit::Client.new(pdp_url: 'http://127.0.0.1:1', max_retries: 0)"
  end

  it 'all run, and Ruby warns about nothing' do
    blocks = CommentSamples.all.flat_map do |name, code|
      ["try(#{name.dump}) do", printing(code), 'end']
    end
    printed = run_ruby([application, *blocks].join("\n"), env: environment)

    expect(printed.lines.grep(/failed: |warning: /)).to eq([])
  end

  it 'create a client that works', about: 'Permit::Client' do
    expect(play).to eq('')
    expect(asked)
      .to eq(['PUT /v2/facts/p/e/users/jane {"email":"jane@example.com","key":"jane"}'])
  end

  describe 'of a check' do
    it 'go on if the PDP allows it', about: 'Permit::Checks#check' do
      expect(play).to eq('')
      expect(asked).to eq(
        ['POST /allowed {"user":{"key":"7"},"action":"read","resource":{"type":"document",' \
         '"key":"report-7","tenant":"default","context":{"tenant":"default"}}}']
      )
    end

    it 'refuse the request if the PDP denies it', about: 'Permit::Checks#check' do
      server.reply(200, { allow: false })

      expect(play).to eq("forbidden\n")
    end

    it 'do not go on without a PDP', about: 'Permit::Checks#check' do
      expect { play(before: without_pdp, after: "puts 'Access'") }
        .to raise_error(/\(Permit::ConnectionError\)(?!.*^Access$)/m)
    end

    it 'ask several questions at once', about: 'Permit::Checks#bulk_check' do
      play

      expect(asked).to contain_exactly(
        %r{\APOST /allowed/bulk \[.*"action":"read".*"key":"a".*"action":"edit".*"key":"a".*\]\z}
      )
    end

    it 'find the permissions of a user', about: 'Permit::Checks#get_user_permissions' do
      server.reply(200, { 'document:report-7' => { permissions: ['document:read'] } })

      expect(play).to eq(promised)
    end
  end

  describe 'of the errors' do
    let(:answer) { "p may_read?(permit, 'jane', 'document')" }

    it 'give access if the PDP allows it', about: 'Permit::Error' do
      expect(play(after: answer)).to eq("true\n")
    end

    it 'give no access if the PDP denies it', about: 'Permit::Error' do
      server.reply(200, { allow: false })

      expect(play(after: answer)).to eq("false\n")
    end

    it 'give no access without a PDP', about: 'Permit::Error' do
      expect(play(before: without_pdp, after: answer))
        .to match(/\ANo access, because the check failed: check: .*\nfalse\n\z/)
    end
  end

  describe 'of the users' do
    it 'save a user', about: 'Permit::Services::Users#sync' do
      expect(play).to eq(promised)
      expect(asked)
        .to eq(['PUT /facts/users/jane {"email":"jane@example.com","key":"jane"}'])
    end

    it 'assign a role', about: 'Permit::Services::Users#assign_role' do
      play

      expect(asked).to eq(['POST /facts/users/jane/roles {"role":"editor","tenant":"acme"}'])
    end

    it 'read one page', about: 'Permit::Services::Users#list' do
      held['key'] = 'jane'

      expect(play).to eq("1 of 1\njane\n")
      expect(asked).to eq(['GET /facts/users?role=editor&page=1&per_page=50'])
    end
  end

  it 'know which fields a model has', about: 'Permit::Model' do
    expect(play).to eq(promised)
  end

  it 'count without reading all', about: 'Permit::Services::ResourceInstances#list_detailed' do
    server.reply(200, { data: [], total_count: 42, page_count: 42 })

    expect(play).to eq(promised)
  end
end
