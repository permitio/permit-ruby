# frozen_string_literal: true

require 'support/cases'
require 'support/service_helpers'

# Compares the methods of the SDK with ir.json. The rules for a signature are in
# docs/adding-operations.md.
RSpec.describe 'The operations of the spec kit' do
  include_context 'with a stub server'

  let(:operations) { Dispatcher::OPERATIONS }
  let(:helpers) { Dispatcher::HELPERS }
  # The filters whose keyword is not their name in the request.
  let(:renamed) { { 'attr_*' => :attributes, 'proj_id' => :project } }

  def snake(name) = Dispatcher.snake(name)

  # A method of the SDK, such as `users.list`.
  def method_of(row, name = row['method'])
    target = row['service'] == 'permit' ? permit : permit.public_send(snake(row['service']))
    target.method(snake(name))
  end

  # The iterator of a list, such as `users.all`.
  def iterator_of(row) = method_of(row, row.dig('paging', 'iterator', 'name'))

  # The parameters of a method: those by position in their order, and the keywords.
  def parameters(method)
    by_name, others = method.parameters.partition { |kind, _| kind.start_with?('key') }
    { by_position: others.reject { |pair| pair.first == :block }, by_name: by_name.sort }
  end

  # The parameters that the kit asks for.
  def expected(row)
    by_name, by_position = split(row)
    keywords = by_name.map { |one| [one['required'] ? :keyreq : :key, one['name'].to_sym] }
    keywords += options(row).map { |name| [:key, name] }
    keywords << %i[keyrest fields] if body(row)
    { by_position: by_position.map { |one| [one == body(row) ? :opt : :req, one['name'].to_sym] },
      by_name: keywords.sort }
  end

  def split(row)
    row['arguments'].partition { |argument| Dispatcher::Arguments.keyword?(row, argument) }
  end

  # The argument whose fields can also be given as keywords, or nil.
  def body(row)
    row['arguments'].find do |argument|
      argument['in'] == 'body' && !argument['key'] && argument['type']['kind'] == 'model'
    end
  end

  # The names of these fields in Ruby.
  def fields(row)
    return [] unless body(row)

    Dispatcher::MODELS.fetch(body(row)['type']['name'])['fields']
                      .map { |field| Dispatcher::Values.ruby_name(field) }
  end

  # The keywords for the filters and the page.
  def options(row, params = row['query'].reject { |param| param['source'] == 'argument' })
    params.map { |param| renamed.fetch(param['name'], param['name'].to_sym) }
  end

  # Each filter of a list with a value that filters nothing.
  def empty_filters(row)
    row['query'].select { |param| param['source'] == 'filter' }.flat_map do |param|
      keyword = options(row, [param]).first
      [{ keyword => nil }, ({ keyword => [] } if param['repeated']),
       ({ keyword => {} } if keyword == :attributes)].compact
    end
  end

  # Calls a method with a text for each argument that it needs, with these keywords, and with
  # `others` in place of the texts of some arguments.
  def call(row, method, others = {}, **keywords)
    by_name, by_position = split(row)
    needed = by_name.select { |argument| argument['required'] }
                    .to_h { |argument| [argument['name'].to_sym, 'a'] }
    method.call(*by_position.map { |argument| others.fetch(argument['name'], 'a') },
                **needed, **keywords)
  end

  # Calls a list with a filter, and returns the message of the ArgumentError, or nil.
  def refusal(row, method, filter)
    call(row, method, **filter)
    nil
  rescue ArgumentError => e
    e.message
  end

  it 'has 216 of them, and each one has a case' do
    ids = (operations.values + Dispatcher::IR['container_routes']).map { |row| row['id'] }

    expect(ids.size).to eq(216)
    expect(ids - Cases.all.map { |test| test.row['operation'] }).to eq([])
  end

  it 'knows the method of each case' do
    names = Cases.all.map { |test| test.row['do'] }.uniq

    expect(names).to match_array(operations.keys + helpers.keys)
  end

  # The one body that the SDK takes only as keywords, after the user.
  it 'gives permit.getUserPermissions the fields of its body as keywords', :unhooked do
    row = operations['permit.getUserPermissions']
    keywords = (fields(row) - [:user]).map { |name| [:key, name] }

    expect(parameters(method_of(row)))
      .to eq(by_position: [%i[req user]], by_name: keywords.sort)
  end

  it 'has no other public method on a service', :unhooked do
    known = Hash.new { |methods, service| methods[service] = [] }
    [*operations.values, *helpers.values].each do |row|
      names = [row['method'], row.dig('paging', 'iterator', 'name')].compact
      known[row['service']] |= names.map { |name| snake(name).to_sym }
    end
    methods = known.keys.to_h do |name|
      type = name == 'permit' ? Permit::Checks : permit.public_send(snake(name)).class
      [name, type.public_instance_methods(false)]
    end

    expect(methods).to match(known.transform_values { |names| match_array(names) })
  end

  it 'has no other service' do
    names = operations.values.map { |row| snake(row['service']) }.uniq - ['permit']

    expect(Permit::Services.constants.map { |name| snake(name.to_s) }).to match_array(names)
  end

  it 'lets each service wait whose changes can go through the PDP' do
    waiting = Permit::Services.constants.select do |name|
      Permit::Services.const_get(name).method_defined?(:wait_for_sync)
    end
    through_pdp = Dispatcher::IR['services'].select { |row| row['through_container'] }

    expect(waiting.map { |name| snake(name.to_s) })
      .to match_array(through_pdp.map { |row| snake(row['name']) })
  end

  # Such a field could not be given as a keyword.
  it 'has no option with the name of a field of the body' do
    clashes = operations.except('permit.getUserPermissions').select do |_, row|
      fields(row).intersect?(expected(row)[:by_name].map(&:last))
    end

    expect(clashes.keys).to eq([])
  end

  Dispatcher::OPERATIONS.merge(Dispatcher::HELPERS).each do |name, row|
    next if name == 'permit.getUserPermissions'

    it "gives #{name} the parameters of the kit", :unhooked do
      expect(parameters(method_of(row))).to eq(expected(row))
    end
  end

  Dispatcher::OPERATIONS.select { |_, row| row.dig('paging', 'iterator') }.each do |name, row|
    it "gives the iterator of #{name} the same parameters", :unhooked do
      expect(parameters(iterator_of(row))).to eq(parameters(method_of(row)))
    end

    it "starts the iterator of #{name} at the page that it gets" do
      server.reply(200, [])

      expect(call(row, iterator_of(row), page: 3).to_a).to eq([])
      expect(asked).to contain_exactly(match(/[?&]page=3(&|\z)/))
    end
  end

  # The arguments that are a model or a list of models, with the name of the model.
  with_models = Dispatcher::OPERATIONS.except('permit.getUserPermissions').flat_map do |name, row|
    given = row['arguments'].select { |argument| argument['in'] == 'body' }
    given.map { |one| [name, row, one, one['type']['name'] || one.dig('type', 'items', 'name')] }
         .select { |*, model| model && Permit::Models.const_defined?(model) }
  end
  # Two models can have the same fields, so no request shows which of them a method takes.
  with_models.each do |name, row, argument, model|
    it "takes a #{model} for #{argument['name']} of #{name}, and no other object" do
      wrong = argument['type']['kind'] == 'list' ? [Object.new] : Object.new
      message = " is an Object. Use a Hash or a Permit::Models::#{model}."

      expect { call(row, method_of(row), { argument['name'] => wrong }) }
        .to raise_error(ArgumentError, end_with(message))
      expect(server.requests).to be_empty
    end
  end

  filtered = Dispatcher::OPERATIONS.select do |_, row|
    row['query'].any? { |param| param['source'] == 'filter' }
  end
  filtered.each do |name, row|
    it "refuses an empty filter of #{name}, which would list everything" do
      methods = [method_of(row), *(iterator_of(row) if row.dig('paging', 'iterator'))]
      accepted = empty_filters(row).product(methods).reject do |filter, method|
        refusal(row, method, filter)&.start_with?("#{filter.keys.first} is ")
      end

      expect(accepted).to eq([])
      expect(server.requests).to be_empty
    end
  end
end
