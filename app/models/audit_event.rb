# One line of the exchange log chapter 4.8 requires, and that article 17 of the
# implementing regulation says must survive twelve months. It carries personal
# data: the chapter names *Evidence subject information* among what a requester
# and a provider must log.
class AuditEvent < ApplicationRecord
  include NormalisesCountryCode

  # Article 17 covers the request, the response, an error report actually sent,
  # and the eDelivery events. `request_refused` — a call this application turns
  # down, which produces no ebMS message at all — is recorded beyond it, because
  # nothing else would hold the trace. `response_refused` is its counterpart on
  # the way in: chapter 4.4 has a portal not process a response that answers a
  # request it already answered, or that names a request of someone else's, and
  # the TDD open no error path back to the correspondent.
  #
  # `message_unreadable`, `message_unhandled`, `answer_not_sent` and
  # `answer_outcome_unknown` are of that same family: chapter 4.8 §3.3 hands the
  # logging of AS4 errors and SOAP faults to the access points, and gives a
  # submission that never got through no line at all. `evidence_erased` too:
  # article 17 does not ask for it, the operator needs it.
  EVENT_TYPES = %w[
    request_sent request_refused response_received error_received evidence_delivered evidence_erased
    request_received response_sent error_sent response_refused
    message_unreadable message_unhandled answer_not_sent answer_outcome_unknown
    preview_visited preview_identified preview_decided return_to_procedure
  ].freeze

  # What `preview_decided` records of a user who left the preview space
  # without deciding, article 17(2) of implementing regulation 2022/1463
  # asking for that fact as much as for a decision.
  UNDECIDED = 'undecided'.freeze

  encrypts :evidence_subject
  encrypts :evidence_subject_key, deterministic: true

  # The first MIME part chapter 4.8 has kept whole carries the evidence subject
  # in clear. Not deterministic: nothing ever searches by it.
  encrypts :regrep_body

  SUBJECT_FIELDS = %i[family_name given_name date_of_birth].freeze

  # Only the identifier composes the key: `LegalPersonIdentifier` is 1..1 and
  # the identifier eIDAS asserts, `R-EDM-REQ-C049` demanding its presence and
  # `R-EDM-REQ-C051` its form. `LegalName` is what tells an organisation from a
  # natural person — one read off a response carries an eIDAS identifier too.
  #
  # The name stays out of the key because a correspondent rewrites it: the
  # provider answers with what its own base holds, « ETS DUPONT ET FILS » where
  # the request said « Établissements Dupont & Fils ».
  LEGAL_SUBJECT_FIELDS = %i[eidas_identifier legal_name].freeze

  # Reserves the place of a third form: chapter 4.8 names `Representative` as a
  # subject the journal may come to record. The natural key carries no mark —
  # what tells the forms apart is how many components were joined.
  LEGAL_KEY_PREFIX = 'legal|'.freeze

  # Case-folded, because two member states spell a name in two cases and mean
  # one person. A deterministic column can only be searched by a value built
  # exactly as it was stored, so whoever searches has to build it the same way.
  def self.subject_key(family_name:, given_name:, date_of_birth:)
    join(family_name, given_name, date_of_birth)
  end

  # The count of separators is the count of components, which tells the two
  # forms apart. R-EDM-REQ-C051 constrains the last segment of `XX/YY/Z…Z` to be
  # non-blank and nothing more, so `FR/FR/AB|123456` is a conformant identifier;
  # unescaped, it would compose the very key of a person — « Legal » being an
  # ordinary French family name — and one search would answer about her and
  # about an organisation at once.
  def self.join(*components) = components.map { |component| escape(component) }.join('|').downcase

  def self.escape(component) = component.to_s.gsub(/[\\|]/) { |character| "\\#{character}" }

  private_class_method :join, :escape

  # Case-folded: two member states write an identifier in two cases and mean one
  # organisation.
  def self.legal_subject_key(eidas_identifier:)
    "#{LEGAL_KEY_PREFIX}#{join(eidas_identifier)}"
  end

  # A field present but empty counts as absent: `EvidenceResponseParser` reads
  # the wire without validating, and `text_at` renders
  # `<sdg:LegalPersonIdentifier/>` — present, empty — as `""`, which
  # `attributes.compact` keeps. Counted as carried, it would compose the key
  # `legal|` for every organisation a correspondent answered that way.
  def self.carries?(described, fields)
    held = described.symbolize_keys.slice(*fields)

    held.size == fields.size && held.each_value.all?(&:present?)
  end

  # PostgreSQL refuses an index entry past about a third of a page, which its
  # refusal puts at « btree version 4 maximum 2704 » bytes on 8 kB pages, and
  # the key is indexed. Compared to the value as the column writes it, already
  # compressed by Rails and encrypted: TOAST compression can only shrink it, and
  # the margin holds the index tuple header.
  LONGEST_INDEXABLE_KEY = 2_600

  def self.subject(person)
    return {} if person.nil?

    described = person.attributes.compact

    key = canonical_key(described)

    { evidence_subject: described.to_json, evidence_subject_key: (key if indexable_key?(key)) }
  end

  # Article 17(1) logs every request, and the EDM bounds no name: a key too long
  # to index would cost the whole line, where dropping it costs only the search
  # by subject. Measured encrypted and not on the key itself, whose length says
  # nothing of what Rails compresses it to.
  def self.indexable_key?(key)
    return false if key.nil?

    type_for_attribute(:evidence_subject_key).serialize(key).bytesize <= LONGEST_INDEXABLE_KEY
  end

  # A subject read off a response carries an eIDAS identifier as well as the
  # triplet, so the identifier alone would file a person as an organisation:
  # `legal_name` is what tells the two forms apart.
  #
  # `EvidenceResponseParser#evidence_subject` reads without validating, so a
  # provider answering short of a field loses the key silently. Refusing the
  # response would cost the exchange, and `evidence_subject` still holds
  # everything that was read.
  def self.canonical_key(described)
    fields = described.symbolize_keys

    return subject_key(**fields.slice(*SUBJECT_FIELDS)) if carries?(fields, SUBJECT_FIELDS)

    legal_subject_key(eidas_identifier: fields[:eidas_identifier]) if carries?(fields, LEGAL_SUBJECT_FIELDS)
  end

  # Chapter 4.8, in both its tables: « MIME type and full content of first MIME
  # part ».
  def self.circulated(part)
    return {} if part.nil?

    { regrep_mime_type: part.mime_type, regrep_body: part.content }
  end

  # Chapter 4.8 asks both parties of every flow, in both directions: one of them
  # is France on the way out and the correspondent on the way in, and a row
  # naming only the one it happens to know would not say which.
  def self.authorities(requesting:, providing:)
    requesting_authority(requesting).merge(providing_authority(providing))
  end

  def self.requesting_authority(agent)
    { requesting_authority_id: agent&.ebms_identity&.id, requesting_authority_scheme: agent&.ebms_identity&.type_id }
  end

  def self.providing_authority(agent)
    { providing_authority_id: agent&.ebms_identity&.id, providing_authority_scheme: agent&.ebms_identity&.type_id }
  end

  # Of the evidence as this application holds it, and deliberately not of what
  # the gateway signed: `ds:DigestValue` covers the AS4 payload part as
  # transmitted — MIME framing, and compression on the legs that enable it — so
  # the two never coincide. The route to that signature is `message_id`, which
  # chapter 4.8 traces.
  #
  # Chapter 4.8 asks the response flow « for evidence content referenced using
  # `rim:RepositoryItemRef` elements, MIME type and MIME content identifier ».
  def self.fingerprint(part)
    return {} if part.nil? || part.content.blank?

    {
      evidence_digest: Digest::SHA256.hexdigest(part.content),
      evidence_mime_type: part.mime_type,
      evidence_content_id: part.content_id,
    }
  end

  SENT_BY_FRANCE = %w[request_sent response_sent error_sent].freeze
  RECEIVED_BY_FRANCE = %w[request_received response_received error_received].freeze

  # `optional`, and with no database constraint: a refusal pronounced before any
  # exchange was opened names none, and a response can name one France never
  # opened.
  belongs_to :exchange, primary_key: :exchange_id,
    optional: true, inverse_of: :audit_events

  scope :about_subject, ->(key) { where(evidence_subject_key: key).order(occurred_at: :desc) }

  # Article 17(4) of the implementing regulation keeps the log twelve months
  # without prejudice to a longer national term, and requires no erasure —
  # erasing past it is a choice, not the article's.
  RETENTION = 12.months

  scope :past_retention, -> { where(occurred_at: ...RETENTION.ago) }

  # Chapter 4.4: « A Data Service MUST reject requests that use identifiers that
  # were used in previously processed requests. »
  #
  # `except` is the gateway message identifier of the request being handled,
  # which already has its own line here: `IncomingMessage::Process` journals
  # before it dispatches, so without it every request would look like its own
  # replay.
  #
  # Applied only when given: `where.not(message_id: nil)` reads as `IS NOT
  # NULL`, which would silently drop from the seen set any arrival that carried
  # no message identifier rather than exclude the one being handled.
  def self.request_already_received?(request_id, except: nil)
    return false if request_id.blank?

    seen = where(event_type: 'request_received', request_id:)
    seen = seen.where.not(message_id: except) if except.present?

    seen.exists?
  end

  validates :occurred_at, presence: true
  validates :event_type, inclusion: { in: EVENT_TYPES }

  # `self.subject` composes the column with `to_json`, and ActiveSupport writes
  # `&`, `<` and `>` as the JSON escapes `\u0026`, `\u003c` and `\u003e`: a page
  # rendering the raw column shows them where `JSON.parse` restores them.
  #
  # No rescue: the column has a single writer, and a value it could not parse
  # would be a defect worth failing on rather than a cell quietly left blank.
  def described_subject
    return {} if evidence_subject.to_s.empty?

    JSON.parse(evidence_subject)
  end

  # Append-only: a trace that can be rewritten proves nothing.
  #
  # This covers what goes through a record and nothing else: `update_all`,
  # `upsert_all` and `delete_all` issue SQL without instantiating anything, and
  # the purge relies on that. `DatabasePrivileges` closes those paths instead,
  # refusing `UPDATE` on this table to the role the traffic-serving processes
  # connect with.
  def readonly? = persisted?
end
