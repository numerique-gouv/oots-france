module Card
  # What the request card keeps of one exchange it opened, for `KEPT_FOR`
  # (OOTS-351, decision of 2026-12-04): the state of an exchange names neither the
  # country, nor the evidence type, nor the provider, nor the answers the user
  # gave, and a card reloaded on the portal's page has to say them again.
  #
  # Neither the identity of the user nor the evidence: the beneficiary token is
  # spent on the request, and the evidence is the service provider's. The
  # answers may describe the user, and are encrypted like `HeldEvidence#content`
  # — this deployment's decision, which `docs/journal_des_echanges.md` records.
  #
  # Read only once the contract has accepted the call token of this very
  # exchange — `BuildsRequestCards#follow` —, written only by a request and a
  # confirmation the contract accepted, and by the user's return through the
  # relay of `/retour/`.
  class Request < ApplicationRecord
    self.table_name = 'card_requests'

    include ReturnsFromPreview

    KEPT_FOR = 24.hours

    # What an exchange identifier looks like, to whatever names one to the card.
    EXCHANGE_ID = /\A[\w-]+\z/

    # Declared before it is encrypted: `encrypts` decorates the type already
    # there. `type: Hash` reads a request with no answers as `{}`.
    serialize :provider_classifications, coder: JSON, type: Hash
    encrypts :provider_classifications

    validates :exchange_id, presence: true, uniqueness: true
    validates :procedure_code, :country_code, :evidence_type_id, presence: true

    scope :forgettable, ->(now = Time.current) { where(created_at: ...(now - KEPT_FOR)) }

    # A request whose preview link leads to `location`: the address as the
    # space issued it, or followed by the way back the 1.2 line appends to it
    # for a `GET` (`PreviewLink`).
    def self.previewed_at(location)
      where('preview_address = :location OR preview_address LIKE :prefix',
        location:, prefix: "#{sanitize_sql_like(location)}?%")
    end

    # The user back by the return address of this exchange. The first return
    # only: a reload of the page it lands on is the same return.
    def self.returned!(exchange_id)
      returned = find_by(exchange_id:)
      returned.update!(returned_at: Time.current) if returned&.preview_link? && !returned.returned?
    end

    # The evidence never reaches the card: the state of the exchange says it
    # was delivered, and `CardOutcomeWording` reads that.
    def evidence? = false
  end
end
