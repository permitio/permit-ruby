# frozen_string_literal: true

RSpec.describe 'Permit::Error' do
  it 'has a class for each kind of failure' do
    replies = [Permit::UnauthorizedError, Permit::ForbiddenError, Permit::NotFoundError,
               Permit::ConflictError, Permit::ValidationError, Permit::RateLimitedError,
               Permit::ServerError]

    expect(replies.map(&:superclass).uniq).to eq([Permit::ApiError])
    expect([Permit::ApiError, Permit::ConnectionError, Permit::UnexpectedResponseError]
      .map(&:superclass).uniq).to eq([Permit::Error])
    expect(Permit::TimeoutError.superclass).to eq(Permit::ConnectionError)
  end

  it 'is not the class of a mistake of the program' do
    expect(Permit::StateError.ancestors).not_to include(Permit::Error)
    expect(Permit::StateError.superclass).to eq(StandardError)
  end

  it 'can be raised with its class alone, as a test double does' do
    classes = Permit.constants.map { |name| Permit.const_get(name) }
    errors = classes.select { |kind| kind.is_a?(Class) && kind <= Permit::Error }

    expect(errors.size).to eq(12)
    errors.each { |kind| expect { raise kind }.to raise_error(kind) }
  end

  it 'keeps what a reply said' do
    parts = { operation: 'get_user', status: 404, code: 'NOT_FOUND', detail: 'none',
              request_id: 'r1', additional_info: { 'a' => 1 } }

    expect(Permit::ApiError.new('text', **parts)).to have_attributes(message: 'text', **parts)
  end

  it 'has the fields that the server refused' do
    field = Permit::FieldError.new(location: 'body.email', message: 'no e-mail', type: nil)
    error = Permit::ValidationError.new('text', errors: [field], status: 422)

    expect(error).to have_attributes(errors: [field], status: 422)
    expect(Permit::ValidationError.new.errors).to eq([])
  end

  it 'has the time to wait after too many requests' do
    error = Permit::RateLimitedError.new('text', retry_after: 7, status: 429)

    expect(error).to have_attributes(retry_after: 7, status: 429)
  end

  it 'has the status of a reply that was not understood' do
    error = Permit::UnexpectedResponseError.new('text', operation: 'check', status: 200,
                                                        request_id: 'r1')

    expect(error).to have_attributes(operation: 'check', status: 200, request_id: 'r1')
  end
end
