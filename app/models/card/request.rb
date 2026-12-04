module Card
  # What the request card keeps of one exchange it opened, for twenty-four hours
  # (decision of 2026-12-04): the state of an exchange names neither the
  # country, nor the evidence type, nor the provider, nor the answers the user
  # gave, and a card reloaded on the portal's page has to say them again.
  #
  # Neither the identity of the user nor the evidence: the beneficiary token is
  # spent on the request, and the evidence is the service provider's.
  #
  # Read only once the contract has accepted the call token of this very
  # exchange — `Card::ReadsExchanges` —, written only by a request and a
  # confirmation the contract accepted, and by the user's return through the
  # relay of `/retour/`.
  class Request < ApplicationRecord
    self.table_name = 'card_requests'

    KEPT_FOR = 24.hours

    validates :exchange_id, presence: true, uniqueness: true
    validates :procedure_code, :country_code, :evidence_type_id, presence: true

    scope :forgettable, ->(now = Time.current) { where(created_at: ...(now - KEPT_FOR)) }

    # The user back by the return address of this exchange. The first return
    # only: a reload of the page it lands on is the same return.
    def self.returned!(exchange_id)
      returned = find_by(exchange_id:)
      returned.update!(returned_at: Time.current) if returned&.preview_link? && !returned.returned?
    end

    # The evidence never reaches the card: the state of the exchange says it
    # was delivered, and `CardOutcomeWording` reads that.
    def evidence? = false

    def preview_link? = preview_address.present?

    def returned? = returned_at.present?

    def awaiting_return? = preview_link? && !returned?

    # What the card's deadline counts from: the click, or the return from the
    # preview space, the time spent there being the user's.
    def waiting_since = returned_at || created_at

    # The types of the combination the request is one of, in its order, each
    # `{ "id", "name", "language" }`.
    def combination_types = Array(combination).grep(Hash)

    def count = [combination_types.size, 1].max
  end
end
