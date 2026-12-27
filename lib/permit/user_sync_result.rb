# frozen_string_literal: true

require_relative 'internal/quiet'

module Permit
  UserSyncResult = Data.define(:user, :created)

  # What {Services::Users#sync} did.
  #
  # @!attribute [r] user
  #   @return [Models::UserRead] the user after the change
  # @!attribute [r] created
  #   @return [Boolean] whether the user is new. After a lost reply or a conflict, a user can count
  #     as not new although the call created it.
  class UserSyncResult
    alias created? created

    # @return [String] whether the user is new, without the user
    def inspect = "#<Permit::UserSyncResult created=#{created}>"
    alias to_s inspect

    # @api private
    def pretty_print(printer) = printer.text(inspect)
  end
end
