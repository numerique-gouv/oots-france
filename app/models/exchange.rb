# Chapter 4.4 keeps two identifiers apart, and so does this table. `exchange_id`
# names this exchange, and every message of it carries that value.
# `conversation_id` names a single authenticated user and their session, so it
# may cover several exchanges and is deliberately not unique.
#
# `country_code` holds the correspondent's country in either direction —
# solicited where France asks, requesting where France answers.
class Exchange < ApplicationRecord
  include NormalisesCountryCode

  IN_PROGRESS = %w[pending sent].freeze

  AWAITING_EVIDENCE = %w[pending sent preview_required deferred].freeze

  # `declined`: the user saw the evidence in a preview space and used none of
  # it, which chapter 4.9 §1 has the second response say with an empty list —
  # an outcome, and not a failure. France asking cannot tell that list from the
  # one answering a user nothing matched after the preview, and reads both so.
  # `unmatched`: the empty list where the provider found no evidence to match,
  # chapter 4.9 §2, step 4. `preview_required`: either side stands between the
  # two round trips of chapter 4.9.
  #
  # An answer reaches a `failed` exchange only where that failure was presumed:
  # an answer refutes a guess, where a guess displaces nothing.
  state_machine :status, initial: :pending do
    state :pending, :sent, :preview_required, :deferred, :delivered, :declined, :unmatched, :failed

    # From `sent` as well as from `pending`: a submission repeated says the same
    # thing twice, which is not a contradiction to refuse.
    event :transmit do
      transition from: %i[pending sent], to: :sent
    end

    event :require_preview do
      transition from: %i[pending sent], to: :preview_required
      transition from: :failed, to: :preview_required, if: :refutable?
    end

    # Chapter 4.7 §2.5.2: the second request of a preview reuses the
    # `ExchangeId` of the first.
    event(:resume) { transition from: :preview_required, to: :pending }

    event :defer do
      transition from: %i[pending sent], to: :deferred
      transition from: :failed, to: :deferred, if: :refutable?
    end

    event :deliver do
      transition from: %i[pending sent], to: :delivered
      transition from: :failed, to: :delivered, if: :refutable?
    end

    event :decline do
      transition from: %i[pending sent], to: :declined
      transition from: :failed, to: :declined, if: :refutable?
    end

    event :match_nothing do
      transition from: %i[pending sent], to: :unmatched
      transition from: :failed, to: :unmatched, if: :refutable?
    end

    event :record_failure do
      transition from: %i[pending sent], to: :failed
      transition from: :failed, to: :failed, if: :refutable?
    end

    # The gateway still retries a request the correspondent's access point
    # refused, and that access point may be corrected in the meantime: a
    # presumption.
    event :presume_refusal do
      transition from: %i[pending sent], to: :failed
    end

    # Not `expire`, which would generate an `expire!` over the public method
    # below. From `preview_required` too: the portal that never confirms leaves
    # the exchange there, and T2 of chapter 4.4.3 bounds that wait.
    event :presume_timeout do
      transition from: %i[pending sent preview_required], to: :failed
    end
  end

  # `ExchangeStatusComponent::BADGES` and the `admin.journal.exchanges.statuses`
  # of the locale files spell the states out again: a state added here falls
  # back to their defaults until someone writes it there too.
  STATUSES = state_machines[:status].states.map { |state| state.name.to_s }.freeze

  DELIVERY_LEASE = 6.minutes

  # `R-EDM-ebMS-017` and `-037`: both identifiers travel in the ebMS header and
  # must be expressed as UUIDs.
  UUID = Uuid::PATTERN

  # Chapter 4.4 requires every message of one exchange to reuse its
  # `ExchangeId`, which makes it — and not the conversation, that may cover
  # several exchanges — what joins an exchange to its log.
  #
  # `dependent: nil`: the log is erased at its own term, and a legal trace must
  # never fall with the operational state it relates.
  has_many :audit_events, -> { order(occurred_at: :asc) }, dependent: nil,
    primary_key: :exchange_id, foreign_key: :exchange_id, inverse_of: :exchange

  has_one :held_evidence, dependent: nil, inverse_of: :exchange

  # Fixed at opening: turning it round would make `requester_country_code` name
  # the solicited country.
  attr_readonly :incoming

  # Chapter 4.7 §2.6.2 has every message of one exchange carry the same EDM
  # version, so this is what an answer is written in and what a response is
  # judged against.
  attribute :specification, EdmSpecification::Type.new

  attribute :request_basis, RequestBasis::Type.new

  validates :exchange_id, presence: true, uniqueness: true
  validates :conversation_id, presence: true

  # `R-EDM-ebMS-017` and `R-EDM-ebMS-037` require both to be UUIDs, and both
  # rules are FATAL. They bind whoever emits, so they are asked of this side
  # only: an exchange a correspondent malformed must still be recorded, or
  # nothing accounts for it afterwards.
  validates :exchange_id, :conversation_id, format: { with: UUID, message: :format }, unless: :incoming?

  # A body too malformed to read names none of these three.
  validates :procedure_code, :country_code, :evidence_requester_id, presence: true, unless: :incoming?
  validates :status, inclusion: { in: STATUSES }

  # A foreign correspondent chooses this value and a browser follows it as a
  # link: the parser vets its scheme, and nothing may persist one it rejected.
  validates :preview_location,
    format: { with: %r{\Ahttps?://}, message: :format },
    allow_nil: true

  # Each event with its exchange too: the association joins on `exchange_id`
  # rather than on the primary key, which defeats `inverse_of`, so it does not
  # hand back the exchange already loaded.
  scope :of_conversation, lambda { |conversation_id|
    where(conversation_id:).order(:created_at).includes(audit_events: :exchange)
  }

  scope :attested_by_fake_france_connect, lambda { |location|
    where(incoming: false, fake_france_connect: true, preview_location: location)
  }

  # Chapter 4.4, table « Evidence Exchange Timeouts »: past the interval, an
  # exchange nobody settled is a failure, either way round. Where France
  # answers, it is counted from the stamp the sending gateway put on the
  # message: `retention_undownloaded` lets Domibus hold one for two and a half
  # days that the fallback sweep then brings back as though it had just arrived.
  #
  # The requester interval both ways, the later of the two France configures: a
  # received exchange reaches this sweep only once
  # `EvidenceProvision::ChooseAnswer` has had its own chance to return the
  # timeout exception. Chapter 4.4.3 leaves each portal to assume its own — « the
  # value must be assumed by the Online Procedure Portal » — so nothing is timed
  # against a correspondent's.
  #
  # No exchange at all where no timeout is handled, which chapter 4.4.3 lets
  # the code decide. Nor a received exchange whose answer a preview holds:
  # chapter 4.9 §3 withholds it until the user decides, and T3 of
  # `PreviewSession`, not T1, bounds that wait.
  #
  # Where France asks and a correspondent sent the user to a preview, T2 bounds
  # how long the portal may take to confirm, counted from the exception that
  # asked, and T3 how long the second response may take, counted from the
  # confirmation. Not from the submission it leads to: the two are one gateway
  # call apart, and a worker that died between them leaves an exchange this
  # sweep must still be able to close.
  scope :expired, lambda {
    deadline = ResponseDeadline.for_requester
    next none if deadline.nil?

    in_progress = where(status: IN_PROGRESS)
    outgoing = in_progress.where(incoming: false)

    outgoing.where(preview_confirmed_at: nil, created_at: ...deadline)
      .or(outgoing.where(preview_confirmed_at: ...ResponseDeadline.for_second_response))
      .or(where(incoming: false, status: 'preview_required', settled_at: ...ResponseDeadline.for_redirection))
      .or(in_progress.where(incoming: true, ebms_sent_at: ...deadline))
      .where.not(exchange_id: PreviewSession.holding.select(:answering_exchange_id))
  }

  # The `ExchangeId` where the message carries one: chapter 4.4 has every
  # message of an exchange reuse it, and 2.0 puts it in a header property.
  # Matched on the identifier alone, direction included: the end-to-end scenario
  # loops through a single gateway, where France is both correspondents and one
  # identifier legitimately names both sides.
  #
  # The 1.2 line carries no such property — `R-EDM-ebMS-037` is a rule of 2.0.1
  # alone — so what names the exchange there is the request: the `@id` of a
  # request received, the `@requestId` a response or an error echoes back.
  #
  # And where a 1.2 message carries neither — a payload nobody could read, an
  # error response that `R-EDM-ERR-C025` lets omit its `requestId` — the
  # conversation, and only where it holds a single exchange still in progress.
  # Chapter 4.7 v1.2.3 §2.5 ties a conversation to one authenticated user's
  # session rather than to one exchange, so a conversation covering two says
  # nothing about which of them a message belongs to.
  def self.correlate(exchange_id:, request_id:, conversation_id: nil)
    return find_by(exchange_id:) if exchange_id.present?
    return find_by(request_id:) if request_id.present?
    return if conversation_id.blank?

    # Loaded before it is counted: `one?` and `first` on a relation are two
    # queries for one question, and the answer needs the row anyway.
    waiting = where(conversation_id:, status: IN_PROGRESS).to_a

    waiting.first if waiting.one?
  end

  # `message_id` is what the gateway called the request, and what its
  # notifications on that message name. The second request of a preview
  # replaces the first's: that one was delivered, since it was answered.
  def sent!(message_id) = fire(:transmit, settled_at: nil, request_message_id: message_id)

  # Chapter 4.9 §5: the descriptions a portal builds its launch page from, and
  # on the 1.2 line the method to reach the preview with.
  def preview_required!(location, descriptions: nil, method: nil)
    answered(:require_preview, preview_location: location, preview_descriptions: descriptions,
      preview_method: method)
  end

  def reopen!(request_id) = fire(:resume, settled_at: nil, request_id:)

  # Chapter 4.9 §2 step 12: the row the exception left is reopened for the
  # second request, under the return address that request will carry.
  def confirm_preview!(return_token:, resume_location:)
    fired?(:resume, settled_at: nil, preview_confirmed_at: Time.current, return_token:, resume_location:)
  end

  def preview_confirmed? = preview_confirmed_at.present?

  # Chapter 4.9 §5: « Return URLs shall not be accessible before the second
  # request is issued and the user is presented a link », « for a time-limited
  # period ».
  def return_open? = preview_confirmed? && !pending? && preview_confirmed_at > ResponseDeadline::REQUESTER_DECISION.ago

  # Chapter 4.5.2 sends the portal back with a new Evidence Request « at the
  # time of availability »: nothing further arrives on this exchange, and
  # `IN_PROGRESS` leaves it out.
  def deferred!(available_at) = answered(:defer, response_available_at: available_at)

  def delivered! = answered(:deliver)

  # The term is kept on the exchange, which outlives the evidence, so that a
  # withdrawal tells evidence erased from evidence never held.
  def hold_evidence!(part, pushed: false)
    transaction do
      held = answered?(:deliver, evidence_held_until: HeldEvidence::RETENTION.from_now)
      HeldEvidence.hold!(self, part, reached_requester_at: (Time.current if pushed)) if held
      held
    end
  end

  def evidence_awaited? = status.in?(AWAITING_EVIDENCE)

  # Past the term, the evidence is no longer handed over, whether or not the
  # sweep has erased it yet.
  def evidence_held?
    evidence_held_until.present? && evidence_held_until.future? && HeldEvidence.exists?(exchange_id: id)
  end

  def declined! = answered(:decline)

  def unmatched! = answered(:match_nothing)

  def failed!(code:, description:)
    answered(:record_failure, edm_error_code: code, error_description: description)
  end

  # The `failed` status and `EDM:ERR:0005`, not a status of its own: a
  # correspondent that times out on us answers exactly this code, and both must
  # read the same. Not through `failed!`: this writes a presumption, which
  # overrules nothing.
  #
  # The phrase follows the direction, so as not to impute to a correspondent a
  # silence that was ours, or the portal's where it never confirmed the preview
  # a correspondent asked for.
  def expire!
    fire(:presume_timeout,
      edm_error_code: EdmException::TIMEOUT.code,
      error_description: I18n.t("models.exchange.expired.#{preview_required? ? :unconfirmed : direction}"),
      presumed_at: Time.current)
  end

  # The sweep read its batch without a lock, and a preview confirmed since puts
  # the row back to `pending`, which `presume_timeout` would still take. So the
  # deadline is read again, under the lock.
  def expire_if_due!
    with_lock { expire! if self.class.expired.exists?(id) }
  end

  # No EDM code: the eight of chapter 4.5.3 are generated by a server handling a
  # request, and this one never reached a server. Presumed, so that the answer
  # of a correspondent that corrected its configuration within the retries still
  # settles it.
  def refused_by_access_point!(error)
    fire(:presume_refusal,
      edm_error_code: nil,
      error_description: I18n.t('models.exchange.undelivered.refused', error: error.summary),
      presumed_at: Time.current)
  end

  # The gateway gave the request up: a fact, which replaces a presumption — the
  # sweep's `EDM:ERR:0005` would impute a silence to a correspondent that never
  # received anything.
  def undelivered!(error)
    description =
      if error
        I18n.t('models.exchange.undelivered.gave_up', error: error.summary)
      else
        I18n.t('models.exchange.undelivered.gave_up_without_detail')
      end

    answered(:record_failure, error_description: description)
  end

  def settled? = !status.in?(IN_PROGRESS)

  # Recorded when a presumption is written, not read back from the code it
  # wrote: a correspondent reaching its own deadline answers `EDM:ERR:0005` too,
  # and the two must not be told apart by a code they share.
  def presumed? = presumed_at.present?

  # Asked of the row rather than of the object: an answer clears the presumption
  # in the very assignment whose transition this condition has to admit, so a
  # guard reading the attribute would take away what it is looking for.
  def refutable? = presumed_at_in_database.present?

  # Chapter 4.4 correlates a response to its request by this identifier. An
  # exchange recording none is not an exchange recording a different one.
  def answers?(request_id) = self.request_id.blank? || self.request_id == request_id

  # `IncomingMessage::SettleExchange` turns away a response to an exchange
  # already answered, and what that guard protects is an HTTP call nothing takes
  # back, so two workers pass it before either writes. A single statement moves
  # the column from free to taken, and the row count says who moved it. Under
  # `read committed` the loser re-evaluates the condition against the row the
  # winner committed, and matches nothing.
  #
  # It lapses after `DELIVERY_LEASE`, because a worker killed mid-handover
  # writes nothing back. Set too short it takes back a handover still running —
  # `EvidenceForwarder` makes up to three attempts, each given `TIMEOUT` seconds
  # of silence to connect, to send and to be answered — and the same evidence
  # goes over twice; set too long it makes a late answer wait behind a
  # reservation nothing is holding. Not the interval `expired` applies, the
  # timeout of chapter 4.4.3: this guard stands whether or not a timeout is
  # handled.
  def claim_delivery!
    row = self.class.where(id:)

    row.where(delivering_at: nil)
      .or(row.where(delivering_at: ...DELIVERY_LEASE.ago))
      .update_all(delivering_at: Time.current) == 1
  end

  def requested_format = request_basis&.data_service&.distribution_format

  def direction = incoming? ? :incoming : :outgoing

  # The `ExchangeId` property belongs to a 2.0 header, so on the 1.2 line both
  # openings mint one and emit it nowhere: an operator meeting it in the console
  # would look for it in the gateway and at the correspondent in vain. The very
  # predicate `app/templates/ebms_header.xml.erb` asks, so that the console and
  # the header cannot answer the same question two different ways.
  def minted_identifier? = specification.present? && !specification.exchange_named_in_header?

  def requester_country_code = incoming? ? country_code : Declaration::COUNTRY

  def solicited_country_code = incoming? ? Declaration::COUNTRY : country_code

  private

  def answered(event, **attributes)
    fire(event, **answer_clears, **attributes)
  end

  def answered?(event, **attributes) = fired?(event, **answer_clears, **attributes)

  def answer_clears = { edm_error_code: nil, error_description: nil, presumed_at: nil }

  # Two races meet here. The fallback sweep can pick up a message the push
  # notification also delivered, so two workers record two outcomes on one
  # exchange; and `ExpireExchangesJob` runs on its own worker, so it can reach a
  # row an answer has settled since its batch was read. `with_lock` and not a
  # bare guard, which both would pass before either committed; the state
  # machine takes no lock of its own.
  #
  # Asked before it is fired, and then fired in its bang form: a transition no
  # `from:` admits must stay a silent non-event, where a row the validations
  # refuse must raise, `preview_location` being a link a correspondent chose and
  # a browser will follow. That refusal arrives as
  # `StateMachines::InvalidTransition`, not as `ActiveRecord::RecordInvalid`.
  def fire(event, **attributes)
    fired?(event, **attributes)

    self
  end

  def fired?(event, **attributes)
    with_lock do
      next false unless send(:"can_#{event}?")

      assign_attributes({ settled_at: Time.current }.merge(attributes))
      # state_machines answers a bang event with the `Transition` it performed,
      # not `true`: callers compare this answer to `true`.
      send(:"#{event}!")
      true
    end
  end
end
