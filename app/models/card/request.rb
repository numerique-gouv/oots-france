module Card
  class Request < ApplicationRecord
    self.table_name = 'card_requests'

    include ReturnsFromPreview

    KEPT_FOR = 24.hours

    EXCHANGE_ID = /\A[\w-]+\z/

    # Declared before it is encrypted: `encrypts` decorates the type already
    # there. `type: Hash` reads a request with no answers as `{}`.
    serialize :provider_classifications, coder: JSON, type: Hash
    encrypts :provider_classifications

    validates :exchange_id, presence: true, uniqueness: true
    validates :procedure_code, :country_code, :evidence_type_id, presence: true

    scope :forgettable, ->(now = Time.current) { where(created_at: ...(now - KEPT_FOR)) }

    def self.returned!(exchange_id)
      returned = find_by(exchange_id:)
      returned.update!(returned_at: Time.current) if returned&.preview_link? && !returned.returned?
    end
  end
end
