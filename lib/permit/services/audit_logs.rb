# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The audit logs of an environment, which record the decisions of its PDPs. A decision appears
    # here some time after the PDP made it.
    #
    # An audit log holds what the application sent to the PDP, such as the attributes of a user. Its
    # text form leaves these values out, and still shows keys.
    class AuditLogs < Internal::Service
      # Returns an audit log with the decision log of the policy engine. For a short time, there can
      # be no such audit log here although {Permit::Services::AuditLogs#list} has returned it. Then
      # try again.
      #
      # @param audit_log_id [String] the ID of the audit log
      # @return [Models::AuditLogDetailedRead] the audit log
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such audit log
      # @raise [Error] if the call fails
      def get(audit_log_id)
        one(Routes::AUDIT_LOGS_GET, Models::AuditLogDetailedRead, keys: { log_id: audit_log_id })
      end

      # Reads one page of the audit logs, with the newest first.
      #
      # The API gives only the first 10,000 audit logs of a list. It answers a page that would end
      # after them with status 400, also if the page starts before. Use the filters to read others,
      # such as `timestamp_from` and `timestamp_to`.
      #
      # @param action [String] the key of the action. Lists only decisions about one action. Use
      #   this only for a key without capital letters and hyphens. For another key, such as
      #   `createUser` or `read-all`, the API can return an empty list although there are decisions.
      #   List those without this filter, and compare the {Permit::Models::AuditLogRead#action} of
      #   each audit log. Compare it also if you need exactly one action: `read` can find `Read` and
      #   `read-all` too.
      # @param decision [Boolean] true for allowed, or false for denied. Lists only decisions with
      #   one result.
      # @param pdp_id [String] the ID of the PDP configuration. Lists only the decisions of one PDP.
      # @param query [String] the kind of query, or `none` for every kind. Lists the answers to one
      #   kind of query. The default is `check`, which includes bulk checks.
      # @param resources [String, Array<String>] the key of each resource type, such as `document`.
      #   Lists only decisions about some types of resources. The API cannot list the decisions
      #   about one resource instance.
      # @param tenant [String] the key of the tenant. Lists only decisions in one tenant.
      # @param timestamp_from [Time] lists only decisions from this time on. The API gets whole
      #   seconds, so a part of a second is cut off.
      # @param timestamp_to [Time] lists only decisions up to this time. The API gets whole seconds,
      #   so a part of a second counts as a whole one.
      # @param users [String, Array<String>] the key, the email or the name of each user, in full.
      #   Lists only decisions about some users. The API searches for each value in the key, the
      #   email and the name of a user, so it can also find other users: `ann@acme.com` finds
      #   `joann@acme.com`, and `123` finds `5123`. Compare the
      #   {Permit::Models::AuditLogRead#user_key} of each audit log if you need exactly these users.
      #   For a value of fewer than 3 characters, the API can return an empty list although there
      #   are decisions.
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::AuditLogRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(action: UNSET, decision: UNSET, pdp_id: UNSET, query: UNSET, resources: UNSET,
               tenant: UNSET, timestamp_from: UNSET, timestamp_to: UNSET, users: UNSET, page: 1,
               per_page: nil)
        page(Routes::AUDIT_LOGS_LIST, Models::AuditLogRead, page, per_page,
             filters: { action:, decision:, pdp_id:, query:, resources:, tenant:, users:,
                        **span(timestamp_from, timestamp_to) })
      end

      # Reads all pages of {Permit::Services::AuditLogs#list}, each one when a loop gets there.
      #
      # With the default page size, this reads up to 9,900 audit logs to the end. If there are more,
      # it reads on until {Permit::Services::AuditLogs#list} cannot reach the next page, and then
      # fails with an API error with status 400. That can be after the last audit log, because only
      # an empty page ends the list. With a page size that does not divide 10,000, the last audit
      # logs before the limit can be missing. Use `timestamp_from` and `timestamp_to` to read a
      # shorter time.
      #
      # @param action [String] the key of the action. Lists only decisions about one action. Use
      #   this only for a key without capital letters and hyphens. For another key, such as
      #   `createUser` or `read-all`, the API can return an empty list although there are decisions.
      #   List those without this filter, and compare the {Permit::Models::AuditLogRead#action} of
      #   each audit log. Compare it also if you need exactly one action: `read` can find `Read` and
      #   `read-all` too.
      # @param decision [Boolean] true for allowed, or false for denied. Lists only decisions with
      #   one result.
      # @param pdp_id [String] the ID of the PDP configuration. Lists only the decisions of one PDP.
      # @param query [String] the kind of query, or `none` for every kind. Lists the answers to one
      #   kind of query. The default is `check`, which includes bulk checks.
      # @param resources [String, Array<String>] the key of each resource type, such as `document`.
      #   Lists only decisions about some types of resources. The API cannot list the decisions
      #   about one resource instance.
      # @param tenant [String] the key of the tenant. Lists only decisions in one tenant.
      # @param timestamp_from [Time] lists only decisions from this time on. The API gets whole
      #   seconds, so a part of a second is cut off.
      # @param timestamp_to [Time] lists only decisions up to this time. The API gets whole seconds,
      #   so a part of a second counts as a whole one.
      # @param users [String, Array<String>] the key, the email or the name of each user, in full.
      #   Lists only decisions about some users. The API searches for each value in the key, the
      #   email and the name of a user, so it can also find other users: `ann@acme.com` finds
      #   `joann@acme.com`, and `123` finds `5123`. Compare the
      #   {Permit::Models::AuditLogRead#user_key} of each audit log if you need exactly these users.
      #   For a value of fewer than 3 characters, the API can return an empty list although there
      #   are decisions.
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::AuditLogRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(action: UNSET, decision: UNSET, pdp_id: UNSET, query: UNSET, resources: UNSET,
              tenant: UNSET, timestamp_from: UNSET, timestamp_to: UNSET, users: UNSET, page: 1,
              per_page: nil)
        pages(Routes::AUDIT_LOGS_LIST, Models::AuditLogRead, page, per_page,
              filters: { action:, decision:, pdp_id:, query:, resources:, tenant:, users:,
                         **span(timestamp_from, timestamp_to) })
      end

      private

      # The filters for the time. The API ignores both if one of them is 0, so 1 is the least.
      def span(from, to)
        from = time(from, 'timestamp_from')
        to = time(to, 'timestamp_to')
        if from.is_a?(Time) && to.is_a?(Time) && to < from
          raise ArgumentError, 'timestamp_to is before timestamp_from.'
        end

        { timestamp_from: from.is_a?(Time) ? [from.to_r.floor, 1].max : from,
          timestamp_to: to.is_a?(Time) ? [to.to_r.ceil, 1].max : to }
      end

      # The rules of the filters have the message for nil.
      def time(value, name)
        value.nil? || UNSET.equal?(value) ? value : Types::TIME.cast(value, name)
      end
    end
  end
end
