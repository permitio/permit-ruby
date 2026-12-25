# frozen_string_literal: true

module StoredTexts
  # The texts in an object, as a tool finds them that reads instance variables, such as `to_json` of
  # Rails.
  def texts_in(object, seen = {}.compare_by_identity)
    return [object] if object.is_a?(String)
    return [] if seen.key?(object)

    seen[object] = true
    parts = object.instance_variables.map { |name| object.instance_variable_get(name) }
    case object
    when Array then parts.concat(object)
    when Data then parts.concat(object.to_h.values)
    else parts.concat(object.to_hash.to_a) if object.respond_to?(:to_hash)
    end
    parts.flat_map { |part| texts_in(part, seen) }
  end
end
