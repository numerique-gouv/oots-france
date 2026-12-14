module Demo
  # A card the operator added to the documents page of a journey, beyond those
  # the Evidence Broker lists for the procedure: its requirement, which is all
  # the request card it becomes starts from. Everything else a card says, the request card says
  # from the contract.
  #
  # Chapter 1 §4.2 leaves « Procedure and session state management » to the
  # portal without saying where; here it is a table rather than the session,
  # which the cookie store bounds at four kibibytes.
  class Card < ApplicationRecord
    self.table_name = 'demo_cards'

    # Inserted rather than upserted: the page offers no requirement it already
    # carries, and the unique index settles two additions racing each other.
    def self.add(journey_id:, requirement:)
      create!(journey_id:, requirement_uuid: requirement.uuid, requirement_id: requirement.id, added_at: Time.current)
    end

    def self.added(journey_id) = where(journey_id:).order(:added_at, :id)

    def self.forget(journey_id) = where(journey_id:).delete_all
  end
end
