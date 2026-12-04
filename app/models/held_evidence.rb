# The evidence France keeps for a French service provider that does not take it
# pushed — it declared no delivery address, or the one it declared refused the
# delivery — until the provider withdraws it from
# `GET /api/v1/demandes/:exchange_id/document`, and for `RETENTION` at most.
#
# The only record of the requesting side that keeps a subject: the evidence is
# the user's document. It is encrypted like `PreviewSession#document`, and lives
# apart from `Exchange`, which carries no personal data, so that erasing it
# destroys a row rather than empties a column. The TDD say nothing of an
# intermediary keeping evidence at rest; the encryption and the term are this
# deployment's own decision, which `docs/journal_des_echanges.md` records.
class HeldEvidence < ApplicationRecord
  # A constant and not a setting: the contract, `/raccorder` and the refusal
  # `document_efface` publish it, and a deployment changing it would make all
  # three lie.
  RETENTION = 24.hours

  belongs_to :exchange, inverse_of: :held_evidence

  # Base64 before it is encrypted: the evidence keeps the bytes it arrived as,
  # which a text column stores only once they are text.
  encrypts :content

  validates :content, :mime_type, presence: true

  scope :past_retention, -> { where(created_at: ..RETENTION.ago) }

  def self.hold!(exchange, part)
    create!(exchange:, content: Base64.strict_encode64(part.content), mime_type: part.mime_type,
      content_id: part.content_id)
  end

  def part = MimePart.new(mime_type:, content_id:, content: Base64.strict_decode64(content))
end
