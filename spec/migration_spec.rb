# frozen_string_literal: true

require 'json'
require 'support/migration_guide'
require 'support/migration_plans'
require 'support/service_helpers'
require 'support/subprocess'
require 'support/test_logger'

RSpec.describe 'MIGRATION.md' do
  include Subprocess

  include_context 'with a stub server'

  let(:guide) { MigrationGuide }

  # What the cell of a table names as code.
  def code(cell) = MigrationGuide.code(cell)

  def snake(name) = Dispatcher.snake(name)

  it 'keeps its IDs, and has the changes that Ruby does not report first' do
    titles = guide.sections.map { |section| section.id || section.title }
    silent = titles.index('Changes that Ruby does not report')

    expect(guide.entries.map(&:id)).to eq(guide::IDS)
    expect(titles[silent + 1, guide::SILENT.size + 1]).to eq([*guide::SILENT, 'Setup'])
  end

  it 'has old and new code for each change' do
    labels = guide.entries.map { |entry| entry.blocks.map(&:label) }

    expect(labels).to eq([['Before', '1.0']] * guide::IDS.size)
  end

  it 'has no mistake in the syntax of its code' do
    ruby = guide.entries.flat_map(&:blocks).select { |block| block.language == 'ruby' }

    expect(ruby.reject { |block| Prism.parse(block.code).success? }).to eq([])
  end

  it 'has each heading and file that a link names' do
    missing = guide.links.grep_v(/\Ahttps:/).reject do |link|
      file, anchor = link.split('#')
      next guide.anchors.include?(anchor) if file.empty?

      path = File.join(guide::ROOT, file)
      File.file?(path) && (anchor.nil? || guide.anchors(File.read(path)).include?(anchor))
    end

    expect(missing).to eq([])
  end

  # The check of the types in CI hides the parameters of the methods.
  describe 'the names that it calls new', :unhooked do
    def unknown(names) = names.flat_map { |name| MigrationGuide::Names.unknown_in(name) }

    it 'has only what is in the SDK, in the tables' do
      cells = guide.entries.flat_map(&:tables).flatten.flat_map do |row|
        row.except('Before', 'Other names').values
      end
      names = cells.flat_map { |cell| code(cell) }

      expect(names.size).to be > 100
      expect(unknown(names)).to eq([])
    end

    it 'has only what is in the SDK, in the text' do
      services = MigrationGuide::Names::SERVICES.keys.join('|')
      names = guide.entries.flat_map { |entry| code(entry.prose) }
                   .grep(/\A(?:Permit::|permit\.|(?:#{services})\.|\w+:(?: |\z))/)

      expect(names.size).to be > 40
      expect(unknown(names)).to eq([])
    end
  end

  describe 'the methods of a generated client' do
    let(:operations) { Dispatcher::OPERATIONS.values }
    # The class that a generator makes for each operation of the API description. The operation of
    # the Elements login is not in the current one.
    let(:generated) do
      spec = JSON.parse(File.read(File.join(guide::ROOT, 'api-specs/specs/control-plane.json')))
      tagged = spec['paths'].values.flat_map(&:values).grep(Hash).select { |row| row['tags'] }
      classes = tagged.to_h do |row|
        words = row['tags'].first.split(/\W+/).map { |word| word[0].upcase + word[1..] }
        [row['operationId'], "#{words.join}Api"]
      end
      { **classes, 'elements_login_as' => 'AuthenticationApi' }
    end
    let(:rows) do
      guide.entry('RUBY-1-24').tables.first(2).flatten
           .to_h { |row| [code(row['Before']).first, row] }
    end

    # The methods whose new name does not follow the rule.
    def others(row) = row['Other names'].scan(/`(\w+)` is `([\w.]+)`/).to_h

    # The method of the SDK that the guide gives for an old one, such as `users.sync`.
    def successor(type, method)
      return "elements.#{method[/.+(?=_v2_elements_)/]}" if method.include?('_v2_elements_')

      row = rows.fetch(type)
      service = code(row['1.0']).first
      name = others(row).fetch(method) do
        method.sub(/\A((?:bulk_)?[a-z]+)_#{service.delete_suffix('s')}s?(?=_|\z)/, '\1')
      end
      name.include?('.') ? name : "#{service}.#{name}"
    end

    # A class that the API got later needs no row, because no old application uses it.
    it 'has the new name of each operation of the API' do
      api = operations.select { |row| rows.key?(generated[row['id']]) }
      found = api.to_h { |row| [row['id'], successor(generated.fetch(row['id']), row['id'])] }

      expect(rows.size).to eq(31)
      expect(found).to eq(api.to_h do |row|
        [row['id'], "#{snake(row['service'])}.#{snake(row['method'])}"]
      end)
      expect(rows.values.flat_map { |row| others(row).keys } - generated.keys).to eq([])
    end

    it 'has the new name of each operation of the PDP' do
      table = guide.entry('RUBY-1-22').tables.last
                   .to_h { |row| [code(row['Before']).first, row['1.0'][/permit\.\w+/]] }
      pdp = operations.select { |row| row['service'] == 'permit' && row['server'] == 'pdp' }

      expect(table.size).to eq(8)
      expect(pdp.to_h { |row| [row['id'].downcase, "permit.#{snake(row['method'])}"] })
        .to include(table)
    end

    it 'says that a call has no replacement only if the SDK has none' do
      methods = guide.entry('RUBY-1-26').tables.first
                     .flat_map { |row| code(row['Before']).drop(1) }

      expect(methods.uniq.size).to eq(56)
      expect(methods & operations.map { |row| row['id'] }).to eq([])
    end
  end

  describe 'the models of a generated client' do
    # The name in 1.0 of each class and field that the tables name.
    let(:names) do
      guide.entry('RUBY-1-25').tables.flatten.flat_map do |row|
        old = code(row['Before'])
        new = code(row['1.0']).first(old.size)
        old.zip(new.one? ? new * old.size : new)
      end.to_h
    end

    # A generator makes `TaskResultEnvironmentRead` from `TaskResult_EnvironmentRead_`. The guide
    # has only the last part of the longest name.
    def class_name(schema)
      schema.split('__').last.split('_').map { |word| word[0].upcase + word[1..] }.join
    end

    # Like the calls, a class or a field that the API got later needs no row.
    it 'has the new name of each class' do
      file = File.read(File.join(guide::ROOT, 'api-specs/specs/models.json'))
      rows = JSON.parse(file)['models'].to_h { |row| [row['schema'], row] }
      api = rows.values.reject { |row| row['as'] == 'internal' || row['schema'].include?('#') }
      classes = api.to_h do |row|
        [class_name(row['schema']), rows.fetch(row['of'], row)['name']]
      end
      renamed = classes.compact.reject { |old, new| old == new }.slice(*names.keys)

      expect(renamed.size).to eq(45)
      expect(names).to include(renamed.transform_values { |name| "Permit::Models::#{name}" })
    end

    it 'has the new name of each field' do
      api = Dispatcher::MODELS.values.select { |row| row['spec'] == 'control-plane' }
      # A generator puts an underscore in front of a word that Ruby reserves.
      fields = api.flat_map { |row| row.fetch('fields', []) }.to_h do |field|
        [field['name'].sub(/\Awhen\z/, '_when'), Dispatcher::Values.ruby_name(field).name]
      end
      renamed = fields.reject { |old, new| old == new }.slice(*names.keys)

      expect(renamed.size).to eq(12)
      expect(names).to include(renamed)
    end
  end

  # The code runs against a server on this machine.
  describe 'the code of 1.0' do
    # What the application of the samples has.
    let(:email) { 'alex@example.com' }
    let(:first_name) { nil }
    let(:logger) { TestLogger.new }

    around do |example|
      before = ENV.to_h
      url = server.url
      ENV.update('PERMIT_API_KEY' => 'permit_key_of_a_spec', 'PERMIT_API_URL' => url,
                 'PERMIT_PDP_URL' => url, 'PDP_URL' => url)
      example.run
    ensure
      ENV.replace(before)
    end

    # What a line of a Gemfile has.
    def gem(*words) = words

    # The body of a reply, see {MigrationPlans}.
    def body(given, more = {})
      return given unless given.is_a?(String)

      found = reply_for(given)
      return { **found, **more } unless found.key?('data')

      { **found, 'data' => [*found['data'], { **found['data'].first, **more }].uniq }
    end

    def sample(id) = guide.entry(id).blocks.last

    it 'is all in the plans' do
      ruby = guide.entries.select { |entry| entry.blocks.last.language == 'ruby' }.map(&:id)

      expect(ruby).to eq([*MigrationPlans::ALL.keys, 'RUBY-1-27'])
    end

    MigrationPlans::ALL.each do |id, plan|
      it "runs for #{id}" do
        plan[:replies]&.each { |status, *given| server.reply(status, body(*given)) }
        found = instance_eval(sample(id).code, guide::FILE, sample(id).line)

        expect(found).to match(plan[:gives])
        expect(asked - ['GET /v2/api-key/scope']).to eq(plan.fetch(:asks, []))
        expect(sent).to include(plan[:sends]) if plan[:sends]
      end
    end

    it 'runs for RUBY-1-27, in a process of its own' do
      output = run_ruby("$VERBOSE = false\nrequire 'rspec/autorun'\n#{sample('RUBY-1-27').code}")

      expect(output).to include('1 example, 0 failures')
    end
  end

  describe 'its skill' do
    let(:skill) { File.read(File.join(guide::ROOT, guide::SKILL)) }

    it 'names each change, and those that Ruby does not report in its table' do
      table = skill.lines.grep(/\A\s*\|/).join

      expect(table.scan(/RUBY-1-\d\d/).uniq.sort).to eq(guide::SILENT)
      expect(skill.scan(/RUBY-1-\d\d/).uniq.sort).to eq(guide::IDS)
    end

    it 'has the name of its folder, and leads to the guide' do
      expect(skill).to start_with("---\nname: permit-ruby-migrate\ndescription: ")
      expect(skill).to include('https://github.com/permitio/permit-ruby/blob/main/MIGRATION.md')
      expect(guide.links).to include(guide::SKILL)
    end
  end
end
