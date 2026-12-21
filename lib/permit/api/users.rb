# frozen_string_literal: true

require 'permit/api/base'

# Users in the API key's environment.
class UsersApi < PermitBaseApi
  def get(user_key)
    scope = lazy_load_context
    client.get_user(scope.project_id, scope.environment_id, user_key)
  end

  # Upsert users without mutating the caller's hash or sending the key as an update.
  def sync_user(user)
    attributes = user_attributes(user)
    key = attributes.delete(:key)
    raise KeyError, "Required 'key' in user" if key.nil?

    scope = lazy_load_context
    return create_user(scope, key, attributes) unless existing_user?(key)

    raise ArgumentError, 'Empty user update' if attributes.empty?

    update = OpenapiClient::UserUpdate.new(attributes)
    client.update_user(scope.project_id, scope.environment_id, key, update)
  end

  private

  def user_attributes(user)
    case user
    when OpenapiClient::UserCreate then user.to_hash
    when Hash then user.transform_keys(&:to_sym)
    else raise KeyError, 'Expected a UserCreate or a hash'
    end
  end

  def existing_user?(key)
    get(key)
    true
  rescue OpenapiClient::ApiError => e
    raise unless e.code == 404

    false
  end

  def create_user(scope, key, attributes)
    create = OpenapiClient::UserCreate.new(attributes.merge(key: key))
    client.create_user(scope.project_id, scope.environment_id, create)
  end
end
