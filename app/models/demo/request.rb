module Demo
  # The register the demonstration procedure keeps of the exchanges its request
  # cards opened, by journey and by card — the one thing a portal must know of
  # them to give each card back its exchanges (OOTS-351 RG20) and to seal a call
  # token for no exchange but its user's: chapter 1 §4.2 makes the evidence
  # available « to the specific procedure end-user that issued the query for
  # those evidences ».
  #
  # Its own register, and never the `exchanges` table this deployment keeps: the
  # procedure is a client of the published contract like any French service
  # provider. It learns an exchange from the `reference` its beneficiary token
  # sealed, which the contract hands back with the state (OOTS-395 RG21).
  class Request < ApplicationRecord
    # `Demo::` namespaces classes of every layer, records among them, so each
    # record names its table rather than a `table_name_prefix` governing the
    # value objects too.
    self.table_name = 'demo_requests'

    # No uniqueness validation: it would fail a second placement of one
    # exchange before the unique index lets `create_or_find_by!` find the first.
    validates :exchange_id, :journey_id, :requirement_uuid, presence: true

    # What the beneficiary token of a card names its case by: the journey and
    # the card, which a UUID each keeps within the 128 characters of the
    # contract.
    def self.reference(journey_id:, requirement_uuid:) = "#{journey_id}:#{requirement_uuid}"

    # The exchanges of one card of the journey, in the order they were opened.
    def self.exchanges(journey_id:, requirement_uuid:)
      where(journey_id:, requirement_uuid:).order(:created_at, :id).pluck(:exchange_id)
    end
  end
end
