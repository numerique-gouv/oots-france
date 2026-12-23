# Apart from `Exchange`, which carries no personal data, so that erasing the evidence destroys a
# row rather than empties a column. The TDD say nothing of an intermediary keeping evidence at
# rest; the encryption and the term are this deployment's own decision.
class HeldEvidence < ApplicationRecord
  # A constant and not a setting: the contract, `/raccorder` and the refusal
  # `evidence_erased` publish it, and a deployment changing it would make all
  # three lie.
  RETENTION = 24.hours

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

  def self.consume(**where)
    locked(**where) do |held|
      held.destroy!
      yield held
    end
  end

  def reached_requester? = reached_requester_at.present?

  def part = MimePart.new(mime_type:, content_id:, content: Base64.strict_decode64(content))

  def readable_part
    part
  rescue ActiveRecord::Encryption::Errors::Base, ArgumentError
    nil
  end
end
