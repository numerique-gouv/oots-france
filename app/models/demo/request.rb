module Demo
  # A call token is sealed for no exchange but its user's: chapter 1 §4.2 makes
  # the evidence available « to the specific procedure end-user that issued the
  # query for those evidences ».
  #
  # Never the `exchanges` table this deployment keeps: the procedure is a client
  # of the published contract like any French service provider.
  class Request < ApplicationRecord
    # `Demo::` namespaces classes of every layer, records among them, so each
    # record names its table rather than a `table_name_prefix` governing the
    # value objects too.
    self.table_name = 'demo_requests'

    # No uniqueness validation: it would fail a second placement of one
    # exchange before the unique index lets `create_or_find_by!` find the first.
    validates :exchange_id, :journey_id, :requirement_uuid, presence: true

    # A UUID each keeps the reference within the 128 characters of the contract.
    def self.reference(journey_id:, requirement_uuid:) = "#{journey_id}:#{requirement_uuid}"

    def self.exchanges(journey_id:, requirement_uuid:)
      where(journey_id:, requirement_uuid:).order(:created_at, :id).pluck(:exchange_id)
    end
  end
end
