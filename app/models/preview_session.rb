# One interactive preview of chapter 4.9 §2, provider side: the address France
# issued with its `EDM:ERR:0002`, what it keeps to answer the second request
# the way the user decides, and where the user is at.
#
# The only record of this side that keeps a subject, because the chapter asks
# for it: the document the user sees must be the one the answer carries
# (§3), and `retention_downloaded="0"` erases a request from the gateway the
# instant it is read. What carries the subject is encrypted like
# `AuditEvent#evidence_subject` and emptied once nothing remains to answer; the
# rest — the address, where the user is at, where to send them back — is
# destroyed at T2 + T3, after which the address is one France never issued.
class PreviewSession < ApplicationRecord
  # The two answers chapter 4.9 §1 offers the user for each piece of evidence.
  ACCEPTED = 'accepted'.freeze
  REFUSED = 'refused'.freeze
  DECISIONS = [ACCEPTED, REFUSED].freeze

  # The outcome of a preview with nothing to decide: no document matches the
  # user, who is told so (§1), and the answer is the empty list all the same.
  # Read by `hold!`, and the detail of the journal's `preview_decided`; never
  # stored in `decision`: the column `unmatched` holds the fact.
  UNMATCHED = 'unmatched'.freeze

  # `pending` until the outcome is settled — the user decides, or reads that
  # no document matches them —, `decided` until the answer has gone, then
  # `answered`; `expired` where T2 or T3 ran out first. `failed` where the
  # identity check of chapter 4.9 §2 failed instead, or the registry asked
  # once the user identified, until its exception has gone: neither T2 nor T3
  # sweeps it, there being nothing left to wait for.
  STATUSES = %w[pending decided failed answered expired].freeze
  HOLDING = %w[pending decided].freeze
  RETURN_METHODS = %w[GET POST PUT].freeze
  # Where an answer to the second request is still due, which the T1 sweep
  # must leave be: the user deciding, or the failure answering.
  ANSWER_DUE = [*HOLDING, 'failed'].freeze

  # The outcomes of that check, as the journal records them — `dispensed` where
  # the space waived it (`PreviewDispensation`). The column keeps only the two
  # that conclude the address (§2, steps 19-20); a confirmed or dispensed
  # identity belongs to the browser that obtained it.
  CONFIRMED = 'confirmed'.freeze
  DISPENSED = 'dispensed'.freeze
  MISMATCHED = 'mismatched'.freeze
  UNAUTHENTICATED = 'unauthenticated'.freeze
  FAILED_IDENTIFICATIONS = [MISMATCHED, UNAUTHENTICATED].freeze

  SUBJECT = %i[first_request second_request second_message_id document evidence_id evidence_issued_at decision].freeze

  encrypts(*SUBJECT)

  attribute :specification, EdmSpecification::Type.new

  validates :token, :location, :exchange_id, :conversation_id, :specification, :issued_at, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :decision, inclusion: { in: DECISIONS }, allow_nil: true
  validates :identification, inclusion: { in: FAILED_IDENTIFICATIONS }, allow_nil: true

  # T2 of chapter 4.4 §4.4.3, counted from the issue, waits for the user to
  # reach the preview space and for the second request: where either is
  # missing, the link has expired, and a second request already held is
  # answered at once (chapter 4.9 §2, step 14). A decided address was reached,
  # deciding taking it open.
  scope :past_redirection, lambda {
    where(issued_at: ...ResponseDeadline::PROVIDER_REDIRECTION.ago)
      .and(where(status: HOLDING, second_request_sent_at: nil).or(where(status: 'pending', first_visited_at: nil)))
  }

  # T3, counted from the ebMS stamp of the second request as T1 is from the
  # first (chapter 4.10 §6.1), with the user still to decide.
  scope :past_decision, -> { where(status: 'pending', second_request_sent_at: ...ResponseDeadline::PROVIDER_DECISION.ago) }

  scope :past_retention, -> { where(issued_at: ...retention.ago) }

  # The row an answer is held on, which the expiry sweep of T1 must leave be.
  scope :holding, -> { where(status: ANSWER_DUE).where.not(answering_exchange_id: nil) }

  def self.retention = ResponseDeadline::PROVIDER_REDIRECTION + ResponseDeadline::PROVIDER_DECISION

  # Under the segment of the line of the request it settles, which a reader of
  # the address sees; the UUID stays the key. Chapter 4.9 §4 leaves the path
  # free.
  def self.location_for(token, specification)
    "#{Settings.oots_france_url}/previsualisation/#{specification.segment}/#{token}"
  end

  # `exchange_id` names the row the first request opened: on the 1.2 line, one
  # France minted, the header carrying none. No document where none matches
  # the user, and `unmatched` then says so — outside the subject, since it
  # holds of the evidence type or of the registry, and outlives it. No document
  # either where the registry is still to be asked, once the user has
  # identified: `lookup_pending` says so.
  def self.issue(token:, exchange_id:, conversation_id:, specification:, first_request:, unmatched: false,
                 lookup_pending: false, document: nil, evidence_id: nil, evidence_issued_at: nil)
    create!(
      token:, location: location_for(token, specification), issued_at: Time.current,
      exchange_id:, conversation_id:, specification:, first_request:, unmatched:, lookup_pending:,
      document: document && Base64.strict_encode64(document), evidence_id:,
      evidence_issued_at: evidence_issued_at&.iso8601(6)
    )
  end

  def self.issued(token:, version:)
    found = find_by(token: token.to_s)
    found if found&.issued_under?(version)
  end

  # Chapter 4.9 §3: « shall only allow access for preview URLs that it
  # issued », and France issued this one under the segment of its line alone.
  def issued_under?(segment) = specification&.segment == segment

  def document_bytes = document && Base64.strict_decode64(document)

  # The session's half of whether a document is offered: none where none
  # matches the user. `PreviewSessionPresenter#offers_document?` holds the
  # other half, a document a user can read.
  def document_offered? = openable? && !unmatched?

  def evidence_instant = evidence_issued_at && Time.zone.iso8601(evidence_issued_at)

  def pending? = status == 'pending'

  def decided? = status == 'decided'

  def answered? = status == 'answered'

  def failed? = status == 'failed'

  # Concluded by a failed identity check, and still so once its exception has
  # gone: a revisit says the evidence cannot be provided (chapter 4.9 §2, steps
  # 19-20).
  def identification_failed? = identification.present?

  # Concluded by a registry that failed once the user had identified, and still
  # so once its exception has gone.
  def unobtainable? = unobtainable.present?

  # The exception the second request is answered with on a concluded address:
  # `EDM:ERR:0001` after a failed identity check (steps 19-20), the registry's
  # own failure otherwise (chapter 4.10 §3).
  def failure_exception
    return EdmException::AUTHENTICATION if identification_failed?

    EdmException::ALL.find { |exception| exception.code == unobtainable }
  end

  # Chapter 4.9 §2, step 14: the link expires with T2 where no second request
  # came or the user never reached it, with T3 where the user, having reached
  # it, has not decided since the second request came.
  def expired?
    return true if status == 'expired'
    return false unless status.in?(HOLDING)

    (past_redirection? && redirection_missing?) || past_decision?
  end

  # The instant `expired?` lets an open address lapse at: T2 from the issue
  # until the second request comes to a visited address, T3 from its stamp
  # after.
  def decision_deadline
    return second_request_sent_at + ResponseDeadline::PROVIDER_DECISION if second_request_sent_at && first_visited_at

    issued_at + ResponseDeadline::PROVIDER_REDIRECTION
  end

  # Chapter 4.9 §4: a first visit within T2, a revisit until expiry, and no
  # interaction once the choice has been made.
  def openable?
    pending? && !expired? && (first_visited_at.present? || !past_redirection?)
  end

  # Chapter 4.9 §2, step 12, and 4.7 §2.5.2: the second request names an
  # address still waiting for its answer, under the same `ExchangeId` on the
  # line that carries one. On 1.2 the address alone ties the two.
  def continued_by?(carried_exchange_id)
    return false if answered?

    !specification.exchange_named_in_header? || carried_exchange_id == exchange_id
  end

  def holds?(message_id) = second_message_id.present? && second_message_id == message_id

  def visited!
    update!(first_visited_at: Time.current) if first_visited_at.nil?
  end

  # Under the lock `fail_identification!` takes: a way back is kept only while
  # the choice is still to make, whichever browser comes back first.
  def remember_return!(location, method)
    with_lock { update!(return_location: location, return_method: method) if pending? }
  end

  # Chapter 4.9 v1.2.3 §5 names the three methods a `returnmethod` may carry;
  # nil for any other.
  def self.return_method(value) = value.to_s.upcase.presence_in(RETURN_METHODS)

  # The second request is kept, and the outcome read, under the lock
  # `decide!` and `unmatched_seen!` take: whichever comes second answers, and
  # only one does.
  def hold!(raw:, sent_at:, message_id:, answering:, return_location:)
    with_lock do
      unless holds?(message_id)
        update!(second_request: raw, second_message_id: message_id, second_request_sent_at: sent_at,
          answering_exchange_id: answering&.exchange_id, return_location: return_location || self.return_location)
      end

      settled_outcome
    end
  end

  # Nil when the choice can no longer be made, or there is none to make;
  # otherwise whether the second request is waiting on it, and has then to be
  # answered.
  def decide!(accepted:)
    with_lock do
      return nil if unmatched? || lookup_pending? || !openable?

      update!(decision: accepted ? ACCEPTED : REFUSED, status: 'decided')
      second_request.present?
    end
  end

  # The registry, asked once the user identified (chapter 4.9 §2, steps 16-17),
  # found the evidence, or nothing: the address then reads as one issued with
  # the document, or with none.
  def looked_up!(document:, evidence_id:, evidence_issued_at:)
    update!(lookup_pending: false, document: Base64.strict_encode64(document), evidence_id:,
      evidence_issued_at: evidence_issued_at.iso8601(6))
  end

  def nothing_found!
    update!(lookup_pending: false, unmatched: true)
  end

  # The user, recognised, has read that no document matches them: the outcome
  # is settled with nothing decided. As `decide!` answers.
  def unmatched_seen!
    with_lock do
      return nil unless unmatched? && openable?

      update!(status: 'decided')
      second_request.present?
    end
  end

  # Chapter 4.9 §2, steps 15-20: the identity check failed on an address still
  # open, which concludes it — no document will be shown, and the second
  # request is answered `EDM:ERR:0001`. The subject goes, except what
  # answering a held second request needs, as `expire!` keeps it. Nil
  # when the address was no longer open; otherwise whether the second request
  # is waiting on it, under the lock `hold!` takes, so that exactly one of the
  # two answers.
  #
  # The block runs under that lock, on the row as it stands, before the
  # address is concluded.
  def fail_identification!(outcome, &)
    conclude_failed!(identification: outcome, &)
  end

  # The registry failed where the user had identified: the address is concluded
  # as a failed check concludes it, and the second request answered the
  # registry's exception — `EDM:ERR:0008` or `EDM:ERR:0005`, chapter 4.10 §3.
  # Called under the lock the lookup holds, the row as it stands.
  def unobtainable!(exception)
    conclude_failed!(unobtainable: exception.code, lookup_pending: false)
  end

  def conclude!
    update!(status: expired? ? 'expired' : 'answered', **SUBJECT.index_with(nil))
  end

  # What the answer to a second request still needs is kept until it is sent,
  # the timeout exception of step 14 answering it too.
  def expire!
    with_lock do
      next false unless expired? && status.in?(HOLDING)

      kept = second_request.present? ? %i[second_request second_message_id] : []
      update!(status: 'expired', **(SUBJECT - kept).index_with(nil))
    end
  end

  private

  def past_redirection? = issued_at < ResponseDeadline::PROVIDER_REDIRECTION.ago

  def redirection_missing? = second_request_sent_at.nil? || (pending? && first_visited_at.nil?)

  def past_decision?
    pending? && second_request_sent_at.present? && second_request_sent_at < ResponseDeadline::PROVIDER_DECISION.ago
  end

  def conclude_failed!(**concluded)
    with_lock do
      return nil unless openable?

      yield self if block_given?
      waiting = second_request.present?
      kept = waiting ? %i[second_request second_message_id] : []
      update!(status: 'failed', **concluded, **(SUBJECT - kept).index_with(nil))
      waiting
    end
  end

  def settled_outcome
    return decision unless unmatched?

    UNMATCHED if decided?
  end
end
