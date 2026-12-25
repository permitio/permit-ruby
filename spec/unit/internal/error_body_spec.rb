# frozen_string_literal: true

RSpec.describe 'Permit::Internal::ErrorBody' do
  def parse(body) = internal('ErrorBody').parse(body)
  def fields(body) = parse(body).fields.map { |field| [field.location, field.message, field.type] }

  it 'reads the error of the API' do
    body = parse('{"id": "req-1", "title": "The title", "error_code": "NOT_FOUND", ' \
                 '"message": "No user", "support_link": null, "additional_info": {"deep": [1]}}')

    expect(body).to have_attributes(id: 'req-1', title: 'The title', code: 'NOT_FOUND',
                                    message: 'No user', fields: [], info: { 'deep' => [1] })
  end

  {
    'a text' => '{"detail": "why"}',
    'an object with an error' => '{"detail": {"error": "why", "token": "sent"}}',
    'an object with errors' => '{"detail": {"token": "sent", "errors": "why"}}'
  }.each do |what, body|
    it "reads a detail that is #{what}" do
      expect(parse(body)).to have_attributes(message: 'why', fields: [])
    end
  end

  it 'prefers the message to the detail' do
    expect(parse('{"message": "m", "detail": "d"}').message).to eq('m')
  end

  it 'reads the fields that failed validation, and never the input' do
    body = '{"detail": [{"loc": ["body", 0, "email", null], "msg": "invalid", "type": "value", ' \
           '"input": "sent"}, {"msg": "too long"}, {"loc": "body", "msg": "bad"}, {"loc": ["a"]}]}'

    expect(fields(body)).to eq([['body.0.email', 'invalid', 'value'], ['', 'too long', nil],
                                ['', 'bad', nil]])
  end

  it 'reads the named errors inside a detail' do
    body = '{"detail": {"errors": {"error-0": {"message": "required", "type": "missing", ' \
           '"location": ["allOf", 0, "user.age"]}, "error-1": null, "other": {"message": "x"}}}}'

    expect(fields(body)).to eq([['allOf.0.user.age', 'required', 'missing']])
  end

  it 'reads the reports about conditions' do
    body = '{"additional_info": {"reports": [{"code": "CEL", "message": "no overload", ' \
           '"reference": "subject.name"}, {"message": "bad", "reference": null}]}}'

    expect(fields(body)).to eq([['subject.name', 'no overload', 'CEL'], ['', 'bad', nil]])
  end

  {
    'a number that no Float holds' => '1e999',
    'a name twice' => '{"a": 1, "a": 2}'
  }.each do |what, info|
    it "loses only the additional info if that has #{what}" do
      body = parse('{"id": "r-1", "error_code": "DUPLICATE", "message": "exists", ' \
                   "\"additional_info\": #{info}}")

      expect(body).to eq(internal('ErrorBody').new(id: 'r-1', code: 'DUPLICATE', message: 'exists'))
    end
  end

  it 'reads the reports beside a value that JSON does not have' do
    body = '{"additional_info": {"reports": [{"message": "bad"}], "score": 1e999}}'

    expect(fields(body)).to eq([['', 'bad', nil]])
    expect(parse(body).info).to be_nil
  end

  it 'takes the last value of a name that is there twice' do
    expect(parse('{"message": "a", "message": "b"}').message).to eq('b')
  end

  it 'replaces bytes that are not UTF-8' do
    body = parse("{\"message\": \"a\xFF\", \"additional_info\": \"b\xFF\"}".b)

    expect(body).to have_attributes(message: "a\uFFFD", info: "b\uFFFD")
  end

  it 'leaves out a field of another type' do
    body = parse('{"message": 5, "id": 7, "error_code": "", "title": "t", "detail": 4}')

    expect(body).to eq(internal('ErrorBody').new(title: 't'))
  end

  ['', 'an error page', '<html>', 'null', '["a"]', '"a"', '{"message": "a"', '{message: "a"}',
   '{"other": TRUE, "message": "a"}', "{\"x\": #{'[' * 100_000}#{']' * 100_000}}",
   "{\"message\": \"a\", \"x\": #{'7' * 1001}}",
   '{"detail": [null, 1, "a", {"loc": "a"}]}'].each do |body|
    it "reads nothing from #{body[0, 40].inspect}" do
      expect(parse(body.b)).to eq(internal('ErrorBody').new)
    end
  end
end
