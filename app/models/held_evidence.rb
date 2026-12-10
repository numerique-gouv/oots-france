# The evidence France keeps for a French service provider for `RETENTION`
# after it arrived, whether it was pushed to the provider's delivery address or
# not: `GET /api/v1/demandes/:exchange_id/document` hands it over until then, to
# the provider's server as often as it asks, and to the user's request card.
# `reached_requester_at` says when it reached the provider — pushed, or first
# withdrawn by its server —, which decides whether a withdrawal
# journals the delivery and whether the sweep journals the erasure.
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

  def self.hold!(exchange, part, reached_requester_at: nil)
    create!(exchange:, content: Base64.strict_encode64(part.content), mime_type: part.mime_type,
      content_id: part.content_id, reached_requester_at:)
  end

  # Locked and yielded in one transaction: a withdrawal and the sweep are
  # serialised on the row, and the one that comes second finds it as the first
  # left it — or finds nothing, and is not yielded.
  def self.locked(**where)
    transaction do
      held = lock.find_by(**where)
      yield held unless held.nil?
    end
  end

  # The same, the row destroyed before it is yielded.
  def self.consume(**where)
    locked(**where) do |held|
      held.destroy!
      yield held
    end
  end

  def reached_requester? = reached_requester_at.present?

  def part = MimePart.new(mime_type:, content_id:, content: Base64.strict_decode64(content))

  # Nil where the content no longer decrypts or decodes: the key was lost, or
  # the row was damaged.
  def readable_part
    part
  rescue ActiveRecord::Encryption::Errors::Base, ArgumentError
    nil
  end
end
