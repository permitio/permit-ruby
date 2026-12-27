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
      # From the first second that the API does not take for "no time" to the end of the year 9999.
      ANY_TIME = { timestamp_from: 1, timestamp_to: 253_402_300_799 }.freeze
      private_constant :ANY_TIME

      # Reads an audit log with the decision log of the policy engine. For a short time, there can
      # be no such audit log here although {#list} has returned it. Then try again.
      #
      # @param audit_log_id [String] the ID that {#list} returns with the audit log
      # @return [Models::AuditLogDetailedRead] the audit log
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such audit log
      # @raise [Error] if the call fails
      def get(audit_log_id)
        one(Routes::AUDIT_LOGS_GET, Models::AuditLogDetailedRead, keys: { log_id: audit_log_id })
      end

      # Reads one page of the audit logs, with the newest first.
      #
      #     permit.audit_logs.list(users: 'jane', decision: false, timestamp_from: Time.now - 3600)
      #
      # The API gives only the first 10,000 audit logs of a list. It answers a page that would end
      # after them with status 400, also if the page starts before. Use the filters to read others,
      # such as `timestamp_from` and `timestamp_to`.
      #
      # @param action [String] only decisions about this action, by its key. Use this only for a key
      #   without capital letters and hyphens. For another key, such as `createUser` or `read-all`,
      #   the API can return an empty list although there are decisions. List those without this
      #   filter, and compare the {Models::AuditLogRead#action} of each audit log. Compare it also
      #   if you need exactly one action: `read` can find `Read` and `read-all` too.
      # @param decision [Boolean] only decisions with this result: true for allowed, or false for
      #   denied
      # @param pdp_id [String] only decisions of one PDP, by the ID of its configuration
      # @param query [String] only the answers to this kind of query, one of
      #   {Models::AuditLogQueryType}, or `none` for every kind. The default is `check`, which
      #   includes bulk checks.
      # @param resources [String, Array<String>] only decisions about these types of resources, by
      #   their keys, such as `document`. The API cannot list the decisions about one resource
      #   instance.
      # @param tenant [String] only decisions in this tenant, by its key
      # @param timestamp_from [Time] only decisions from this time on. The API gets whole seconds,
      #   so a part of a second is cut off.
      # @param timestamp_to [Time] only decisions up to this time. The API gets whole seconds, so a
      #   part of a second counts as a whole one.
      # @param users [String, Array<String>] only decisions about these users, each one by the key,
      #   the email or the name, in full. The API searches for each value in the key, the email and
      #   the name of a user, so it can also find other users: `ann@acme.com` finds
      #   `joann@acme.com`, and `123` finds `5123`. Compare the {Models::AuditLogRead#user_key} of
      #   each audit log if you need exactly these users. For a value of fewer than 3 characters,
      #   the API can return an empty list although there are decisions.
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::AuditLogRead>] the page
      # @raise [ArgumentError] if an argument is not valid, or `timestamp_to` is before
      #   `timestamp_from`. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(action: UNSET, decision: UNSET, pdp_id: UNSET, query: UNSET, resources: UNSET,
               tenant: UNSET, timestamp_from: UNSET, timestamp_to: UNSET, users: UNSET, page: 1,
               per_page: nil)
        page(Routes::AUDIT_LOGS_LIST, Models::AuditLogRead, page, per_page,
             filters: { action:, decision:, pdp_id:, query:, resources:, tenant:, users:,
                        **span(timestamp_from, timestamp_to) })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      # With the default page size, this reads up to 9,900 audit logs to the end. If there are more,
      # it reads on until {#list} cannot reach the next page, and then raises an {ApiError} with the
      # status 400. That can be after the last audit log, because only an empty page ends the list.
      # With a page size that does not divide 10,000, the last audit logs before the limit can be
      # missing. Use `timestamp_from` and `timestamp_to` to read a shorter time.
      #
      # @param action [String] only decisions about this action, by its key. Use this only for a key
      #   without capital letters and hyphens. For another key, such as `createUser` or `read-all`,
      #   the API can return an empty list although there are decisions. List those without this
      #   filter, and compare the {Models::AuditLogRead#action} of each audit log. Compare it also
      #   if you need exactly one action: `read` can find `Read` and `read-all` too.
      # @param decision [Boolean] only decisions with this result: true for allowed, or false for
      #   denied
      # @param pdp_id [String] only decisions of one PDP, by the ID of its configuration
      # @param query [String] only the answers to this kind of query, one of
      #   {Models::AuditLogQueryType}, or `none` for every kind. The default is `check`, which
      #   includes bulk checks.
      # @param resources [String, Array<String>] only decisions about these types of resources, by
      #   their keys, such as `document`. The API cannot list the decisions about one resource
      #   instance.
      # @param tenant [String] only decisions in this tenant, by its key
      # @param timestamp_from [Time] only decisions from this time on. The API gets whole seconds,
      #   so a part of a second is cut off.
      # @param timestamp_to [Time] only decisions up to this time. The API gets whole seconds, so a
      #   part of a second counts as a whole one.
      # @param users [String, Array<String>] only decisions about these users, each one by the key,
      #   the email or the name, in full. The API searches for each value in the key, the email and
      #   the name of a user, so it can also find other users: `ann@acme.com` finds
      #   `joann@acme.com`, and `123` finds `5123`. Compare the {Models::AuditLogRead#user_key} of
      #   each audit log if you need exactly these users. For a value of fewer than 3 characters,
      #   the API can return an empty list although there are decisions.
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::AuditLogRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid, or `timestamp_to` is before
      #   `timestamp_from`. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(action: UNSET, decision: UNSET, pdp_id: UNSET, query: UNSET, resources: UNSET,
              tenant: UNSET, timestamp_from: UNSET, timestamp_to: UNSET, users: UNSET, page: 1,
              per_page: nil)
        pages(Routes::AUDIT_LOGS_LIST, Models::AuditLogRead, page, per_page,
              filters: { action:, decision:, pdp_id:, query:, resources:, tenant:, users:,
                         **span(timestamp_from, timestamp_to) })
      end

      private

      # The filters for the time: both or none. The API ignores one without the other, and both if
      # one of them is 0.
      def span(from, to)
        from = time(from, 'timestamp_from')
        to = time(to, 'timestamp_to')
        if from.is_a?(Time) && to.is_a?(Time) && to < from
          raise ArgumentError, 'timestamp_to is before timestamp_from.'
        end

        given = { timestamp_from: from.is_a?(Time) ? [from.to_r.floor, 1].max : from,
                  timestamp_to: to.is_a?(Time) ? [to.to_r.ceil, 1].max : to }
                .reject { |_, second| UNSET.equal?(second) }
        given.empty? ? given : ANY_TIME.merge(given)
      end

      # The rules of the filters have the message for nil.
      def time(value, name)
        value.nil? || UNSET.equal?(value) ? value : Types::TIME.cast(value, name)
      end
    end
  end
end
