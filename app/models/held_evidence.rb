# The evidence France keeps for a French service provider that does not take it
# pushed — it declared no delivery address, or the one it declared refused the
# delivery — until the provider withdraws it from
# `GET /api/v1/demandes/:exchange_id/document`, and for `RETENTION` at most.
#
# Outside the journal, the only record of the requesting side that keeps
# personal data: the evidence is the user's document. It is encrypted like
# `PreviewSession#document`, and lives apart from `Exchange`, which carries no personal data, so that erasing it
# destroys a row rather than empties a column. The TDD say nothing of an
# intermediary keeping evidence at rest; the encryption and the term are this
# deployment's own decision, which `docs/journal_des_echanges.md` records.
class HeldEvidence < ApplicationRecord
  # A constant and not a setting: the contract, `/raccorder` and the refusal
  # `document_efface` publish it, and a deployment changing it would make all
  # three lie.
  RETENTION = 24.hours

  # What the journal says of evidence erased because it no longer reads.
  UNREADABLE = 'unreadable'.freeze

  belongs_to :exchange, inverse_of: :held_evidence

  # Base64 before it is encrypted: the evidence keeps the bytes it arrived as,
  # which a text column stores only once they are text.
  encrypts :content

  validates :content, :mime_type, presence: true

  # The term the exchange carries, and no other: the withdrawal refuses by it.
  scope :past_retention, -> { joins(:exchange).where(exchanges: { evidence_held_until: ..Time.current }) }

  def self.hold!(exchange, part)
    create!(exchange:, content: Base64.strict_encode64(part.content), mime_type: part.mime_type,
      content_id: part.content_id)
  end

  # Locked, destroyed and yielded in one transaction: of a withdrawal and the
  # sweep racing for one row, the second finds nothing and is not yielded.
  def self.consume(**where)
    transaction do
      held = lock.find_by(**where)
      next if held.nil?

      held.destroy!
      yield held
    end
  end

  def part = MimePart.new(mime_type:, content_id:, content: Base64.strict_decode64(content))

  # Nil where the content no longer decrypts or decodes: the key was lost, or
  # the row was damaged.
  def readable_part
    part
  rescue ActiveRecord::Encryption::Errors::Base, ArgumentError
    nil
  end
end
