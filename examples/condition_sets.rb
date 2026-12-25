# frozen_string_literal: true

# Creates a set of users, a smaller set under it and a set of documents, and deletes them again. It
# needs PERMIT_API_KEY, and an environment whose resource `document` has the attribute
# `confidential`. The argument is the beginning of the keys of the three sets. If there is already a
# set with one of the keys, the example fails, and keeps that set.
#
#     ruby examples/condition_sets.rb example

require 'permit-sdk'

# The conditions that one attribute passes one test.
def where(attribute, test) = { allOf: [{ allOf: [{ attribute => test }] }] }

permit = Permit::Client.new
sets = permit.condition_sets
prefix = ARGV.fetch(0, 'example')
created = []

begin
  created << sets.create(key: "#{prefix}-staff", name: 'Staff', type: 'userset',
                         conditions: where('user.email', { contains: '@example.com' }))

  # This set holds the users that also match the set above it, which is given by its ID.
  created << sets.create(key: "#{prefix}-support", name: 'Support', type: 'userset',
                         parent_id: created.first.id,
                         conditions: where('user.email', { contains: 'support' }))
  above = sets.ancestors("#{prefix}-support").map(&:key)
  puts "#{prefix}-support is under #{above.join(', ')}"

  created << sets.create(key: "#{prefix}-open", name: 'Open documents', type: 'resourceset',
                         resource_id: 'document',
                         conditions: where('resource.confidential', { equals: false }))

  # The API stores some conditions that it cannot apply, and names the problem later.
  sets.all(search: prefix).each do |set|
    puts "#{set.key} is a #{set.type}: #{set.render_issue&.message || 'no known problem'}"
  end
ensure
  # A delete also deletes the sets below, so start with the last one.
  created.reverse_each { |set| sets.delete(set.key) }
  permit.close
end
