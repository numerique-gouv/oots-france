# Chapter 1 §7.9: « Mechanisms must be in place to ensure that Online Procedure
# Portals may only request pieces of evidence that are lawful in the context of
# the electronic procedure that the user is executing » — hence the procedures,
# outside which a request is refused.
class RequesterRegistration < ApplicationRecord
  SIRET = /\A\d{14}\z/

  has_many :procedures, class_name: 'RequesterRegistration::Procedure', inverse_of: :registration,
    dependent: :destroy, autosave: true

  normalizes :delivery_url, with: ->(address) { address.strip.presence }
  normalizes :origins, with: ->(origins) { origins.map { |origin| origin.to_s.strip } }
  normalizes :agent_emails, with: ->(emails) { emails.map { |email| email.to_s.strip.downcase }.compact_blank.uniq }

  validates :siret, format: { with: SIRET }, uniqueness: true, exclusion: { in: [TestRequester::ID], message: :reserved }
  validates :name, presence: true
  validate :addresses_admitted, :hosts_public, :origins_bare

  def self.register!(siret:, name:, jwks_url:, delivery_url: nil, origins: [], procedures: {}, agent_emails: [])
    new(siret:, name:, jwks_url:, delivery_url:, origins:, agent_emails:).tap do |registration|
      registration.replace_procedures!(procedures)
    end
  end

  def self.withdraw(siret) = where(siret:).destroy_all

  def self.framing_origins(procedure_code)
    joins(:procedures).where(requester_registration_procedures: { procedure_code: }).pluck(:origins).flatten.uniq
  end

  def replace_procedures!(declared)
    transaction do
      procedures.destroy_all
      declared.each do |procedure_code, preview_exemption_basis|
        procedures.build(procedure_code:, preview_exemption_basis:)
      end
      save!
    end
  end

  # Regardless of case, as ProConnect may return an address capitalised
  # otherwise than the team wrote it.
  def names?(email) = email.present? && agent_emails.include?(email.to_s.strip.downcase)

  # A procedure `exemptions` does not name keeps its exemption: the form may have
  # been opened before the team added that procedure.
  def amend(origins:, jwks_url:, delivery_url:, exemptions:)
    assign_attributes(origins:, jwks_url:, delivery_url:)
    procedures.select { |procedure| exemptions.key?(procedure.procedure_code) }.each do |procedure|
      procedure.preview_exemption_basis = exemptions[procedure.procedure_code]
    end

    save
  end

  def to_evidence_requester
    EvidenceRequester.french(
      id: siret, name:, jwks_url:, delivery_url:,
      procedure_codes: procedures.map(&:procedure_code),
      preview_exemptions: procedures.select(&:preview_exempted?).map(&:procedure_code),
      public_hosts_only: public_hosts_required?,
    )
  end

  private

  # `https://`, or `http://` where this deployment itself runs without TLS —
  # the local loop and continuous integration: chapter 1 §7.9 has the national
  # link protected « at a level that is equivalent to or better than that
  # provided by eDelivery Message Exchange ».
  def addresses_admitted
    errors.add(:jwks_url, :not_admitted) unless admitted_address?(jwks_url)
    errors.add(:delivery_url, :not_admitted) unless delivery_url.nil? || admitted_address?(delivery_url)
  end

  # The server calls both addresses, and an agent the team named types them in
  # itself. Skipped where this deployment runs without TLS, whose fake requester
  # is a service of the stack.
  def hosts_public
    return unless public_hosts_required?

    { jwks_url:, delivery_url: }.compact.each do |field, address|
      errors.add(field, :internal_host) if errors[field].none? && PublicHost.new.internal?(address)
    end
  end

  def public_hosts_required? = !Settings.without_tls?

  # An origin is what a browser sends in its `Origin` header: a scheme, a host,
  # a port, and nothing after them.
  def origins_bare
    offending = origins.reject { |origin| bare_origin?(origin) }
    errors.add(:origins, :not_bare, origins: offending.join(', ')) if offending.any?
  end

  def bare_origin?(origin)
    return false unless admitted_address?(origin)

    uri = URI.parse(origin)
    uri.path.empty? && uri.query.nil? && uri.fragment.nil? && uri.userinfo.nil?
  end

  def admitted_address?(address)
    web_address = WebAddress.new(address)
    web_address.openable? && web_address.admitted?
  end
end
