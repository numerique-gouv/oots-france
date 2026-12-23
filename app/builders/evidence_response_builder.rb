class EvidenceResponseBuilder < ApplicationBuilder
  attr_reader :request_id, :provider, :beneficiary, :evidence_type, :evidence_reference,
    :document_id, :package_id, :extrinsic_object_id, :evidence_id, :classification_id

  # `evidence_reference`: the `cid:` of the attachment and not the attachment
  # itself, since the document it carries is produced from the identifier and
  # the instant this constructor settles.
  #
  # Without a reference, the response carries no evidence at all: chapter 4.9
  # §1 answers a user who decided to use none with « an empty registry object
  # list ». With an `evidence_id`, the evidence is one described already — the
  # document the user previewed, whose identifier the response must repeat.
  #
  # `provider`: the agent the request designates, which `R-EDM-REQ_EDM-RESP-15`
  # and `-16` (FATAL) hold the `EP` of the response to. Required, with no
  # fallback: the identity of the configuration in its place is precisely what
  # a correspondent rejects.
  #
  # `issuer`: who issued the evidence, France by default — chapter 4.5.2 §1,
  # « the Issuing Authority of the Evidence Metadata shall be used to indicate
  # the actual issuer of the Evidence ».
  def initialize(
    requester:, request_id:, provider:, beneficiary: nil, evidence_type: nil, evidence_reference: nil,
    evidence_id: nil, issuer: nil, distribution: ServedDistribution::PDF, specification: EdmSpecification.preferred,
    clock: Clock.new, uuid: UuidGenerator.new
  )
    @specification = specification
    @requester = requester
    @provider = provider
    @issuer = issuer || EvidenceProvider.french.tap { |french| french.ebms_identity.validate!(:french_provider) }
    @distribution = distribution
    @beneficiary = beneficiary
    @evidence_type = evidence_type
    @evidence_reference = evidence_reference
    @request_id = request_id
    @instant = clock.now
    draw_identifiers(uuid, evidence_id)
  end

  # Chapter 4.5.2 §3.3, « The date when the evidence has been issued by the
  # Evidence Provider », held to `xsd:date` by `R-EDM-RESP-C016`. Paris time,
  # where the slot beside it writes the same instant in UTC: the two name one
  # moment in the two ways their own definitions ask for.
  def issuing_date = instant.in_time_zone.to_date.iso8601

  def empty? = evidence_reference.nil?

  protected

  def template_name = versioned('evidence_response')

  private

  # Drawn whatever the version, though only the 2.0 response carries the
  # package and the classification: a sequence that skipped them would give
  # the same message two different sets of identifiers depending on the
  # version, and nothing would then be comparable between the two.
  def draw_identifiers(uuid, evidence_id)
    @document_id = uuid.next
    @package_id = uuid.next
    @extrinsic_object_id = uuid.next
    drawn = uuid.next
    @evidence_id = evidence_id || drawn
    @classification_id = uuid.next
  end

  def issuer_identity = @issuer.ebms_identity

  def issuer_names = @issuer.descriptions

  def provider_agent
    AgentBuilder.new(
      identity: provider.ebms_identity.validate!(:provider),
      names: provider.descriptions,
      address: provider.address,
      classification: EvidenceProvider::PROVIDER,
    ).render
  end

  def requester_agent
    AgentBuilder.new(
      identity: @requester.ebms_identity.validate!(:requester),
      names: { @requester.language => @requester.name },
    ).render
  end

  def evidence_subject = EvidenceSubjectBuilder.new(beneficiary:).render

  # The distribution France served, and never one copied back from the
  # request: `R-EDM-REQ-C032` lets a request name several — the human-readable
  # fallback of chapter 4.5.1 §3.5 beside a structured format — so there is no
  # single format to echo.
  #
  # What that element means in a response is settled by `R-EDM-RESP-C050`,
  # which refuses a `sdg:ConformsTo` beside a PDF: a distribution answering for
  # a document nobody sent could carry any data model, so the rule only makes
  # sense of one describing the document carried. It constrains an
  # `EvidenceMetadata` slot one `rim:RegistryObject` shallower than the one
  # this response writes, so it is read here for what it settles, not applied.
  def served_format = @distribution.format

  # Optional, and in `LanguageCode` where written (`R-EDM-RESP-C026`).
  def served_language = @distribution.language

  def evidence_title = @distribution.title
end
